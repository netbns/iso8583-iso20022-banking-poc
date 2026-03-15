# Producer Services

This document describes the two producer services implemented in this PoC.

## Service 1: ISO 8583 Producer

Component: `services/producer-iso8583`

API endpoint:

```http
POST /api/v1/iso8583/produce?operationType=AUTHORIZATION
```

Supported operation types:

- `AUTHORIZATION`
- `HOLD`
- `CAPTURE`
- `DEBIT`
- `CREDIT`
- `REVERSAL`
- `REFUND`

### What ISO 8583 means in this project

ISO 8583 is the traditional card transaction messaging standard used by POS terminals, acquirers, card networks, and issuers.

Message structure concepts:

- MTI (Message Type Indicator): identifies request/response type, for example `0200` request and `0210` response.
- Bitmap: indicates which data elements are present.
- Data elements: fields such as amount, terminal data, merchant data, and response codes.

In this PoC, the producer creates a canonical `PaymentEvent` and embeds an `Iso8583Payload` containing:

- `mti`
- `processingCode`
- `stan`
- `rrn`
- `amount`
- `merchantCategoryCode`
- `posEntryMode`
- `tvr`
- `cid`
- `iad`

Card-security simulation:

- Uses tokenized PAN in `securityContext.panToken`.
- Never stores raw PAN in persisted transaction records.

Typical real-world card flow represented by this producer:

Card -> POS Terminal -> Acquirer -> Card Network -> Issuer -> Approval/Decline -> Terminal

The PoC focuses on message generation and downstream processing via Kafka.

## Service 2: ISO 20022 Producer

Component: `services/producer-iso20022`

API endpoint:

```http
POST /api/v1/iso20022/produce?operationType=CREDIT_TRANSFER
```

Supported operation type (default):

- `CREDIT_TRANSFER`

### What ISO 20022 means in this project

ISO 20022 is the modern financial messaging standard with richer, structured data. It is widely used for interbank transfers and is progressively replacing legacy standards in many payment rails.

In this PoC, the producer creates a canonical `PaymentEvent` and embeds an `Iso20022Payload` containing:

- `messageType` (for example `pacs.008`)
- `instructionId`
- `endToEndId`
- `debtorAccount`
- `creditorAccount`
- `interbankSettlementAmount`
- `chargeBearer`
- `remittanceInformation`
- `purposeCode`

## ISO 8583 vs ISO 20022 in this PoC

| Dimension | ISO 8583 | ISO 20022 |
|---|---|---|
| Primary use | Card/POS style transactions | Interbank transfer style transactions |
| Payload style | Compact card field model | Rich structured transfer model |
| Typical operations in PoC | Authorization lifecycle and card movements | Credit transfer |
| Account source in consumer | Derived from card token | Explicit debtor account |
| Account destination in consumer | Merchant-derived fallback | Explicit creditor account |

## Shared producer behavior

Both producers:

- Build a canonical `PaymentEvent` envelope.
- Set channel-specific payload (`iso8583Payload` or `iso20022Payload`).
- Set trace and correlation context for observability.
- Generate deterministic idempotency key format: `CHANNEL|transactionId|operationType`.
- Publish to channel-specific Kafka input topics consumed by `consumer-banking`.