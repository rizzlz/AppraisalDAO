# AppraisalDAO

On-chain property valuation arbitration with expert validators and evidence submission for taxation disputes.

AppraisalDAO allows property owners to file formal valuation disputes against government tax assessments on the Stacks blockchain. Registered expert validators independently review each dispute, submit appraised values backed by cryptographically linked evidence, and trigger automatic resolution once a quorum is reached. The final valuation is the arithmetic mean of all submitted appraisals, providing a transparent and tamper-proof record for tax dispute proceedings.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Project Structure](#project-structure)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Features

- **Permissioned Validator Registry** - The contract owner registers, deactivates, and reactivates expert validators. Only active, registered validators may participate in appraisals.
- **Structured Dispute Filing** - Property owners open disputes by supplying a parcel identifier, the tax authority's assessed value, their own estimated fair market value, and a URI pointing to supporting documentation.
- **Evidence-Linked Appraisals** - Each validator appraisal carries its own evidence URI, enabling a full audit trail of expert opinions stored off-chain (IPFS or HTTPS) while references remain permanently on-chain.
- **Automatic Quorum Resolution** - When the number of validator appraisals reaches the quorum threshold (default: 3), the contract immediately computes the arithmetic mean of all submitted values and marks the dispute as resolved. No additional transaction is required.
- **One Appraisal Per Validator Per Dispute** - The contract enforces that each validator may submit exactly one appraisal per dispute, preventing ballot stuffing.
- **Owner-Controlled Dispute Closure** - Property owners may withdraw their own open disputes at any time. The contract owner may administratively close disputes suspected of fraud or invalidity.
- **Immutable On-Chain Audit Trail** - All dispute states, appraisal values, evidence URIs, and block heights are stored in contract maps, providing a permanent, queryable record.
- **Read-Only Query Surface** - A comprehensive set of read-only functions allows off-chain clients and front-ends to query validators, disputes, appraisals, and protocol parameters without consuming gas.

---

## Technical Specifications

| Parameter | Value |
|---|---|
| Blockchain | Stacks |
| Smart Contract Language | Clarity 3 |
| Epoch | Latest (Stacks 2.5+) |
| Development Toolchain | Clarinet |
| Test Framework | Clarinet JS SDK (Vitest) |
| Quorum Threshold | 3 validator appraisals |
| Property ID Max Length | 64 ASCII characters |
| Evidence URI Max Length | 256 ASCII characters |
| Validator Name Max Length | 64 ASCII characters |
| Value Unit | Unsigned integer (micro-STX or agreed denomination) |
| Dispute States | OPEN (1), RESOLVED (2), CLOSED (3) |

### Error Codes

| Code | Constant | Meaning |
|---|---|---|
| u100 | ERR-NOT-OWNER | Caller is not the contract owner |
| u101 | ERR-ALREADY-VALIDATOR | Principal is already registered as a validator |
| u102 | ERR-NOT-VALIDATOR | Principal is not a registered validator |
| u103 | ERR-DISPUTE-NOT-FOUND | No dispute exists with the given ID |
| u104 | ERR-DISPUTE-CLOSED | Dispute is not in the OPEN state |
| u105 | ERR-ALREADY-APPRAISED | Validator has already submitted an appraisal for this dispute |
| u106 | ERR-INVALID-VALUE | A numeric value was zero when a positive value is required |
| u107 | ERR-NOT-DISPUTE-OWNER | Caller is not the owner of the dispute |
| u108 | ERR-QUORUM-NOT-MET | Quorum has not been reached |
| u109 | ERR-DISPUTE-ALREADY-OPEN | Reserved for duplicate-dispute guard logic |
| u110 | ERR-INVALID-STRING | A required string field was empty |
| u111 | ERR-VALIDATOR-INACTIVE | Validator exists but has been deactivated |
| u112 | ERR-DISPUTE-ALREADY-RESOLVED | Dispute has already been resolved |

---

## Project Structure

```
AppraisalDAO/
├── AppraisalDAO_contract/
│   ├── contracts/
│   │   └── AppraisalDAO.clar       # Main smart contract
│   ├── tests/
│   │   └── AppraisalDAO.test.ts    # Clarinet JS SDK test suite
│   ├── settings/
│   │   ├── Devnet.toml             # Local development network settings
│   │   ├── Testnet.toml            # Stacks Testnet settings
│   │   └── Mainnet.toml            # Stacks Mainnet settings
│   ├── Clarinet.toml               # Clarinet project configuration
│   ├── package.json                # Node.js dependencies for testing
│   ├── vitest.config.js            # Vitest test runner configuration
│   └── tsconfig.json               # TypeScript configuration
└── README.md
```

---

## Installation

### Prerequisites

- [Node.js](https://nodejs.org/) v18 or later
- [Clarinet](https://github.com/hirosystems/clarinet) v2.x or later

Install Clarinet via Homebrew (macOS/Linux):

```bash
brew install clarinet
```

Or download the latest binary from the [Clarinet releases page](https://github.com/hirosystems/clarinet/releases).

### Clone and Install

```bash
git clone <repository-url>
cd AppraisalDAO/AppraisalDAO_contract
npm install
```

### Verify the Contract

```bash
clarinet check
```

A successful check produces no errors and confirms the contract compiles under Clarity 3.

### Run Tests

```bash
npm test
```

Or run Clarinet's built-in test runner directly:

```bash
clarinet test
```

---

## Usage Examples

The examples below use Clarinet's REPL for interactive exploration. Start the console from the contract directory:

```bash
clarinet console
```

### Register a Validator (Admin Only)

```clarity
(contract-call? .AppraisalDAO register-validator
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
    "Alice Certified Appraiser")
```

Returns `(ok true)` on success.

### File a Valuation Dispute (Property Owner)

```clarity
(contract-call? .AppraisalDAO file-dispute
    "PARCEL-2024-00491-A"
    u850000000
    u620000000
    "ipfs://QmXyz...abc/dispute-documents.json")
```

- `"PARCEL-2024-00491-A"` is the property parcel number or local authority identifier.
- `u850000000` is the tax authority's assessed value (in agreed units, e.g. micro-STX).
- `u620000000` is the property owner's claimed fair market value.
- The evidence URI points to a document bundle on IPFS or HTTPS.

Returns `(ok dispute-id)` where `dispute-id` is the auto-assigned identifier for this dispute.

### Submit a Validator Appraisal

```clarity
(contract-call? .AppraisalDAO submit-appraisal
    u1
    u635000000
    "ipfs://QmAbc...def/validator-alice-appraisal.json")
```

- `u1` is the dispute ID.
- `u635000000` is the validator's independently determined property value.
- The evidence URI links to the validator's full appraisal report.

Returns `(ok u0)` while quorum has not been reached, or `(ok avg-value)` when the quorum threshold is met and the dispute is automatically resolved.

### Withdraw a Dispute (Dispute Owner)

```clarity
(contract-call? .AppraisalDAO withdraw-dispute u1)
```

Closes the dispute, setting its status to CLOSED. Only the address that filed the dispute may call this function.

### Query a Dispute

```clarity
(contract-call? .AppraisalDAO get-dispute u1)
```

Returns the full dispute record or `none` if the ID does not exist.

### Query a Specific Appraisal

```clarity
(contract-call? .AppraisalDAO get-appraisal
    u1
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

Returns the appraisal submitted by the specified validator for the specified dispute, or `none`.

### Check Protocol Parameters

```clarity
;; Current quorum threshold
(contract-call? .AppraisalDAO get-quorum)

;; Total number of active validators
(contract-call? .AppraisalDAO get-total-validators)

;; Next dispute ID (preview)
(contract-call? .AppraisalDAO get-next-dispute-id)
```

---

## Contract Functions

### Admin Functions

These functions may only be called by the deploying principal (`CONTRACT-OWNER`).

---

#### `register-validator`

```clarity
(define-public (register-validator (who principal) (name (string-ascii 64)))
```

Registers a new expert validator. The validator is immediately active and eligible to submit appraisals.

**Parameters**
- `who` - The Stacks principal address of the validator to register.
- `name` - A human-readable display name for the validator (1-64 ASCII characters).

**Returns** `(ok true)` or one of:
- `ERR-NOT-OWNER` (u100) - Caller is not the contract owner.
- `ERR-ALREADY-VALIDATOR` (u101) - The principal is already registered.
- `ERR-INVALID-STRING` (u110) - The name string was empty.

---

#### `deactivate-validator`

```clarity
(define-public (deactivate-validator (who principal))
```

Marks an existing validator as inactive. Inactive validators cannot submit new appraisals. Previously submitted appraisals are retained on-chain.

**Parameters**
- `who` - The Stacks principal of the validator to deactivate.

**Returns** `(ok true)` or one of:
- `ERR-NOT-OWNER` (u100)
- `ERR-NOT-VALIDATOR` (u102)

---

#### `reactivate-validator`

```clarity
(define-public (reactivate-validator (who principal))
```

Restores a previously deactivated validator to active status.

**Parameters**
- `who` - The Stacks principal of the validator to reactivate.

**Returns** `(ok true)` or one of:
- `ERR-NOT-OWNER` (u100)
- `ERR-NOT-VALIDATOR` (u102)

---

#### `admin-close-dispute`

```clarity
(define-public (admin-close-dispute (dispute-id uint))
```

Forcibly closes an open dispute. Intended for cases of fraud, duplicate submissions, or invalid property identifiers. The dispute is set to CLOSED and its resolution block height is recorded.

**Parameters**
- `dispute-id` - The ID of the dispute to close.

**Returns** `(ok true)` or one of:
- `ERR-NOT-OWNER` (u100)
- `ERR-DISPUTE-NOT-FOUND` (u103)
- `ERR-DISPUTE-CLOSED` (u104)

---

### Property Owner Functions

---

#### `file-dispute`

```clarity
(define-public (file-dispute
    (property-id    (string-ascii 64))
    (assessed-value uint)
    (owner-estimate uint)
    (evidence-uri   (string-ascii 256)))
```

Opens a new valuation dispute. Any principal may file a dispute. The dispute is recorded in the OPEN state and assigned an auto-incremented ID.

**Parameters**
- `property-id` - A unique identifier for the property, such as a parcel number or municipal record number (1-64 ASCII characters).
- `assessed-value` - The value assigned by the tax authority, expressed in the agreed unit (must be greater than zero).
- `owner-estimate` - The property owner's claimed fair market value (must be greater than zero).
- `evidence-uri` - A URI pointing to supporting documentation such as comparable sales records, prior appraisals, or photographs (0-256 ASCII characters). May be an empty string.

**Returns** `(ok dispute-id)` on success, or one of:
- `ERR-INVALID-STRING` (u110) - `property-id` was empty.
- `ERR-INVALID-VALUE` (u106) - `assessed-value` or `owner-estimate` was zero.

---

#### `withdraw-dispute`

```clarity
(define-public (withdraw-dispute (dispute-id uint))
```

Allows the original filer to voluntarily close their open dispute before it is resolved. The dispute is set to CLOSED and the current block height is recorded.

**Parameters**
- `dispute-id` - The ID of the dispute to withdraw.

**Returns** `(ok true)` or one of:
- `ERR-DISPUTE-NOT-FOUND` (u103)
- `ERR-NOT-DISPUTE-OWNER` (u107) - Caller did not file this dispute.
- `ERR-DISPUTE-CLOSED` (u104) - Dispute is not in the OPEN state.

---

### Validator Functions

---

#### `submit-appraisal`

```clarity
(define-public (submit-appraisal
    (dispute-id      uint)
    (appraised-value uint)
    (evidence-uri    (string-ascii 256)))
```

Submits an independent appraisal for an open dispute. Each validator may submit at most one appraisal per dispute. If this appraisal brings the total count to the quorum threshold, the dispute is automatically resolved with the mean of all submitted values.

**Parameters**
- `dispute-id` - The ID of the dispute being appraised.
- `appraised-value` - The validator's independently determined property value (must be greater than zero).
- `evidence-uri` - A URI pointing to the validator's full appraisal report (0-256 ASCII characters).

**Returns**
- `(ok u0)` - Appraisal accepted; quorum not yet reached.
- `(ok avg-value)` - Appraisal accepted and quorum reached; the dispute has been resolved with `avg-value` as the final valuation.

**Errors**
- `ERR-NOT-VALIDATOR` (u102) - Caller is not a registered validator.
- `ERR-VALIDATOR-INACTIVE` (u111) - Caller's validator record is inactive.
- `ERR-DISPUTE-NOT-FOUND` (u103)
- `ERR-DISPUTE-CLOSED` (u104)
- `ERR-ALREADY-APPRAISED` (u105) - This validator already submitted for this dispute.
- `ERR-INVALID-VALUE` (u106) - `appraised-value` was zero.

---

### Read-Only Functions

| Function | Parameters | Returns |
|---|---|---|
| `get-validator` | `who: principal` | `(optional validator-record)` |
| `get-dispute` | `dispute-id: uint` | `(optional dispute-record)` |
| `get-appraisal` | `dispute-id: uint, validator: principal` | `(optional appraisal-record)` |
| `get-dispute-value-sum` | `dispute-id: uint` | `{ total: uint }` |
| `get-total-validators` | none | `uint` |
| `get-quorum` | none | `uint` (currently `u3`) |
| `get-next-dispute-id` | none | `uint` |
| `is-dispute-open` | `dispute-id: uint` | `bool` |
| `is-dispute-resolved` | `dispute-id: uint` | `bool` |
| `is-active-validator` | `who: principal` | `bool` |

#### Validator Record Structure

```clarity
{
  id:              uint,
  name:            (string-ascii 64),
  active:          bool,
  appraisal-count: uint,
  registered-at:   uint   ;; Stacks block height at registration
}
```

#### Dispute Record Structure

```clarity
{
  owner:            principal,
  property-id:      (string-ascii 64),
  assessed-value:   uint,
  owner-estimate:   uint,
  evidence-uri:     (string-ascii 256),
  status:           uint,   ;; 1=OPEN, 2=RESOLVED, 3=CLOSED
  appraisal-count:  uint,
  final-value:      uint,   ;; 0 until resolved
  created-at:       uint,   ;; Stacks block height at filing
  resolved-at:      uint    ;; 0 until resolved or closed
}
```

#### Appraisal Record Structure

```clarity
{
  appraised-value: uint,
  evidence-uri:    (string-ascii 256),
  submitted-at:    uint   ;; Stacks block height at submission
}
```

---

## Deployment Guide

### Deploy to Devnet (Local)

Start a local Stacks devnet from the contract directory:

```bash
clarinet devnet start
```

The contract is automatically deployed to the local devnet according to `Clarinet.toml`. The deploying account becomes `CONTRACT-OWNER`.

### Deploy to Testnet

1. Fund your deploying wallet with testnet STX from the [Stacks Testnet Faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

2. Deploy using the Clarinet CLI:

```bash
clarinet deployments apply --testnet
```

3. Verify deployment on the [Stacks Testnet Explorer](https://explorer.hiro.so/?chain=testnet).

### Deploy to Mainnet

1. Ensure your deploying wallet holds sufficient STX to cover the deployment fee.

2. Review and finalise the contract. The `CONTRACT-OWNER` is permanently set to the deploying `tx-sender` at deploy time and cannot be changed after deployment.

3. Deploy:

```bash
clarinet deployments apply --mainnet
```

4. Verify deployment on the [Stacks Mainnet Explorer](https://explorer.hiro.so/).

### Post-Deployment Checklist

- Confirm the contract is deployed and indexed by querying `get-quorum` via the Stacks API or Explorer sandbox.
- Register at least three expert validators using `register-validator` from the deploying address before disputes can reach quorum and be resolved.
- Communicate the contract address and dispute filing procedure to property owners and the relevant authorities.
- Establish off-chain processes for validators to store evidence documents at publicly accessible, persistent URIs. IPFS is recommended for censorship resistance and content integrity.

---

## Security Notes

### Access Control

The `CONTRACT-OWNER` constant is assigned at deploy time as the `tx-sender` of the deployment transaction. This value is a compile-time constant and is immutable after deployment. There is no ownership transfer mechanism; the deploying address retains permanent administrative control over validator registration and dispute closure. All admin functions are guarded by an ownership check and will revert with `ERR-NOT-OWNER` if called by any other address.

### Quorum and Averaging

The quorum threshold is a compile-time constant (`QUORUM u3`). Changing the required number of validator appraisals requires redeployment of a new contract instance.

Final valuations are computed as the integer arithmetic mean using Clarity's native integer division (`/`). Fractional remainders are truncated toward zero. This is intentional behaviour consistent with Clarity's unsigned integer arithmetic. Parties relying on the final value should be aware that rounding may reduce the result by at most one unit relative to an exact mean.

The value sum accumulator (`dispute-value-sum`) is updated atomically within the same `submit-appraisal` transaction that stores the appraisal record. There is no state inconsistency window between the sum and the appraisal count.

### Evidence URIs

Evidence URIs are stored as ASCII strings on-chain. The contract does not verify that a URI resolves to a valid document, nor does it verify any content hash. Parties relying on evidence should verify URI availability and content integrity as part of off-chain dispute review processes. URIs pointing to mutable HTTP endpoints provide weaker guarantees than content-addressed IPFS CIDs. Validators and property owners should prefer IPFS links wherever possible.

### Immutability and Finality

Once a dispute reaches RESOLVED status, its `final-value`, `resolved-at`, and `status` fields are permanently written to the chain. There is no mechanism to reopen or re-score a resolved dispute. Closed disputes (status CLOSED) are likewise final. Withdrawal and administrative closure are irreversible.

### Validator State

Deactivating a validator does not remove their historical appraisals from storage. Previously submitted appraisals remain part of the on-chain record. If deactivation occurs after an appraisal has already been submitted and counted toward quorum, that appraisal cannot be retroactively excluded.

The `total-validators` counter decrements on deactivation and increments on reactivation. This counter reflects the current number of active validators and is informational; it is not used in the quorum resolution logic. Quorum is enforced by counting appraisals per individual dispute.

### Numeric Safety

All value fields use Clarity's native `uint` type, which represents 128-bit unsigned integers. Clarity 3 enforces strict arithmetic checks; addition that would exceed the maximum value of `u340282366920938463463374607431768211455` causes a runtime abort. For typical property valuations, even when expressed in micro-STX precision, this ceiling is not reachable in practice.

### Audit Recommendations

Before mainnet deployment, conduct a formal security audit of the contract with particular attention to:

- The quorum resolution logic and value averaging within `submit-appraisal`.
- The access control checks on all admin functions.
- Boundary conditions for string and value inputs in `file-dispute` and `submit-appraisal`.
- Full lifecycle testing covering: dispute filing, multiple validator appraisals, quorum trigger, resolution, and subsequent read-only verification of the final state.
