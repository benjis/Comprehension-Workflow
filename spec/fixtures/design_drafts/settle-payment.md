# Settle a pending payment

- Slice ID `settle-payment`
- Design Version `v1.0`

## Purpose

Settle a pending payment when its account can cover the payment amount and fee. The worker uses the settlement outcome to decide whether to report success or leave the payment pending.

The developer's approved sketch for this example assigns coordination to `PaymentSettlement` and gives the existing `SettlementLedger` ownership of balances and payment status. The sketch specifies integer cents. It also says the existing `PaymentWorker` supplies a known pending payment ID and holds its per-payment lock for the call.

**Proposed for review**. The worker supplies the final `fee_cents` as an input. A zero fee is a valid input.

## New Concepts & Responsibilities

**Design Skeleton**

### RESPONSIBILITY-001 · PaymentWorker

`process_pending_payment(payment_id: PaymentId, fee_cents: nonnegative integer) -> SettlementOutcome` calls `PaymentSettlement.settle` for the pending payment selected under the worker's lock. It holds the lock until settlement returns and reports the outcome to the caller. See `BLOCK-001`.

### RESPONSIBILITY-002 · PaymentSettlement

`settle(payment_id: PaymentId, fee_cents: nonnegative integer) -> SettlementOutcome` coordinates settlement for the worker. It calls `SettlementLedger.try_settle` and passes its outcome back to the worker. All writes happen through the ledger. See `BLOCK-002`.

### RESPONSIBILITY-003 · SettlementLedger

`try_settle(payment_id: PaymentId, fee_cents: nonnegative integer) -> SettlementOutcome` reads the payment amount and current available balance. It owns the balance check, debit, and payment status update. See `BLOCK-003`.

## Data Structures

### DATA-STRUCTURE-001 · SettlementOutcome

An immutable result record. The worker reads `status` to decide what to report and reads `collected_fee_cents` on success.

| Field | Type | Meaning |
| --- | --- | --- |
| `status` | One of `settled`, `insufficient_funds`, `write_failed` | Whether settlement committed, lacked funds, or could not be saved. |
| `collected_fee_cents` | Nonnegative integer or null | Fee actually collected, including zero. Null means no settlement committed. |

A successful fee-free payment returns `settled` and `0`. A payment with insufficient funds returns `insufficient_funds` and null.

## Design Rationale <!-- cw:design-rationale -->

### RATIONALE-001 · Give the worker an explicit settlement status

A fee alone can distinguish zero from absence, but absence would combine insufficient funds with a failed write. A result record adds one field and lets the worker handle each outcome directly. The fee remains available to the worker on success.

### RATIONALE-002 · Commit balance and status together

Separate writes could leave a payment pending after the balance was debited. The ledger checks the current balance and commits both changes as one operation. Keeping that boundary in the ledger gives all callers the same guarantee and requires one transaction across the two changes.

## Structured Behavioral Pseudocode <!-- cw:structured-pseudocode -->

```text
PaymentWorker
  process_pending_payment(payment_id: PaymentId, fee_cents: nonnegative integer) -> SettlementOutcome
    BLOCK-001 | Run settlement under the worker's payment lock | Rationale —
    For the pending payment already selected under the worker's lock, call PaymentSettlement.settle.
    Hold the lock until that call returns.
    RETURN its SettlementOutcome to the caller.
```

```text
PaymentSettlement
  settle(payment_id: PaymentId, fee_cents: nonnegative integer) -> SettlementOutcome
    BLOCK-002 | Coordinate settlement | Rationale RATIONALE-001
    Ask SettlementLedger.try_settle to settle the payment with fee_cents.
    RETURN the ledger's SettlementOutcome.
```

```text
SettlementLedger
  try_settle(payment_id: PaymentId, fee_cents: nonnegative integer) -> SettlementOutcome
    BLOCK-003 | Check funds and commit settlement | Rationale RATIONALE-001, RATIONALE-002
    Check available funds and apply any changes as one ledger operation.
    IF the balance is lower than the payment amount plus fee_cents
      Leave the balance intact and the payment pending.
      RETURN insufficient_funds with collected_fee_cents null.
    Debit the payment amount plus fee_cents and move the payment from pending to settled.
    IF the changes cannot be committed
      Leave the balance intact and the payment pending.
      RETURN write_failed with collected_fee_cents null.
    RETURN settled with collected_fee_cents equal to fee_cents, including zero.
```

## Critical Invariants

- A payment reaches `settled` in the same commit as its debit.
- The debit uses the available balance checked within that operation.
