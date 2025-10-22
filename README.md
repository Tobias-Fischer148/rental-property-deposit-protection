# Rental Property Deposit Protection

A transparent blockchain-based system that protects both tenants and landlords by holding security deposits in smart contracts with clear, automated rules for damage assessment and return.

## Overview

This system eliminates the common problem of withheld deposits while ensuring landlords can recover legitimate repair costs. It provides a fair, transparent, and automated approach to security deposit management through blockchain technology.

## Key Features

### Move-In/Move-Out Documentation
- Timestamped, hash-verified photos and videos of property conditions
- Professional inspection reports with standardized criteria
- Maintenance request histories and authorized repair documentation
- Local market repair cost databases for consistent evaluations

### Automated Deposit Management
- Smart contract-based escrow holding deposits securely
- Automated release triggers based on condition assessments
- Multi-party signature requirements for damage claims
- Integration with certified property assessors for dispute resolution
- Partial releases for approved deductions
- Interest accrual and automated compliance with local tenant protection laws

## Smart Contracts

### 1. Property Condition Ledger
Manages comprehensive documentation of property conditions throughout the lease lifecycle:
- Stores immutable records of property conditions at lease start and end
- Maintains professional inspection reports and maintenance histories
- Implements standardized damage assessment criteria
- Provides local market repair cost databases for fair evaluations

### 2. Deposit Escrow and Arbitration
Handles secure deposit holding and dispute resolution:
- Holds security deposits with automated release mechanisms
- Manages multi-party approvals for damage claims
- Integrates certified property assessors for neutral evaluations
- Handles partial releases and interest calculations
- Ensures compliance with local tenant protection regulations

## Benefits

**For Tenants:**
- Transparent documentation of property conditions
- Fair, standardized damage assessments
- Automated deposit returns when conditions are met
- Third-party mediation for disputes

**For Landlords:**
- Protected ability to recover legitimate repair costs
- Clear documentation trail for damage claims
- Reduced administrative burden
- Compliance with local regulations

## Technology Stack

- **Blockchain Platform:** Stacks (Clarity Smart Contracts)
- **Development Tool:** Clarinet
- **Language:** Clarity

## Getting Started

### Prerequisites
- Clarinet installed ([Installation Guide](https://docs.hiro.so/clarinet/installation))
- Node.js and npm

### Installation

```bash
# Clone the repository
git clone https://github.com/Tobias-Fischer148/rental-property-deposit-protection.git

# Navigate to project directory
cd rental-property-deposit-protection

# Install dependencies
npm install

# Check contract syntax
clarinet check

# Run tests
npm test
```

## Development

### Project Structure
```
rental-property-deposit-protection/
├── contracts/              # Smart contract files
├── tests/                  # Contract test files
├── settings/               # Network configurations
├── Clarinet.toml          # Project configuration
└── package.json           # Dependencies
```

### Testing
```bash
# Run all tests
clarinet test

# Check contract syntax
clarinet check
```

## License

MIT License

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## Contact

For questions or support, please open an issue in the GitHub repository.
