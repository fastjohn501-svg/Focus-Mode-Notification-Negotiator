;; pomodoro-failsafe-arbiter.clar
;; Stops timers when you alt-tab 'temporarily' to check one tiny thing
;; Implements Pomodoro timer with focus violation tracking and productivity analytics

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-SESSION-NOT-FOUND (err u201))
(define-constant ERR-SESSION-ALREADY-ACTIVE (err u202))
(define-constant ERR-INVALID-DURATION (err u203))
(define-constant ERR-SESSION-NOT-ACTIVE (err u204))
(define-constant ERR-ALREADY-PAUSED (err u205))
(define-constant ERR-NOT-PAUSED (err u206))
(define-constant ERR-BREAK-NOT-ALLOWED (err u207))
(define-constant ERR-INVALID-VIOLATION (err u208))

;; Constants
(define-constant MIN-WORK-DURATION u15)  ;; 15 minutes
(define-constant MAX-WORK-DURATION u60)  ;; 60 minutes
(define-constant MIN-BREAK-DURATION u3)  ;; 3 minutes
(define-constant MAX-BREAK-DURATION u30) ;; 30 minutes
(define-constant MAX-VIOLATIONS-ALLOWED u5)
(define-constant VIOLATION-PENALTY-MINUTES u2)

;; Session types
(define-constant SESSION-TYPE-WORK u1)
(define-constant SESSION-TYPE-SHORT-BREAK u2)
(define-constant SESSION-TYPE-LONG-BREAK u3)

;; Data variables
(define-data-var contract-owner principal tx-sender)
(define-data-var total-sessions uint u0)
(define-data-var total-violations uint u0)
(define-data-var total-completed-pomodoros uint u0)

;; Active Pomodoro sessions
(define-map active-sessions
  principal
  {
    session-id: uint,
    session-type: uint,
    start-block: uint,
    work-duration: uint,
    break-duration: uint,
    is-paused: bool,
    pause-block: uint,
    violations: uint,
    focus-score: uint
  }
)

;; Session history
(define-map session-history
  { user: principal, session-id: uint }
  {
    session-type: uint,
    start-block: uint,
    end-block: uint,
    completed: bool,
    violations: uint,
    focus-score: uint,
    notes: (string-ascii 256)
  }
)

;; Focus violations log
(define-map violation-log
  { user: principal, session-id: uint, violation-id: uint }
  {
    violation-block: uint,
    violation-type: (string-ascii 32),
    duration-seconds: uint,
    penalty-applied: bool
  }
)

;; User productivity statistics
(define-map user-productivity
  principal
  {
    total-work-sessions: uint,
    total-break-sessions: uint,
    completed-pomodoros: uint,
    total-focus-violations: uint,
    average-focus-score: uint,
    longest-streak: uint,
    current-streak: uint,
    total-work-minutes: uint
  }
)

;; Pomodoro cycles tracking
(define-map pomodoro-cycles
  principal
  {
    cycles-today: uint,
    last-cycle-block: uint,
    long-break-earned: bool,
    cycles-until-long-break: uint
  }
)

;; Read-only functions

(define-read-only (get-session-status (user principal))
  (ok (map-get? active-sessions user))
)

(define-read-only (is-session-active (user principal))
  (is-some (map-get? active-sessions user))
)

(define-read-only (get-session-history (user principal) (session-id uint))
  (ok (map-get? session-history { user: user, session-id: session-id }))
)

(define-read-only (get-user-productivity (user principal))
  (ok (default-to
    { total-work-sessions: u0, total-break-sessions: u0, completed-pomodoros: u0, total-focus-violations: u0, 
      average-focus-score: u0, longest-streak: u0, current-streak: u0, total-work-minutes: u0 }
    (map-get? user-productivity user)
  ))
)

(define-read-only (get-violation-details (user principal) (session-id uint) (violation-id uint))
  (ok (map-get? violation-log { user: user, session-id: session-id, violation-id: violation-id }))
)

(define-read-only (get-pomodoro-cycle-info (user principal))
  (ok (default-to
    { cycles-today: u0, last-cycle-block: u0, long-break-earned: false, cycles-until-long-break: u4 }
    (map-get? pomodoro-cycles user)
  ))
)

(define-read-only (calculate-focus-score (violations uint) (duration uint))
  (let (
    (base-score u100)
    (penalty-per-violation u15)
    (total-penalty (* violations penalty-per-violation))
  )
    (if (>= total-penalty base-score)
      u0
      (- base-score total-penalty)
    )
  )
)

(define-read-only (should-auto-pause (user principal))
  (let ((session (map-get? active-sessions user)))
    (if (is-some session)
      (let ((session-data (unwrap-panic session)))
        (>= (get violations session-data) MAX-VIOLATIONS-ALLOWED)
      )
      false
    )
  )
)

(define-read-only (get-total-stats)
  (ok { 
    total-sessions: (var-get total-sessions),
    total-violations: (var-get total-violations),
    total-completed-pomodoros: (var-get total-completed-pomodoros)
  })
)

;; Public functions

(define-public (start-pomodoro (work-minutes uint) (break-minutes uint))
  (begin
    (asserts! (is-none (map-get? active-sessions tx-sender)) ERR-SESSION-ALREADY-ACTIVE)
    (asserts! (>= work-minutes MIN-WORK-DURATION) ERR-INVALID-DURATION)
    (asserts! (<= work-minutes MAX-WORK-DURATION) ERR-INVALID-DURATION)
    (asserts! (>= break-minutes MIN-BREAK-DURATION) ERR-INVALID-DURATION)
    (asserts! (<= break-minutes MAX-BREAK-DURATION) ERR-INVALID-DURATION)
    
    (let ((session-id (+ (var-get total-sessions) u1)))
      (map-set active-sessions tx-sender {
        session-id: session-id,
        session-type: SESSION-TYPE-WORK,
        start-block: stacks-block-height,
        work-duration: work-minutes,
        break-duration: break-minutes,
        is-paused: false,
        pause-block: u0,
        violations: u0,
        focus-score: u100
      })
      
      (var-set total-sessions session-id)
      (ok session-id)
    )
  )
)

(define-public (pause-session)
  (let ((session (unwrap! (map-get? active-sessions tx-sender) ERR-SESSION-NOT-FOUND)))
    (asserts! (not (get is-paused session)) ERR-ALREADY-PAUSED)
    
    (map-set active-sessions tx-sender (merge session {
      is-paused: true,
      pause-block: stacks-block-height
    }))
    (ok true)
  )
)

(define-public (resume-session)
  (let ((session (unwrap! (map-get? active-sessions tx-sender) ERR-SESSION-NOT-FOUND)))
    (asserts! (get is-paused session) ERR-NOT-PAUSED)
    
    ;; Calculate pause duration and add as violation if too long
    (let ((pause-duration (- stacks-block-height (get pause-block session))))
      (if (> pause-duration u10)  ;; More than 10 blocks is considered a violation
        (map-set active-sessions tx-sender (merge session {
          is-paused: false,
          pause-block: u0,
          violations: (+ (get violations session) u1)
        }))
        (map-set active-sessions tx-sender (merge session {
          is-paused: false,
          pause-block: u0
        }))
      )
    )
    (ok true)
  )
)

(define-public (record-focus-violation (violation-type (string-ascii 32)) (duration-seconds uint))
  (let (
    (session (unwrap! (map-get? active-sessions tx-sender) ERR-SESSION-NOT-FOUND))
    (new-violations (+ (get violations session) u1))
    (new-focus-score (calculate-focus-score new-violations (get work-duration session)))
  )
    (asserts! (not (get is-paused session)) ERR-SESSION-NOT-ACTIVE)
    
    ;; Log the violation
    (map-set violation-log
      { user: tx-sender, session-id: (get session-id session), violation-id: new-violations }
      {
        violation-block: stacks-block-height,
        violation-type: violation-type,
        duration-seconds: duration-seconds,
        penalty-applied: (>= new-violations MAX-VIOLATIONS-ALLOWED)
      }
    )
    
    ;; Update session with violation
    (map-set active-sessions tx-sender (merge session {
      violations: new-violations,
      focus-score: new-focus-score
    }))
    
    ;; Auto-pause if too many violations
    (if (>= new-violations MAX-VIOLATIONS-ALLOWED)
      (map-set active-sessions tx-sender (merge session {
        is-paused: true,
        pause-block: stacks-block-height,
        violations: new-violations,
        focus-score: new-focus-score
      }))
      true
    )
    
    (var-set total-violations (+ (var-get total-violations) u1))
    (ok new-violations)
  )
)

(define-public (complete-work-session)
  (let (
    (session (unwrap! (map-get? active-sessions tx-sender) ERR-SESSION-NOT-FOUND))
    (productivity (default-to 
      { total-work-sessions: u0, total-break-sessions: u0, completed-pomodoros: u0, total-focus-violations: u0,
        average-focus-score: u0, longest-streak: u0, current-streak: u0, total-work-minutes: u0 }
      (map-get? user-productivity tx-sender)
    ))
  )
    (asserts! (is-eq (get session-type session) SESSION-TYPE-WORK) ERR-SESSION-NOT-ACTIVE)
    
    ;; Save to history
    (map-set session-history
      { user: tx-sender, session-id: (get session-id session) }
      {
        session-type: SESSION-TYPE-WORK,
        start-block: (get start-block session),
        end-block: stacks-block-height,
        completed: true,
        violations: (get violations session),
        focus-score: (get focus-score session),
        notes: "Work session completed"
      }
    )
    
    ;; Update productivity stats
    (map-set user-productivity tx-sender (merge productivity {
      total-work-sessions: (+ (get total-work-sessions productivity) u1),
      total-focus-violations: (+ (get total-focus-violations productivity) (get violations session)),
      current-streak: (+ (get current-streak productivity) u1),
      total-work-minutes: (+ (get total-work-minutes productivity) (get work-duration session))
    }))
    
    ;; Clear active session
    (map-delete active-sessions tx-sender)
    
    (var-set total-completed-pomodoros (+ (var-get total-completed-pomodoros) u1))
    (ok true)
  )
)

(define-public (start-break-session (is-long-break bool))
  (let (
    (session (unwrap! (map-get? active-sessions tx-sender) ERR-SESSION-NOT-FOUND))
    (session-id (+ (var-get total-sessions) u1))
    (break-type (if is-long-break SESSION-TYPE-LONG-BREAK SESSION-TYPE-SHORT-BREAK))
  )
    (map-set active-sessions tx-sender {
      session-id: session-id,
      session-type: break-type,
      start-block: stacks-block-height,
      work-duration: u0,
      break-duration: (get break-duration session),
      is-paused: false,
      pause-block: u0,
      violations: u0,
      focus-score: u100
    })
    
    (var-set total-sessions session-id)
    (ok session-id)
  )
)

(define-public (cancel-session)
  (let ((session (unwrap! (map-get? active-sessions tx-sender) ERR-SESSION-NOT-FOUND)))
    ;; Save to history as incomplete
    (map-set session-history
      { user: tx-sender, session-id: (get session-id session) }
      {
        session-type: (get session-type session),
        start-block: (get start-block session),
        end-block: stacks-block-height,
        completed: false,
        violations: (get violations session),
        focus-score: (get focus-score session),
        notes: "Session cancelled"
      }
    )
    
    ;; Reset streak on cancellation
    (let ((productivity (unwrap-panic (map-get? user-productivity tx-sender))))
      (map-set user-productivity tx-sender (merge productivity { current-streak: u0 }))
    )
    
    (map-delete active-sessions tx-sender)
    (ok true)
  )
)

;; title: pomodoro-failsafe-arbiter
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

