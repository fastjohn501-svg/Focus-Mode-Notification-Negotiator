;; do-not-disturb-hollow-oath.clar
;; Enables DND while allowing critical pings like memes from three group chats
;; Manages intelligent notification filtering based on priority levels and custom rules

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-PRIORITY (err u101))
(define-constant ERR-CONTACT-NOT-FOUND (err u102))
(define-constant ERR-INVALID-DURATION (err u103))
(define-constant ERR-DND-NOT-ACTIVE (err u104))
(define-constant ERR-ALREADY-EXISTS (err u105))
(define-constant ERR-INVALID-TIME-WINDOW (err u106))
(define-constant ERR-EMERGENCY-OVERRIDE (err u107))

;; Priority levels
(define-constant PRIORITY-CRITICAL u5)
(define-constant PRIORITY-HIGH u4)
(define-constant PRIORITY-MEDIUM u3)
(define-constant PRIORITY-LOW u2)
(define-constant PRIORITY-MUTED u1)

;; Maximum contacts per user
(define-constant MAX-CONTACTS u100)

;; Data variables
(define-data-var contract-owner principal tx-sender)
(define-data-var total-users uint u0)
(define-data-var total-contacts uint u0)

;; Maps for DND status tracking
(define-map dnd-status
  principal
  {
    is-active: bool,
    start-time: uint,
    duration-minutes: uint,
    allow-emergency: bool,
    whitelist-enabled: bool
  }
)

;; Priority contacts whitelist
(define-map priority-contacts
  { user: principal, contact-id: (string-ascii 64) }
  {
    priority-level: uint,
    is-whitelisted: bool,
    notification-count: uint,
    last-notification: uint,
    contact-name: (string-ascii 128)
  }
)

;; Time-based exception windows
(define-map time-windows
  { user: principal, window-id: uint }
  {
    start-hour: uint,
    end-hour: uint,
    days-of-week: (list 7 uint),
    allow-notifications: bool
  }
)

;; Emergency override settings
(define-map emergency-settings
  principal
  {
    enabled: bool,
    keyword-triggers: (list 10 (string-ascii 32)),
    max-attempts: uint,
    cooldown-minutes: uint
  }
)

;; User statistics
(define-map user-stats
  principal
  {
    total-dnd-sessions: uint,
    total-notifications-blocked: uint,
    total-notifications-allowed: uint,
    total-emergency-overrides: uint,
    contact-count: uint
  }
)

;; Read-only functions

(define-read-only (get-dnd-status (user principal))
  (ok (default-to 
    { is-active: false, start-time: u0, duration-minutes: u0, allow-emergency: false, whitelist-enabled: false }
    (map-get? dnd-status user)
  ))
)

(define-read-only (get-contact-info (user principal) (contact-id (string-ascii 64)))
  (ok (map-get? priority-contacts { user: user, contact-id: contact-id }))
)

(define-read-only (is-dnd-active (user principal))
  (let ((status (unwrap! (map-get? dnd-status user) false)))
    (get is-active status)
  )
)

(define-read-only (should-allow-notification (user principal) (contact-id (string-ascii 64)) (is-emergency bool))
  (let (
    (dnd-state (unwrap! (map-get? dnd-status user) (ok false)))
    (contact (map-get? priority-contacts { user: user, contact-id: contact-id }))
  )
    (if (not (get is-active dnd-state))
      (ok true)
      (if (and is-emergency (get allow-emergency dnd-state))
        (ok true)
        (if (is-none contact)
          (ok false)
          (let ((contact-data (unwrap-panic contact)))
            (if (and (get is-whitelisted contact-data) (>= (get priority-level contact-data) PRIORITY-HIGH))
              (ok true)
              (ok false)
            )
          )
        )
      )
    )
  )
)

(define-read-only (get-user-stats (user principal))
  (ok (default-to
    { total-dnd-sessions: u0, total-notifications-blocked: u0, total-notifications-allowed: u0, total-emergency-overrides: u0, contact-count: u0 }
    (map-get? user-stats user)
  ))
)

(define-read-only (get-total-users)
  (ok (var-get total-users))
)

(define-read-only (get-total-contacts)
  (ok (var-get total-contacts))
)

;; Public functions

(define-public (set-dnd-status (active bool) (duration uint) (allow-emergency bool))
  (begin
    (asserts! (> duration u0) ERR-INVALID-DURATION)
    (asserts! (<= duration u1440) ERR-INVALID-DURATION) ;; Max 24 hours
    
    (map-set dnd-status tx-sender {
      is-active: active,
      start-time: stacks-block-height,
      duration-minutes: duration,
      allow-emergency: allow-emergency,
      whitelist-enabled: true
    })
    
    ;; Update stats
    (let ((stats (default-to 
      { total-dnd-sessions: u0, total-notifications-blocked: u0, total-notifications-allowed: u0, total-emergency-overrides: u0, contact-count: u0 }
      (map-get? user-stats tx-sender)
    )))
      (map-set user-stats tx-sender (merge stats { total-dnd-sessions: (+ (get total-dnd-sessions stats) u1) }))
    )
    
    ;; Increment total users if first time
    (if (is-none (map-get? user-stats tx-sender))
      (var-set total-users (+ (var-get total-users) u1))
      true
    )
    
    (ok active)
  )
)

(define-public (disable-dnd)
  (let ((status (unwrap! (map-get? dnd-status tx-sender) ERR-DND-NOT-ACTIVE)))
    (asserts! (get is-active status) ERR-DND-NOT-ACTIVE)
    
    (map-set dnd-status tx-sender (merge status { is-active: false }))
    (ok true)
  )
)

(define-public (add-priority-contact (contact-id (string-ascii 64)) (priority uint) (contact-name (string-ascii 128)))
  (begin
    (asserts! (>= priority PRIORITY-MUTED) ERR-INVALID-PRIORITY)
    (asserts! (<= priority PRIORITY-CRITICAL) ERR-INVALID-PRIORITY)
    
    ;; Check if contact already exists
    (asserts! (is-none (map-get? priority-contacts { user: tx-sender, contact-id: contact-id })) ERR-ALREADY-EXISTS)
    
    (map-set priority-contacts 
      { user: tx-sender, contact-id: contact-id }
      {
        priority-level: priority,
        is-whitelisted: (>= priority PRIORITY-HIGH),
        notification-count: u0,
        last-notification: u0,
        contact-name: contact-name
      }
    )
    
    ;; Update contact count
    (let ((stats (default-to 
      { total-dnd-sessions: u0, total-notifications-blocked: u0, total-notifications-allowed: u0, total-emergency-overrides: u0, contact-count: u0 }
      (map-get? user-stats tx-sender)
    )))
      (map-set user-stats tx-sender (merge stats { contact-count: (+ (get contact-count stats) u1) }))
    )
    
    (var-set total-contacts (+ (var-get total-contacts) u1))
    (ok true)
  )
)

(define-public (update-contact-priority (contact-id (string-ascii 64)) (new-priority uint))
  (let ((contact (unwrap! (map-get? priority-contacts { user: tx-sender, contact-id: contact-id }) ERR-CONTACT-NOT-FOUND)))
    (asserts! (>= new-priority PRIORITY-MUTED) ERR-INVALID-PRIORITY)
    (asserts! (<= new-priority PRIORITY-CRITICAL) ERR-INVALID-PRIORITY)
    
    (map-set priority-contacts
      { user: tx-sender, contact-id: contact-id }
      (merge contact { 
        priority-level: new-priority,
        is-whitelisted: (>= new-priority PRIORITY-HIGH)
      })
    )
    (ok true)
  )
)

(define-public (remove-priority-contact (contact-id (string-ascii 64)))
  (let ((contact (unwrap! (map-get? priority-contacts { user: tx-sender, contact-id: contact-id }) ERR-CONTACT-NOT-FOUND)))
    (map-delete priority-contacts { user: tx-sender, contact-id: contact-id })
    
    ;; Update contact count
    (let ((stats (unwrap-panic (map-get? user-stats tx-sender))))
      (map-set user-stats tx-sender (merge stats { contact-count: (- (get contact-count stats) u1) }))
    )
    
    (var-set total-contacts (- (var-get total-contacts) u1))
    (ok true)
  )
)

(define-public (record-notification (contact-id (string-ascii 64)) (was-allowed bool))
  (let (
    (contact (unwrap! (map-get? priority-contacts { user: tx-sender, contact-id: contact-id }) ERR-CONTACT-NOT-FOUND))
    (stats (default-to 
      { total-dnd-sessions: u0, total-notifications-blocked: u0, total-notifications-allowed: u0, total-emergency-overrides: u0, contact-count: u0 }
      (map-get? user-stats tx-sender)
    ))
  )
    ;; Update contact notification count
    (map-set priority-contacts
      { user: tx-sender, contact-id: contact-id }
      (merge contact {
        notification-count: (+ (get notification-count contact) u1),
        last-notification: stacks-block-height
      })
    )
    
    ;; Update user stats
    (map-set user-stats tx-sender 
      (if was-allowed
        (merge stats { total-notifications-allowed: (+ (get total-notifications-allowed stats) u1) })
        (merge stats { total-notifications-blocked: (+ (get total-notifications-blocked stats) u1) })
      )
    )
    
    (ok true)
  )
)

(define-public (trigger-emergency-override)
  (let (
    (dnd-state (unwrap! (map-get? dnd-status tx-sender) ERR-DND-NOT-ACTIVE))
    (stats (default-to 
      { total-dnd-sessions: u0, total-notifications-blocked: u0, total-notifications-allowed: u0, total-emergency-overrides: u0, contact-count: u0 }
      (map-get? user-stats tx-sender)
    ))
  )
    (asserts! (get is-active dnd-state) ERR-DND-NOT-ACTIVE)
    (asserts! (get allow-emergency dnd-state) ERR-NOT-AUTHORIZED)
    
    ;; Temporarily disable DND for emergency
    (map-set dnd-status tx-sender (merge dnd-state { is-active: false }))
    
    ;; Update emergency override count
    (map-set user-stats tx-sender (merge stats { total-emergency-overrides: (+ (get total-emergency-overrides stats) u1) }))
    
    (ok true)
  )
)

;; title: do-not-disturb-hollow-oath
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

