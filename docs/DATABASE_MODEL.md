# Database Model and Relationships

This document describes the PostgreSQL entities used by `consumer-banking` and how they relate logically.

## Overview

The service persists three core entities:

- `accounts`
- `transactions`
- `idempotency_keys`

The model is intentionally simple for PoC speed and observability.

## Entity: accounts

Purpose:

- Stores account balances and overdraft policy context used by operation processing.

Columns:

- `id` (PK)
- `account_number` (unique)
- `account_type` (`STANDARD` or `PREMIUM`)
- `balance`
- `overdraft_limit`

Rules:

- `STANDARD`: minimum allowed balance is `0`.
- `PREMIUM`: minimum allowed balance is `-overdraft_limit`.

## Entity: transactions

Purpose:

- Stores processing result for each consumed payment event.

Columns:

- `id` (PK)
- `idempotency_key` (unique)
- `transaction_id`
- `channel` (`ISO8583` or `ISO20022`)
- `operation_type`
- `amount`
- `source_account` (resolved account identifier)
- `destination_account` (resolved account identifier)
- `status` (`PROCESSED` or `FAILED`)
- `failure_reason` (nullable)
- `processed_at`

Notes:

- `source_account` and `destination_account` are denormalized account references represented as text.
- There is no physical foreign key to `accounts`; relationships are logical through account numbers.

## Entity: idempotency_keys

Purpose:

- Prevents duplicate processing for the same event.

Columns:

- `id` (PK)
- `idempotency_key` (unique)
- `created_at`

Behavior:

- The consumer checks `idempotency_keys` before processing.
- If key exists, event is skipped and acknowledged.
- On successful processing, key is inserted.

## Logical relationships

- A payment event creates at most one `transactions` row for a given `idempotency_key`.
- A successful event also creates one `idempotency_keys` row with the same key.
- A `transactions.source_account` and `transactions.destination_account` value may map to zero or one `accounts.account_number` at write time.
- Accounts are created lazily on first use by operation processing.

## ER Diagram (Logical)

```mermaid
erDiagram
    ACCOUNTS {
        bigint id PK
        varchar account_number UK
        varchar account_type
        numeric balance
        numeric overdraft_limit
    }

    TRANSACTIONS {
        bigint id PK
        varchar idempotency_key UK
        varchar transaction_id
        varchar channel
        varchar operation_type
        numeric amount
        varchar source_account
        varchar destination_account
        varchar status
        varchar failure_reason
        timestamptz processed_at
    }

    IDEMPOTENCY_KEYS {
        bigint id PK
        varchar idempotency_key UK
        timestamptz created_at
    }

    IDEMPOTENCY_KEYS ||--|| TRANSACTIONS : "same idempotency_key (logical 1:1 on success)"
    ACCOUNTS o|--o{ TRANSACTIONS : "source_account = account_number (logical)"
    ACCOUNTS o|--o{ TRANSACTIONS : "destination_account = account_number (logical)"
```

## Processing lifecycle and persistence

1. Consumer receives `PaymentEvent`.
2. Idempotency key is checked.
3. Operation engine resolves source/destination and applies balance changes.
4. `transactions` row is inserted as `PROCESSED` or `FAILED`.
5. On success, `idempotency_keys` row is inserted.
6. On failure, reason is stored and event is sent to DLQ.