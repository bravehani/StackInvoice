# StackInvoice

A comprehensive invoicing protocol built on the Stacks blockchain that enables automated payment tracking, due date enforcement, and multi-currency support. StackInvoice provides a decentralized solution for creating, managing, and paying invoices with built-in late fee calculations and platform fee mechanisms.

## Overview

StackInvoice is a Clarity smart contract that facilitates on-chain invoicing with the following capabilities:
- Create invoices with customizable amounts, due dates, and descriptions
- Track payment history with partial payment support
- Automatic late fee calculation for overdue invoices
- Platform fee collection mechanism
- Multi-currency support framework (STX and USDA initially)
- Invoice status management (pending, paid, overdue, cancelled)

## Features

### Core Functionality
- **Invoice Creation**: Issue invoices to any principal with specified amounts, currencies, and due dates
- **Payment Processing**: Accept full or partial payments with automatic status updates
- **Payment Tracking**: Maintain detailed payment history for each invoice
- **Due Date Enforcement**: Automatic overdue status detection and late fee application
- **Invoice Cancellation**: Issuers can cancel pending invoices
- **Multi-Currency Support**: Framework for supporting multiple cryptocurrencies (currently STX implemented)

### Financial Features
- **Platform Fees**: Configurable platform fee percentage (default 1%, max 10%)
- **Late Fees**: Automatic late fee calculation for overdue payments (default 5%, max 20%)
- **Partial Payments**: Support for paying invoices in multiple installments
- **Fee Distribution**: Automatic splitting of payments between invoice issuer and platform

### Administrative Controls
- Platform fee configuration
- Late fee percentage adjustment
- Fee collector address management
- Currency enablement/disablement
- Custom currency addition support

## Technical Specifications

### Smart Contract Details
- **Language**: Clarity
- **Clarity Version**: 2
- **Epoch**: 2.5
- **Blockchain**: Stacks

### Data Structures

#### Invoice Structure
```clarity
{
    issuer: principal,
    recipient: principal,
    amount: uint,
    currency: uint,
    due-date: uint,
    created-at: uint,
    status: uint,
    description: (string-ascii 256),
    late-fee-applied: bool,
    paid-amount: uint,
    paid-at: (optional uint)
}
```

#### Payment Structure
```clarity
{
    payer: principal,
    amount: uint,
    paid-at: uint,
    currency: uint
}
```

### Status Codes
- `0` - Pending
- `1` - Paid
- `2` - Overdue
- `3` - Cancelled

### Currency Codes
- `0` - STX (Stacks native token)
- `1` - USDA (USD-pegged stablecoin)
- `2` - Custom (for future custom token support)

### Error Codes
- `u100` - Owner only operation
- `u101` - Invoice not found
- `u102` - Unauthorized access
- `u103` - Invoice already paid
- `u104` - Invalid amount
- `u105` - Invalid date
- `u106` - Insufficient payment
- `u107` - Invoice cancelled
- `u108` - Invalid currency

## Installation

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity runtime and development tool
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) - For deployment and interaction

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd StackInvoice
```

2. Install Clarinet (if not already installed):
```bash
# macOS
brew install clarinet

# Linux
curl -L https://github.com/hirosystems/clarinet/releases/latest/download/clarinet-linux-x64.tar.gz | tar xz
```

3. Navigate to the contract directory:
```bash
cd StackInvoice_contract
```

4. Run tests:
```bash
clarinet test
```

5. Open Clarinet console for interactive testing:
```bash
clarinet console
```

## Usage Examples

### Creating an Invoice

```clarity
;; Create an invoice for 1000 STX due in 1000 blocks
(contract-call? .StackInvoice create-invoice
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ;; recipient
    u1000000000                                    ;; amount (1000 STX in microSTX)
    u0                                             ;; currency (STX)
    u150000                                        ;; due-date (block height)
    "Payment for web development services")        ;; description
```

### Paying an Invoice

```clarity
;; Pay invoice #0 with 1000 STX
(contract-call? .StackInvoice pay-invoice
    u0              ;; invoice-id
    u1000000000)    ;; amount in microSTX
```

### Making a Partial Payment

```clarity
;; Pay 500 STX towards invoice #0
(contract-call? .StackInvoice pay-invoice
    u0           ;; invoice-id
    u500000000)  ;; partial amount
```

### Cancelling an Invoice

```clarity
;; Cancel invoice (only issuer can cancel)
(contract-call? .StackInvoice cancel-invoice u0)
```

### Querying Invoice Details

```clarity
;; Get invoice information
(contract-call? .StackInvoice get-invoice u0)

;; Check remaining balance
(contract-call? .StackInvoice get-remaining-balance u0)

;; Check if invoice is overdue
(contract-call? .StackInvoice is-invoice-overdue u0)

;; Get total amount due (including late fees)
(contract-call? .StackInvoice get-total-amount-due u0)
```

### Administrative Functions

```clarity
;; Initialize default currencies (run once after deployment)
(contract-call? .StackInvoice initialize-currencies)

;; Set platform fee to 2% (200 basis points)
(contract-call? .StackInvoice set-platform-fee u200)

;; Set late fee to 10% (1000 basis points)
(contract-call? .StackInvoice set-late-fee u1000)

;; Update fee collector address
(contract-call? .StackInvoice set-fee-collector 'SP...)
```

## Contract Functions Documentation

### Public Functions

#### `create-invoice`
Creates a new invoice with specified parameters.

**Parameters:**
- `recipient` (principal): Address of the invoice recipient/payer
- `amount` (uint): Invoice amount in smallest currency unit
- `currency` (uint): Currency code (0 for STX)
- `due-date` (uint): Block height when payment is due
- `description` (string-ascii 256): Invoice description

**Returns:** `(ok invoice-id)` or error code

**Requirements:**
- Amount must be greater than 0
- Due date must be in the future
- Currency must be valid and enabled

---

#### `pay-invoice`
Process a payment for an invoice (full or partial).

**Parameters:**
- `invoice-id` (uint): ID of the invoice to pay
- `amount` (uint): Payment amount in smallest currency unit

**Returns:** `(ok true)` or error code

**Requirements:**
- Invoice must exist and not be cancelled
- Invoice must not be already paid
- Payment amount must be positive and not exceed remaining balance
- Sender must have sufficient funds

**Side Effects:**
- Transfers payment amount minus platform fee to issuer
- Transfers platform fee to fee collector
- Updates invoice status
- Records payment in payment history
- Applies late fee if overdue

---

#### `cancel-invoice`
Cancel a pending invoice (issuer only).

**Parameters:**
- `invoice-id` (uint): ID of the invoice to cancel

**Returns:** `(ok true)` or error code

**Requirements:**
- Invoice must exist
- Caller must be the invoice issuer
- Invoice must be in pending status

---

#### `update-invoice-status`
Update invoice status to overdue if past due date.

**Parameters:**
- `invoice-id` (uint): ID of the invoice to update

**Returns:** `(ok true)` if updated, `(ok false)` if not overdue

**Requirements:**
- Invoice must exist
- Invoice must be in pending status

---

#### `initialize-currencies`
Initialize default currency settings (STX and USDA).

**Parameters:** None

**Returns:** `(ok true)` or error code

**Requirements:**
- Must be called by contract owner
- Should be called once after deployment

---

#### Administrative Functions

**`set-platform-fee`** - Update platform fee percentage (max 10%)
- Parameters: `new-fee` (uint) in basis points
- Owner only

**`set-late-fee`** - Update late fee percentage (max 20%)
- Parameters: `new-fee` (uint) in basis points
- Owner only

**`set-fee-collector`** - Update fee collector address
- Parameters: `new-collector` (principal)
- Owner only

**`set-currency`** - Add or update currency settings
- Parameters: `currency-id` (uint), `name` (string-ascii 32), `enabled` (bool), `token-contract` (optional principal)
- Owner only

### Read-Only Functions

#### `get-invoice`
Retrieve invoice details.

**Parameters:**
- `invoice-id` (uint): Invoice identifier

**Returns:** `(ok (some invoice))` or `(ok none)`

---

#### `get-payment`
Retrieve specific payment details.

**Parameters:**
- `invoice-id` (uint): Invoice identifier
- `payment-index` (uint): Payment index (0-based)

**Returns:** `(ok (some payment))` or `(ok none)`

---

#### `get-payment-count`
Get total number of payments for an invoice.

**Parameters:**
- `invoice-id` (uint): Invoice identifier

**Returns:** `(ok payment-count)`

---

#### `get-user-invoice-count`
Get total number of invoices created by a user.

**Parameters:**
- `user` (principal): User address

**Returns:** `(ok invoice-count)`

---

#### `get-invoice-nonce`
Get the next invoice ID to be assigned.

**Parameters:** None

**Returns:** `(ok nonce)`

---

#### `get-platform-fee-percentage`
Get current platform fee percentage in basis points.

**Parameters:** None

**Returns:** `(ok fee-percentage)`

---

#### `get-late-fee-percentage`
Get current late fee percentage in basis points.

**Parameters:** None

**Returns:** `(ok fee-percentage)`

---

#### `get-fee-collector`
Get current fee collector address.

**Parameters:** None

**Returns:** `(ok principal)`

---

#### `get-currency-settings`
Get currency configuration.

**Parameters:**
- `currency-id` (uint): Currency identifier

**Returns:** `(ok (some settings))` or `(ok none)`

---

#### `is-invoice-overdue`
Check if an invoice is past its due date.

**Parameters:**
- `invoice-id` (uint): Invoice identifier

**Returns:** `(ok true/false)` or error code

---

#### `get-total-amount-due`
Calculate total amount including late fees if applicable.

**Parameters:**
- `invoice-id` (uint): Invoice identifier

**Returns:** `(ok amount)` or error code

---

#### `get-remaining-balance`
Calculate remaining unpaid balance on invoice.

**Parameters:**
- `invoice-id` (uint): Invoice identifier

**Returns:** `(ok balance)` or error code

## Deployment Guide

### Local Development Deployment

1. Start the Clarinet console:
```bash
clarinet console
```

2. The contract is automatically loaded in the console. Initialize currencies:
```clarity
(contract-call? .StackInvoice initialize-currencies)
```

### Testnet Deployment

1. Configure your testnet account:
```bash
stx make_keychain -t > keychain.json
```

2. Get testnet STX from the faucet:
https://explorer.stacks.co/sandbox/faucet?chain=testnet

3. Deploy the contract:
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

4. Initialize the contract currencies:
```bash
stx call_contract_func <contract-address> StackInvoice initialize-currencies
```

### Mainnet Deployment

1. Ensure you have sufficient STX for deployment fees

2. Update deployment configuration:
```bash
clarinet deployments generate --mainnet
```

3. Review the deployment plan carefully

4. Deploy to mainnet:
```bash
clarinet deployments apply --mainnet
```

5. Initialize currencies and configure fees:
```bash
stx call_contract_func <contract-address> StackInvoice initialize-currencies
stx call_contract_func <contract-address> StackInvoice set-platform-fee <fee-amount>
stx call_contract_func <contract-address> StackInvoice set-late-fee <fee-amount>
```

## Security Considerations

### Access Control
- Contract owner has exclusive rights to administrative functions
- Invoice issuers can cancel only their own pending invoices
- Payment authorization is enforced through principal validation

### Financial Security
- Platform fees are capped at 10% maximum
- Late fees are capped at 20% maximum
- All transfers use native Clarity `stx-transfer?` function
- No re-entrancy vulnerabilities due to Clarity's design

### Input Validation
- All amounts must be positive values
- Due dates must be in the future
- Currency types must be enabled before use
- Payment amounts cannot exceed remaining balance

### Best Practices
1. **Initialize currencies immediately** after deployment
2. **Set appropriate fee percentages** before going live
3. **Monitor fee collector address** to ensure proper fund collection
4. **Test thoroughly on testnet** before mainnet deployment
5. **Validate invoice details** before making payments
6. **Check remaining balance** before attempting payments
7. **Monitor overdue invoices** and update status as needed

### Known Limitations
- Currently only STX payments are fully implemented
- Custom token support requires additional integration
- No invoice modification after creation (must cancel and recreate)
- No refund mechanism for overpayments
- Block height used for time tracking (not wall clock time)

### Recommendations
- Implement frontend validation to prevent invalid inputs
- Add monitoring for overdue invoices
- Consider implementing a refund mechanism in future versions
- Add multi-signature support for high-value invoices
- Implement dispute resolution mechanism for contested invoices

## Fee Calculation Examples

### Platform Fee
Default: 1% (100 basis points)

For a 1000 STX payment:
- Platform fee = (1000 * 100) / 10000 = 10 STX
- Issuer receives = 1000 - 10 = 990 STX

### Late Fee
Default: 5% (500 basis points)

For a 1000 STX invoice that is overdue:
- Late fee = (1000 * 500) / 10000 = 50 STX
- Total amount due = 1000 + 50 = 1050 STX

### Combined Example
For a 1000 STX overdue invoice:
- Original amount: 1000 STX
- Late fee (5%): 50 STX
- Total due: 1050 STX
- Platform fee on payment (1%): 10.5 STX
- Issuer receives: 1039.5 STX
- Platform receives: 10.5 STX

## Contributing

Contributions are welcome! Please ensure:
- All tests pass before submitting pull requests
- Code follows Clarity best practices
- Documentation is updated for new features
- Security implications are considered and documented

## License

This project is available for use under standard open-source licensing terms. Please review the LICENSE file for specific details.

## Support

For questions, issues, or feature requests, please open an issue in the repository.

## Version History

**v1.0.0** - Initial release
- Core invoicing functionality
- STX payment support
- Platform and late fee mechanisms
- Multi-currency framework
- Payment tracking and history
