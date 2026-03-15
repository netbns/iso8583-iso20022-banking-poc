# Architecture and Sequence Diagrams

This document provides the main system diagrams for the Credit Card PoC.

## System Context Diagram

```mermaid
flowchart LR
    U[API Caller / Test Client]

    P8583[producer-iso8583]
    P20022[producer-iso20022]
    K[(Kafka)]
    C[consumer-banking]
    DB[(PostgreSQL)]
    DLQ[payments.dlq]

    OTel[OpenTelemetry Collector]
    ES[(Elasticsearch)]
    KBN[Kibana]
    FB[Filebeat]

    U -->|POST /api/v1/iso8583/produce| P8583
    U -->|POST /api/v1/iso20022/produce| P20022

    P8583 -->|payments.iso8583.in| K
    P20022 -->|payments.iso20022.in| K

    K --> C
    C --> DB
    C -->|on failure| DLQ
    DLQ --> K

    P8583 -->|OTLP traces/metrics| OTel
    P20022 -->|OTLP traces/metrics| OTel
    C -->|OTLP traces/metrics| OTel

    OTel --> ES
    FB -->|k8s logs| ES
    ES --> KBN
```

## Sequence: ISO 8583 Authorization Style Flow

```mermaid
sequenceDiagram
    participant Client as API Client
    participant P8583 as producer-iso8583
    participant Kafka as Kafka topic payments.iso8583.in
    participant Consumer as consumer-banking
    participant DB as PostgreSQL
    participant DLQ as Kafka topic payments.dlq

    Client->>P8583: POST /api/v1/iso8583/produce?operationType=AUTHORIZATION
    P8583->>P8583: Build PaymentEvent + Iso8583Payload
    P8583->>Kafka: Publish event
    Kafka->>Consumer: Deliver event
    Consumer->>DB: Check idempotency_keys by idempotency_key

    alt Not duplicate and operation valid
        Consumer->>DB: Upsert/modify accounts balances
        Consumer->>DB: Insert transactions(status=PROCESSED)
        Consumer->>DB: Insert idempotency_keys
        Consumer-->>Kafka: Ack offset
    else Duplicate
        Consumer-->>Kafka: Ack offset (skip)
    else Processing error
        Consumer->>DB: Insert transactions(status=FAILED, failure_reason)
        Consumer->>DLQ: Publish original event with error context
        Consumer-->>Kafka: Ack offset
    end
```

## Sequence: ISO 20022 Credit Transfer Flow

```mermaid
sequenceDiagram
    participant Client as API Client
    participant P20022 as producer-iso20022
    participant Kafka as Kafka topic payments.iso20022.in
    participant Consumer as consumer-banking
    participant DB as PostgreSQL

    Client->>P20022: POST /api/v1/iso20022/produce?operationType=CREDIT_TRANSFER
    P20022->>P20022: Build PaymentEvent + Iso20022Payload
    P20022->>Kafka: Publish event
    Kafka->>Consumer: Deliver event
    Consumer->>Consumer: Resolve debtor and creditor accounts
    Consumer->>DB: Debit source account
    Consumer->>DB: Credit destination account
    Consumer->>DB: Insert transactions(status=PROCESSED)
    Consumer->>DB: Insert idempotency_keys
    Consumer-->>Kafka: Ack offset
```

## Operation-to-Account Effects

```mermaid
flowchart TD
    OP[Operation Type] --> A[AUTHORIZATION/HOLD/CAPTURE/DEBIT]
    OP --> B[CREDIT/REFUND]
    OP --> C[REVERSAL]
    OP --> D[CREDIT_TRANSFER]

    A --> A1[Debit source account]
    B --> B1[Credit destination account]
    C --> C1[Credit source account]
    D --> D1[Debit source + Credit destination]
```