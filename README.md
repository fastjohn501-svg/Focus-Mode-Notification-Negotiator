# Focus Mode Notification Negotiator

A decentralized smart contract system that brokers peace between deep work sessions and the constant stream of notifications, enabling users to maintain focus while keeping critical communications accessible.

## Overview

The Focus Mode Notification Negotiator provides a blockchain-based solution for managing notification preferences during focused work sessions. Built on Stacks blockchain using Clarity smart contracts, this system ensures transparent, verifiable, and user-controlled notification management.

## Problem Statement

In today's hyper-connected world, maintaining deep focus is increasingly difficult. While "Do Not Disturb" modes exist, they often:
- Block all notifications indiscriminately
- Lack flexibility for truly critical alerts
- Don't account for context-aware importance
- Fail to adapt to workflow patterns (like Pomodoro technique)

## Solution

This project implements two complementary smart contracts that work together to create a sophisticated notification management system:

### 1. Do Not Disturb Hollow Oath Contract
Manages intelligent DND preferences that allow selective notification filtering based on:
- Contact priority levels
- Emergency override rules
- Time-based exceptions
- Custom whitelist/blacklist configurations

### 2. Pomodoro Failsafe Arbiter Contract
Implements Pomodoro timer management with behavioral safeguards:
- Tracks work/break intervals
- Monitors user focus violations (like alt-tabbing)
- Adjusts notification permissions based on session state
- Provides productivity analytics and session history

## Key Features

- **Decentralized Control**: All notification preferences stored on-chain
- **Transparent Logic**: Smart contract rules are publicly auditable
- **User Sovereignty**: Complete control over notification rules and data
- **Tamper-Proof History**: Immutable record of focus sessions and violations
- **Extensible Design**: Easy integration with existing notification systems

## Architecture

```
┌─────────────────────────────────────────┐
│   Focus Mode Notification Negotiator    │
├─────────────────────────────────────────┤
│                                         │
│  ┌───────────────────────────────────┐ │
│  │ do-not-disturb-hollow-oath.clar   │ │
│  │  - DND preferences management     │ │
│  │  - Priority contact filtering     │ │
│  │  - Emergency overrides            │ │
│  └───────────────────────────────────┘ │
│                                         │
│  ┌───────────────────────────────────┐ │
│  │ pomodoro-failsafe-arbiter.clar    │ │
│  │  - Timer session management       │ │
│  │  - Focus violation tracking       │ │
│  │  - Productivity analytics         │ │
│  └───────────────────────────────────┘ │
│                                         │
└─────────────────────────────────────────┘
```

## Smart Contracts

### do-not-disturb-hollow-oath.clar
Manages DND preferences with configurable rules for notification filtering based on contact priority, time windows, and emergency conditions.

### pomodoro-failsafe-arbiter.clar
Implements Pomodoro technique with focus monitoring, automatic timer adjustments, and productivity tracking.

## Use Cases

1. **Deep Work Sessions**: Enable DND while allowing emergency contacts
2. **Meeting Focus**: Auto-adjust notification priorities during scheduled events
3. **Productivity Tracking**: Monitor focus patterns and interruption frequency
4. **Team Coordination**: Share focus status with team members
5. **Habit Building**: Track consistency in maintaining focus sessions

## Technology Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Clarinet test suite

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for contract deployment
- Node.js and npm (for testing infrastructure)

### Installation

```bash
# Clone the repository
git clone https://github.com/fastjohn501-svg/Focus-Mode-Notification-Negotiator.git
cd Focus-Mode-Notification-Negotiator

# Check contract syntax
clarinet check

# Run tests
clarinet test
```

### Development

```bash
# Create a new contract
clarinet contract new <contract-name>

# Launch Clarinet console
clarinet console

# Deploy to testnet
clarinet deploy --testnet
```

## Contract Interaction Examples

### Setting DND Preferences
```clarity
(contract-call? .do-not-disturb-hollow-oath set-dnd-status true u60)
```

### Starting a Pomodoro Session
```clarity
(contract-call? .pomodoro-failsafe-arbiter start-pomodoro u25 u5)
```

### Checking Focus Status
```clarity
(contract-call? .pomodoro-failsafe-arbiter get-session-status tx-sender)
```

## Security Considerations

- All user data is controlled by the user's principal
- No external admin privileges or backdoors
- Immutable contract logic after deployment
- Clear error handling and validation

## Future Enhancements

- [ ] Integration with major notification platforms
- [ ] Machine learning for intelligent priority detection
- [ ] Cross-contract notifications for team focus modes
- [ ] NFT achievements for focus streaks
- [ ] DAO governance for feature additions

## Contributing

Contributions are welcome! Please feel free to submit issues and pull requests.

## License

MIT License - see LICENSE file for details

## Support

For questions or support, please open an issue on GitHub.

## Acknowledgments

Built with the Stacks blockchain ecosystem and Clarity smart contract language. Special thanks to the Hiro team for Clarinet development tools.

---

**Disclaimer**: This is an experimental project. Use at your own risk. Smart contracts are immutable once deployed, so thorough testing is essential.
