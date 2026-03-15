# Consumer Operation Rules

This document defines how `consumer-banking` applies payment operations.

## Idempotency

- Before processing, the consumer checks `idempotency_keys.idempotency_key`.
- If the key exists, the event is skipped and Kafka offset is acknowledged.
- On successful processing, the key is stored.

## Account policy by account type

- `STANDARD`: no negative balance allowed.
- `PREMIUM`: negative balance is allowed down to `-overdraft_limit`.
- Premium account detection for PoC: account numbers starting with `PREM-`.

## Account resolution

- ISO20022 source account: `debtorAccount`
- ISO20022 destination account: `creditorAccount`
- ISO8583 source account: `CARD-<panToken>`
- ISO8583 destination account fallback: `MRC-<merchantId>`

## Operation behavior

- `AUTHORIZATION`, `HOLD`, `CAPTURE`, `DEBIT`: debit source account.
- `CREDIT`, `REFUND`: credit destination account.
- `REVERSAL`: credit source account.
- `CREDIT_TRANSFER`: debit source and credit destination in one transaction.

## Failure and DLQ

- Any processing exception creates a `FAILED` transaction record.
- The original event is published to `payments.dlq`.
- Offset is acknowledged after DLQ publication path to prevent poison-loop retries in MVP.
