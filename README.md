# 🛡️ Reentrancy Guard Example

A **secure smart contract** demonstrating safe withdrawal patterns and reentrancy protection in Clarity. This contract teaches essential security practices for DeFi applications! 🔒

## 🌟 Features

- ✅ **Reentrancy Protection** - Prevents malicious recursive calls
- 💰 **Safe Deposits & Withdrawals** - Secure fund management
- 🚨 **Emergency Controls** - Owner can pause operations
- 📊 **User Statistics** - Track deposits and withdrawals
- 🔄 **Partial Withdrawals** - Withdraw by percentage
- 🛑 **Emergency Withdrawals** - Quick full balance withdrawal

## 🚀 Getting Started

### Prerequisites
- Clarinet installed
- Basic understanding of Clarity smart contracts

### Installation

```bash
clarinet new my-reentrancy-project
cd my-reentrancy-project
```

Copy the contract code into `contracts/reentrancy-guard-example.clar`

## 📖 Usage

### Initialize Contract
```clarity
(contract-call? .reentrancy-guard-example initialize-contract)
```

### Make a Deposit
```clarity
(contract-call? .reentrancy-guard-example deposit u1000000)
```

### Withdraw Funds
```clarity
(contract-call? .reentrancy-guard-example withdraw u500000)
```

### Partial Withdrawal (50%)
```clarity
(contract-call? .reentrancy-guard-example partial-withdraw u50)
```

### Emergency Withdrawal
```clarity
(contract-call? .reentrancy-guard-example emergency-withdraw)
```

## 🔍 Read-Only Functions

### Check User Balance
```clarity
(contract-call? .reentrancy-guard-example get-balance 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

### Get User Statistics
```clarity
(contract-call? .reentrancy-guard-example get-user-stats 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

### Contract Statistics
```clarity
(contract-call? .reentrancy-guard-example get-contract-stats)
```

## 🛡️ Security Features

### Reentrancy Protection
- **Withdrawal locks** prevent recursive calls during withdrawals
- **State updates** happen before external calls
- **Automatic cleanup** on failed transactions

### Access Controls
- **Owner-only functions** for emergency controls
- **Contract caller validation** prevents proxy attacks
- **Emergency stop mechanism** for critical situations

## 🧪 Testing

Run the test suite:

```bash
clarinet test
```

Check contract syntax:

```bash
clarinet check
```

## 📋 Error Codes

| Code | Description |
|------|-------------|
| u100 | Unauthorized access |
| u101 | Insufficient balance |
| u102 | Reentrancy detected |
| u103 | Invalid amount |
| u104 | Transfer failed |
| u105 | Already initialized |
| u106 | Not initialized |

## 🎯 Learning Objectives

This contract demonstrates:
- ✅ **Checks-Effects-Interactions** pattern
- ✅ **Reentrancy guard** implementation
- ✅ **Safe state management**
- ✅ **Emergency controls**
- ✅ **Input validation**
- ✅ **Error handling**

## 🤝 Contributing

Feel free to submit issues and enhancement requests!

## 📄 License

This project is for educational purposes. Use at your own risk in production environments.

---

**⚠️ Security Notice**: This is an educational example. Always conduct thorough security audits before deploying to mainnet!
```

**Git Commit Message:**
```
feat: implement reentrancy guard example with secure withdrawal patterns
```

**GitHub Pull Request Title:**
```
🛡️ Add Reentrancy Guard Example Contract with Security Patterns
```

**GitHub Pull Request Description:**
```
## 🛡️ Reentrancy Guard Example Implementation

This PR adds a comprehensive reentrancy guard example contract that demonstrates secure withdrawal patterns and teaches essential smart contract security practices.

### ✨ What's Added
- Complete reentrancy protection mechanism with withdrawal locks
- Safe deposit and withdrawal functions with proper state management
- Emergency controls and pause functionality
- Comprehensive user statistics and contract monitoring
- Partial and emergency withdrawal options
- Full test coverage and documentation

### 🔒 Security Features
- Checks-Effects-Interactions pattern implementation
- Reentrancy detection and prevention
- Input validation and error handling
- Owner access controls and emergency stops

### 📚 Educational Value
Perfect for developers learning secure smart contract patterns, DeFi security practices, and Clarity development best practices.

Ready for review and testing! 🚀

