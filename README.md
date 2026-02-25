# KarmaChain - Decentralized Reputation Scoring & Accountability Ledger

## Overview

KarmaChain is a Clarity smart contract for the Stacks blockchain that implements a transparent, decentralized reputation scoring system. Subjects build verifiable reputation profiles, witnesses submit weighted testimonies, and a tribunal governs dispute resolution parameters. Every interaction is permanently recorded on-chain, creating an immutable accountability ledger.

In many decentralized ecosystems, reputation is either non-existent or easily manipulated. KarmaChain solves this by anchoring reputation to **weighted, verifiable testimony** from identified witnesses. The result is a reputation system where credibility is earned through community validation rather than self-proclamation.

## Architecture

### Design Rationale

KarmaChain is built around three fundamental insights about reputation systems:

1. **Reputation must be contextual**: A subject's reputation should be tied to specific contexts (e.g., "reliable DAO contributor" or "fair marketplace seller"), not a single global score. The `context-hash` field enables this by linking each reputation record to a specific domain of activity.

2. **Testimony must be competitive**: To prevent reputation inflation, witnesses must stake progressively higher testimony weights. This ensures that only the most confident and informed witnesses can influence the final score, naturally filtering out low-effort endorsements.

3. **Accountability requires transparency**: Every testimony is recorded with the witness's identity and block timestamp. This creates a public audit trail where anyone can verify who endorsed whom, when, and with what weight.

### System Participants

- **Subjects**: Individuals or entities building reputation profiles. Subjects initiate reputation records by providing a handle (display name), context hash (linking to the reputation domain), and evidence reference (supporting documentation). They set a baseline score that witnesses must meet or exceed.
- **Witnesses**: Community members who evaluate subjects and submit testimony. Witnesses stake their assessment as a weighted score. The first testimony must meet the baseline; each subsequent testimony must exceed the previous apex. This competitive mechanism ensures quality.
- **Tribunal Chair**: The protocol governance authority responsible for managing the processing levy. The tribunal chair role is assigned at contract deployment and controls the economic parameters of the reputation system.

### Reputation Record Lifecycle

1. **Opening**: A subject calls `open-reputation-record` providing their handle, context hash, evidence reference, testimony period (in blocks), and baseline score. The record opens for testimony immediately.
2. **Testimony Collection**: During the testimony window, witnesses call `submit-testimony` with their weighted assessment. The system tracks the apex testimony and primary witness (the witness with the highest weight).
3. **Conclusion**: The subject may call `conclude-deliberation` at any point to close testimony collection early. This freezes the record at its current state.
4. **Withdrawal**: If no testimony has been received, the subject may call `withdraw-record` to remove the record from active consideration. The record persists in the ledger for transparency.
5. **Natural Expiry**: When the testimony deadline is reached, the record automatically transitions to a concluded state with whatever apex testimony was achieved.

### Tribunal Levy

The tribunal levy is a configurable fee in basis points (100 bps = 1%) that integrating contracts can apply when reputation scores influence economic transactions. For example, a marketplace might charge a lower fee to sellers with higher reputation scores, using the levy to offset dispute resolution costs. The levy is capped at 10% (1000 bps).

## Contract Interface

### Read-Only Functions

| Function | Parameters | Returns | Description |
|----------|-----------|---------|-------------|
| `get-reputation-record` | `record-number: uint` | `optional {...}` | Returns the complete reputation record including subject, handle, context, evidence, and testimony state |
| `get-witness-testimony` | `record-number: uint, witness: principal` | `optional {...}` | Returns a specific witness's testimony weight and block |
| `record-filed` | `record-number: uint` | `bool` | Checks whether a reputation record exists |
| `is-accepting-testimony` | `record-number: uint` | `bool` | Returns true if the record is open for testimony and within the window |
| `is-deliberation-concluded` | `record-number: uint` | `bool` | Returns true if the block height has passed the testimony deadline |
| `get-next-record-number` | none | `uint` | Returns the next available record number |
| `get-tribunal-levy-bps` | none | `uint` | Returns the current tribunal levy rate in basis points |
| `compute-tribunal-levy` | `amount: uint` | `uint` | Calculates the levy amount for a given value |

### Public Functions

| Function | Parameters | Description |
|----------|-----------|-------------|
| `open-reputation-record` | `subject-handle, context-hash, evidence-ref, testimony-period, baseline-score` | Opens a new reputation record for testimony |
| `submit-testimony` | `record-number, testimony-weight` | Submits a weighted testimony on an open record |
| `conclude-deliberation` | `record-number` | Closes testimony early (subject only) |
| `withdraw-record` | `record-number` | Withdraws an untestified record (subject only) |
| `set-tribunal-levy` | `updated-levy-bps` | Updates the tribunal levy rate (tribunal chair only) |

## Error Reference

| Code | Constant | Description |
|------|----------|-------------|
| u1400 | `err-standing-insufficient` | Caller's standing is insufficient for the operation |
| u1401 | `err-record-already-filed` | Record with this identifier already exists |
| u1402 | `err-record-not-found` | Referenced record does not exist in the ledger |
| u1403 | `err-deliberation-concluded` | Deliberation has already concluded for this record |
| u1405 | `err-testimony-weight-low` | Testimony weight does not meet the requirement |
| u1407 | `err-not-subject` | Caller is not the subject of the referenced record |
| u1409 | `err-testimony-window-lapsed` | Testimony period must be greater than zero |
| u1411 | `err-tribunal-exclusive` | Operation restricted to the tribunal chair |
| u1412 | `err-testimony-suspended` | Testimony collection has been suspended for this record |
| u1413-u1415 | `err-blank-*` | Required string fields cannot be empty |

## Deployment

```bash
clarinet contract-deploy contracts/karma-chain.clar
```

## Use Case Examples

### Marketplace Seller Reputation
A decentralized marketplace can use KarmaChain to build seller reputation profiles. After each completed transaction, the buyer submits testimony with a weight proportional to the transaction value. Sellers with higher apex testimony scores receive preferential marketplace placement.

### DAO Contributor Credibility
DAOs can open reputation records for contributors, where other members submit testimony based on the quality and impact of contributions. The competitive testimony mechanism ensures that only genuinely impactful contributions receive high scores.

## Testing

```bash
clarinet test
```
