# Message Contracts

All messages are in English and use a canonical envelope with channel-specific payload sections.

## Common rules

- `channel`: `ISO8583` or `ISO20022`
- `operationType`: one of `AUTHORIZATION`, `HOLD`, `CAPTURE`, `DEBIT`, `CREDIT`, `REVERSAL`, `REFUND`, `CREDIT_TRANSFER`
- `idempotencyKey`: `CHANNEL|transactionId|operationType`
- `securityContext.panToken`: required for card-like ISO8583 flows
- `traceContext`: used for observability correlation

## ISO8583 simulated payload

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

## ISO20022 simulated payload

- `messageType` (pacs.008 style)
- `instructionId`
- `endToEndId`
- `debtorAccount`
- `creditorAccount`
- `interbankSettlementAmount`
- `chargeBearer`
- `remittanceInformation`
- `purposeCode`
