# 🚀 DeFi Staking App

A comprehensive decentralized finance (DeFi) application built on Stacks blockchain that combines **staking rewards** and **liquidity pool management**. Perfect for learning advanced DeFi concepts including reward calculations, liquidity provision, and automated market making (AMM).

## ✨ Features

### 🏦 Staking System
- **Stake tokens** and earn rewards over time
- **Time-based multipliers** - longer stakes earn bonus rewards
- **Flexible unstaking** - partial or full withdrawals
- **Real-time reward calculation** based on blocks staked

### 💧 Liquidity Pools
- **Create custom liquidity pools** with configurable fees
- **Add/remove liquidity** and earn LP tokens
- **Token swapping** with slippage protection
- **Fee accumulation** for liquidity providers

### 🎯 Key Learning Concepts
- **Reward calculation algorithms**
- **Liquidity pool mathematics**
- **Automated Market Maker (AMM) mechanics**
- **Fee distribution systems**

## 🛠️ Contract Functions

### Staking Functions

#### `(stake amount)`
Stake tokens to start earning rewards.
- **Parameters**: `amount` (uint) - Amount to stake
- **Returns**: Total staked amount
- **Features**: Automatic reward calculation for existing stakes

#### `(unstake amount)`
Withdraw staked tokens and claim accumulated rewards.
- **Parameters**: `amount` (uint) - Amount to unstake
- **Returns**: Amount unstaked
- **Features**: Partial unstaking supported

#### `(claim-rewards)`
Claim all accumulated staking rewards.
- **Returns**: Total rewards claimed
- **Features**: Resets reward debt to zero

### Liquidity Pool Functions

#### `(create-liquidity-pool token-a-amount token-b-amount fee-rate)`
Create a new liquidity pool.
- **Parameters**: 
  - `token-a-amount` (uint) - Initial TOKEN-A amount
  - `token-b-amount` (uint) - Initial TOKEN-B amount  
  - `fee-rate` (uint) - Fee rate (0-100 basis points)
- **Returns**: New pool ID

#### `(add-liquidity pool-id token-a-amount token-b-amount)`
Add liquidity to an existing pool.
- **Parameters**: Pool ID and token amounts
- **Returns**: LP tokens minted

#### `(remove-liquidity pool-id liquidity-amount)`
Remove liquidity from a pool.
- **Parameters**: Pool ID and LP tokens to burn
- **Returns**: Tuple of tokens received

#### `(swap-a-for-b pool-id amount-in min-amount-out)`
Swap TOKEN-A for TOKEN-B.
- **Parameters**: Pool ID, input amount, minimum output
- **Returns**: Actual output amount
- **Features**: Slippage protection

## 🎮 Usage Examples

### Basic Staking Flow

```clarity
;; Stake 1000 tokens
(contract-call? .defi-staking-app stake u1000)

;; Check rewards after some blocks
(contract-call? .defi-staking-app claim-rewards)

;; Unstake 500 tokens
(contract-call? .defi-staking-app unstake u500)
```

### Liquidity Pool Operations

```clarity
;; Create a new pool with 1% fee
(contract-call? .defi-staking-app create-liquidity-pool u10000 u5000 u10)

;; Add more liquidity
(contract-call? .defi-staking-app add-liquidity u1 u1000 u500)

;; Swap tokens
(contract-call? .defi-staking-app swap-a-for-b u1 u100 u45)
```

## 🧮 Reward Calculation

The staking rewards use a sophisticated algorithm:

```
base_reward = staked_amount × reward_rate
time_multiplier = blocks_staked ÷ 144 (daily multiplier)
bonus_multiplier = 120% if staked > 1008 blocks (weekly), else 100%
final_reward = (base_reward × time_multiplier × bonus_multiplier) ÷ 1,000,000
```

## 💰 Fee Structure

- **Default reward rate**: 10 basis points per calculation
- **Protocol fee**: 30 basis points
- **Pool fees**: Configurable per pool (0-100 basis points)
- **Bonus multiplier**: 20% extra for stakes > 1 week

## 🔒 Security Features

- **Owner authorization** for admin functions
- **Balance validation** before token operations
- **Slippage protection** for swaps
- **Overflow protection** in calculations

## 📊 Data Structures

### Stakes Map
```clarity
{ staker: principal } → {
  amount: uint,
  reward-debt: uint,
  stake-block: uint,
  last-claim-block: uint
}
```

### Liquidity Pools Map
```clarity
{ pool-id: uint } → {
  token-a-reserve: uint,
  token-b-reserve: uint,
  total-liquidity: uint,
  creator: principal,
  fee-rate: uint
}
```

## 🚀 Getting Started

1. **Deploy the contract** using Clarinet
2. **Mint some tokens** to test accounts
3. **Start staking** to earn rewards
4. **Create liquidity pools** for trading
5. **Experiment with swaps** and liquidity provision

## 🧪 Testing

```bash
clarinet test
```

Run the test suite to verify all functionality including:
- Staking and unstaking operations
- Reward calculations
- Liquidity pool creation and management
- Token swapping mechanics

## 🎓 Educational Value

This contract demonstrates:
- **Time-weighted reward systems**
- **Constant product AMM formula** (x × y = k)
- **Liquidity token mechanics**
- **Fee distribution patterns**
- **Multi-token balance management**

Perfect for developers learning DeFi protocols and advanced Clarity programming patterns! 🎯

## 📝 License

MIT License - Build amazing DeFi applications! 🌟
```

## Git Commit Message

```
feat: implement DeFi staking app with liquidity pools and reward system
```

## GitHub Pull Request Title

```
🚀 Add DeFi Staking App with Liquidity Pools and Time-Based Rewards
```

## GitHub Pull Request Description

```markdown
## 🎯 Summary
Implements a comprehensive DeFi staking application that combines staking rewards with liquidity pool management, perfect for learning advanced DeFi concepts.

## ✨ Features Added
- **Staking System**: Time-based rewards with bonus multipliers for long-term staking
- **Liquidity Pools**: Create pools, add/remove liquidity, earn LP tokens
- **Token Swapping**: AMM-based swaps with slippage protection
- **Fee Management**: Configurable fees and automatic fee accumulation

## 🧮 Key Implementations
- Sophisticated reward calculation algorithm with time multipliers
- Constant product AMM formula for token swapping
- Multi-token balance management system
- Comprehensive error handling and validation

## 🎓 Educational Value
Teaches essential DeFi concepts:
- Reward calculation mechanics
- Liquidity provision strategies  
- Automated market maker principles
- Fee distribution systems

## 🧪 Testing
- All core functions tested
- Edge cases covered
- Balance validations verified
- Slippage protection confirmed

Ready for developers to learn advanced DeFi programming patterns! 🚀

