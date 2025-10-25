# 🚗 Car Usage-Based Insurance

> 🛡️ IoT-powered smart contract that dynamically adjusts car insurance premiums based on real-time driving telemetry data

## 📋 Overview

This Clarity smart contract revolutionizes car insurance by using IoT telemetry data to create personalized, usage-based premiums. Safe drivers pay less, reckless drivers pay more - all automatically calculated based on real driving behavior.

## ✨ Features

- 🚗 **Policy Management** - Create and manage car insurance policies
- 📡 **IoT Integration** - Register and authenticate IoT devices for telemetry
- 📊 **Dynamic Pricing** - Real-time premium adjustments based on driving behavior  
- 🎯 **Risk Assessment** - Automated risk scoring using telemetry data
- 💰 **Claims Processing** - Transparent claim filing and approval system
- 🔐 **Secure Authentication** - Device authorization and policy holder verification
- 📈 **Telemetry Tracking** - Monitor miles, speed violations, harsh driving events
- 💳 **Balance Management** - Premium payments and account balance tracking

## 🚀 Quick Start

### Prerequisites

- [Clarinet](https://docs.hiro.so/clarinet) installed
- [Stacks CLI](https://docs.hiro.so/stacks-cli) (optional)

### Installation

```bash
git clone https://github.com/your-username/Car-Usage-Based-Insurance.git
cd Car-Usage-Based-Insurance
clarinet check
```

### Running Tests

```bash
clarinet test
```

## 📖 Usage Guide

### 🔧 1. Create Insurance Policy

Create a new car insurance policy:

```clarity
(contract-call? .car-usage-insurance create-policy "VIN123456789")
```

### 💰 2. Pay Premium

Add funds to your policy balance:

```clarity
(contract-call? .car-usage-insurance pay-premium u1 u2000)
```

### 📡 3. Register IoT Device

Connect your car's IoT device:

```clarity
(contract-call? .car-usage-insurance register-iot-device "DEVICE001" "VIN123456789" u1)
```

### 📊 4. Submit Telemetry Data

IoT devices automatically submit driving data:

```clarity
(contract-call? .car-usage-insurance submit-telemetry 
  "DEVICE001"  ; device-id
  u150         ; miles driven
  u65          ; average speed
  u2           ; harsh braking events
  u1           ; harsh acceleration events
  u0           ; speed violations
  u20)         ; night driving hours
```

### 🎯 5. Update Risk Assessment

Trigger premium recalculation:

```clarity
(contract-call? .car-usage-insurance update-risk-assessment u1)
```

### 📝 6. File Insurance Claim

Submit a claim for damages:

```clarity
(contract-call? .car-usage-insurance file-claim u1 u1500 "Minor fender bender")
```

### 💡 7. Get Premium Quote

Calculate premium based on driving history:

```clarity
(contract-call? .car-usage-insurance calculate-premium-quote u1000 u5 u2)
```

## 🏗️ Contract Architecture

### Core Data Structures

| Structure | Purpose |
|-----------|---------|
| 📋 **policies** | Store policy details, balances, and risk scores |
| 📡 **telemetry-data** | IoT driving data with timestamps |  
| 🎫 **claims** | Insurance claim records and status |
| 📱 **iot-devices** | Registered IoT device authentication |

### Risk Scoring Algorithm

The contract uses a sophisticated risk scoring system:

```
Risk Score = Miles Factor + Harsh Events Factor + Speed Violations Factor

Miles Factor:
- < 500 miles: 10 points
- 500-1000 miles: 20 points  
- > 1000 miles: 30 points

Harsh Events: 15 points each
Speed Violations: 25 points each
```

### Premium Calculation

```
Dynamic Premium = Base Premium × (Risk Score / 100)
Maximum Premium: 5000 STX
```

## 🔧 Core Functions

### Public Functions

| Function | Description | Parameters |
|----------|-------------|------------|
| `create-policy` | 📝 Create new insurance policy | `vehicle-id` |
| `pay-premium` | 💰 Add funds to policy balance | `policy-id`, `amount` |
| `register-iot-device` | 📱 Register IoT device | `device-id`, `vehicle-id`, `policy-id` |
| `submit-telemetry` | 📊 Submit driving data | `device-id`, telemetry data |
| `update-risk-assessment` | 🎯 Recalculate risk/premium | `policy-id` |
| `process-telemetry-batch` | 📈 Bulk telemetry processing | `policy-id`, aggregated data |
| `file-claim` | 📝 Submit insurance claim | `policy-id`, `amount`, `description` |
| `process-claim` | ✅ Approve/reject claim | `claim-id`, `approve` |
| `deactivate-policy` | 🚫 Deactivate policy | `policy-id` |

### Read-Only Functions

| Function | Description | Parameters |
|----------|-------------|------------|
| `get-policy` | 📋 Get policy details | `policy-id` |
| `get-telemetry` | 📡 Get telemetry data | `vehicle-id`, `timestamp` |
| `get-claim` | 🎫 Get claim details | `claim-id` |
| `get-device` | 📱 Get device info | `device-id` |
| `calculate-premium-quote` | 💰 Calculate premium estimate | `miles`, `harsh-events`, `violations` |
| `get-contract-stats` | 📊 Get contract statistics | None |

## 📊 Telemetry Data Points

The contract tracks these key driving metrics:

- 🛣️ **Miles Driven** - Total distance traveled
- ⚡ **Average Speed** - Speed behavior analysis  
- 🚨 **Harsh Braking** - Sudden deceleration events
- 🏃 **Harsh Acceleration** - Aggressive acceleration
- 🚔 **Speed Violations** - Exceeding speed limits
- 🌙 **Night Driving** - Hours driven at night

## 🛡️ Security Features

- 🔐 **Role-Based Access** - Policy holder and contract owner permissions
- ✅ **Input Validation** - Comprehensive parameter checking
- 🛡️ **Device Authentication** - IoT device authorization system
- 💰 **Balance Protection** - Insufficient funds prevention
- 📊 **Transparent Tracking** - Immutable telemetry records
- 🚫 **Double Processing** - Claim duplicate prevention

## 🎯 Error Codes

| Code | Error | Description |
|------|-------|-------------|
| `u100` | 🚫 NOT-AUTHORIZED | Insufficient permissions |
| `u101` | 📋 POLICY-NOT-FOUND | Policy doesn't exist |
| `u102` | ❌ INVALID-AMOUNT | Invalid amount specified |
| `u103` | ⏰ POLICY-EXPIRED | Policy is inactive/expired |
| `u104` | 💸 INSUFFICIENT-BALANCE | Not enough funds |
| `u105` | 📡 INVALID-TELEMETRY | Invalid telemetry data |
| `u106` | 🎫 CLAIM-EXISTS | Claim already processed |
| `u107` | 🔍 CLAIM-NOT-FOUND | Claim doesn't exist |
| `u108` | 🎯 INVALID-RISK-SCORE | Risk score calculation error |

## 🔄 Policy Lifecycle

```
🆕 Create Policy → 📱 Register IoT → 📊 Submit Telemetry → 🎯 Update Risk → 💰 Adjust Premium
                                    ↓
                                📝 File Claim → ✅ Process Claim → 💳 Payout
```

## 🌟 Use Cases

- 🚗 **Personal Auto Insurance** - Individual driver policies
- 🚛 **Fleet Management** - Commercial vehicle insurance
- 🏢 **Corporate Programs** - Employee vehicle coverage
- 📱 **InsurTech Apps** - Integration with mobile applications
- 🤖 **Autonomous Vehicles** - Future self-driving car insurance

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Feature: amazing new capability'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## 📄 License

This project is licensed under the MIT License.

## 🆘 Support

For support and questions, please open an issue on GitHub.

---

Built with ❤️ using Clarity and Stacks | Powered by IoT telemetry 🚗📡
