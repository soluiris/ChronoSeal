# ChronoSeal

A document timestamping service deployed on Stacks. ChronoSeal provides cryptographic proof that a file existed at a specific moment by anchoring a SHA-256 hash to both the Stacks block height and the Bitcoin block height at the time of submission. Because the record is immutable on-chain, any third party can independently verify when a document was first seen — without ever reading the document itself.

---

## Features

- Permanent, tamper-proof timestamps anchored to Bitcoin block height
- SHA-256 hash submission — the document itself never leaves your machine
- Optional human-readable label attached to each seal
- Revocation flag so submitters can disassociate from erroneous submissions while preserving the original timestamp proof
- Sequential seal index enabling enumeration of all records
- Per-user seal count tracking
- Emergency pause mechanism restricted to the contract owner
- Fully public read-only verification — no wallet required to query

---

## Contract Overview

**Language:** Clarity  
**Chain:** Stacks (Bitcoin L2)  
**Hash input:** `buff 32` (SHA-256 digest of the document)

---

## Contract Functions

### Public Functions

#### `stamp`

```
(stamp (doc-hash (buff 32)) (label (string-ascii 128)))
```

Submits a document hash to be permanently timestamped on-chain.

| Parameter | Type | Description |
|-----------|------|-------------|
| `doc-hash` | `(buff 32)` | 32-byte SHA-256 digest of the document |
| `label` | `(string-ascii 128)` | Optional human-readable note, up to 128 ASCII characters |

Returns `(ok uint)` — the sequential seal index assigned to this record.

Fails with:
- `ERR-CONTRACT-PAUSED (u105)` — contract is paused
- `ERR-INVALID-HASH (u102)` — the zero hash was submitted
- `ERR-ALREADY-STAMPED (u100)` — this hash was previously stamped

---

#### `revoke`

```
(revoke (doc-hash (buff 32)))
```

Marks a seal as revoked. Only the original submitter may call this function. Revocation does not delete the record; the timestamp proof is preserved permanently. Revocation signals that the submitter wishes to disassociate from the document, for example after an erroneous submission.

| Parameter | Type | Description |
|-----------|------|-------------|
| `doc-hash` | `(buff 32)` | Hash of the seal to revoke |

Returns `(ok true)`.

Fails with:
- `ERR-CONTRACT-PAUSED (u105)` — contract is paused
- `ERR-NOT-FOUND (u101)` — no seal exists for this hash
- `ERR-NOT-OWNER (u104)` — caller is not the original submitter

---

#### `set-paused`

```
(set-paused (new-state bool))
```

Emergency circuit-breaker. Pauses or unpauses the contract. Only callable by the contract owner (the deploying principal).

| Parameter | Type | Description |
|-----------|------|-------------|
| `new-state` | `bool` | `true` to pause, `false` to unpause |

Returns `(ok bool)`.

Fails with:
- `ERR-NOT-OWNER (u104)` — caller is not the contract owner

---

### Read-Only Functions

#### `get-seal`

```
(get-seal (doc-hash (buff 32)))
```

Retrieves the full timestamp record for a given document hash.

Returns the optional seal tuple, or `none` if the hash has not been stamped.

Seal tuple fields:

| Field | Type | Description |
|-------|------|-------------|
| `submitter` | `principal` | Address that submitted the seal |
| `stacks-height` | `uint` | Stacks block height at submission time |
| `bitcoin-height` | `uint` | Bitcoin block height at submission time |
| `seal-index` | `uint` | Sequential index of this seal |
| `label` | `(string-ascii 128)` | Human-readable label provided at submission |
| `revoked` | `bool` | Whether the submitter has revoked this seal |

---

#### `verify`

```
(verify (doc-hash (buff 32)))
```

Convenience wrapper that returns `(ok <record>)` when the hash exists and has not been revoked. Use this function when you want a single call that confirms both existence and active status.

Returns:
- `(ok <record>)` — hash is stamped and not revoked
- `ERR-NOT-FOUND (u101)` — hash has never been stamped
- `ERR-REVOKED (u106)` — hash is stamped but was revoked by the submitter

---

#### `get-seal-by-index`

```
(get-seal-by-index (index uint))
```

Looks up a seal record by its sequential index. Useful for enumerating all seals from `u1` through `get-total-seals`.

Returns the optional seal tuple, or `none` if the index does not exist.

---

#### `get-total-seals`

```
(get-total-seals)
```

Returns `uint` — the total number of seals ever created.

---

#### `get-user-seal-count`

```
(get-user-seal-count (user principal))
```

Returns `uint` — how many seals a given principal has submitted.

---

#### `is-stamped`

```
(is-stamped (doc-hash (buff 32)))
```

Returns `bool` — `true` if this hash has been stamped, `false` otherwise. A quick existence check that does not indicate revocation status.

---

#### `is-paused`

```
(is-paused)
```

Returns `bool` — `true` if the contract is currently paused.

---

#### `get-contract-owner`

```
(get-contract-owner)
```

Returns `principal` — the deployer / owner of the contract.

---

## Error Reference

| Constant | Code | Meaning |
|----------|------|---------|
| `ERR-ALREADY-STAMPED` | `u100` | Hash has already been recorded |
| `ERR-NOT-FOUND` | `u101` | No seal exists for the given hash |
| `ERR-INVALID-HASH` | `u102` | Submitted hash is the zero hash |
| `ERR-LABEL-TOO-LONG` | `u103` | Label exceeds 128 characters (enforced by type) |
| `ERR-NOT-OWNER` | `u104` | Caller is not authorized for this action |
| `ERR-CONTRACT-PAUSED` | `u105` | Contract is currently paused |
| `ERR-REVOKED` | `u106` | Seal exists but has been revoked |

---

## Installation

### Prerequisites

- [Node.js](https://nodejs.org/) v18 or later
- [Clarinet](https://github.com/hirosystems/clarinet) v2 or later

Install Clarinet via Homebrew:

```bash
brew install clarinet
```

Or via the installer script:

```bash
curl -L https://github.com/hirosystems/clarinet/releases/latest/download/clarinet-linux-x64.tar.gz | tar xz
sudo mv clarinet /usr/local/bin
```

Verify installation:

```bash
clarinet --version
```

---

### Project Setup

Clone the repository and navigate to the project directory:

```bash
git clone https://github.com/your-org/chronoseal.git
cd chronoseal
```

If starting from scratch, initialise a new Clarinet project and add the contract:

```bash
clarinet new chronoseal
cd chronoseal
clarinet contract new chronoseal
```

Copy `chronoseal.clar` into `contracts/chronoseal.clar`.

---

### Running Tests

```bash
clarinet test
```

To run the console for manual interaction:

```bash
clarinet console
```

Example console session:

```
>> (contract-call? .chronoseal stamp 0x9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08 "my-first-doc")
(ok u1)

>> (contract-call? .chronoseal verify 0x9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08)
(ok { submitter: ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM, stacks-height: u1, bitcoin-height: u0, seal-index: u1, label: "my-first-doc", revoked: false })

>> (contract-call? .chronoseal get-total-seals)
u1
```

---

## Deployment

### Testnet

Configure your deployer account in `settings/Testnet.toml`. Fund the address with testnet STX from the [Stacks faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

Deploy using Clarinet:

```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

Or deploy directly with the Stacks CLI:

```bash
stx deploy_contract contracts/chronoseal.clar chronoseal 2000 0 <private-key> -t
```

### Mainnet

Ensure your deployer wallet holds sufficient STX to cover the transaction fee and contract deployment cost.

```bash
clarinet deployments generate --mainnet
clarinet deployments apply --mainnet
```

After deployment, note the contract identifier in the form:

```
<deployer-address>.chronoseal
```

This identifier is required for all subsequent contract calls.

---

## Usage Guide

### Stamping a Document

1. Compute the SHA-256 hash of your document locally. Never upload the file.

```bash
shasum -a 256 my-document.pdf
```

2. Convert the hex digest to a Clarity `buff 32` literal by prefixing with `0x`.

3. Call `stamp` with the hash and an optional label:

```clarity
(contract-call? 'SP....chronoseal stamp 0x<sha256-hex> "contract-v1.0")
```

4. Save the returned seal index and the transaction ID as your proof of timestamp.

### Verifying a Document

Call `verify` with the document hash. A successful response confirms the document existed no later than the recorded Bitcoin block height.

```clarity
(contract-call? 'SP....chronoseal verify 0x<sha256-hex>)
```

### Revoking a Seal

If you submitted a hash in error, call `revoke`. The timestamp record is never deleted; revocation only sets the `revoked` flag to `true`.

```clarity
(contract-call? 'SP....chronoseal revoke 0x<sha256-hex>)
```

---

## Security Considerations

- The contract records only the hash of a document, never its contents. Confidentiality of the source file is the responsibility of the submitter.
- A SHA-256 hash collision would be required to forge a timestamp — this is computationally infeasible with current technology.
- The zero hash (`0x0000...0000`) is explicitly rejected to prevent accidental or malicious use of the all-zero sentinel value.
- The `revoke` function is restricted to the original submitter. It cannot be used to erase a timestamp, only to flag it.
- The `set-paused` function is restricted to the contract owner principal captured at deployment time. Ownership cannot be transferred.

---

## License

MIT