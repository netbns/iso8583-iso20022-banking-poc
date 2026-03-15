# Credit Card PoC - ISO 8583 and ISO 20022 Banking Flow

> A Proof of Concept demonstrating dual-channel payment processing with ISO 8583 (card transactions) and ISO 20022 (interbank transfers) using Kafka, Spring Boot, PostgreSQL, Kubernetes (Minikube), and Elastic observability.

---

## Table of Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Components](#components)
- [Payment Flow Explained](#payment-flow-explained)
- [Sequence Diagrams](#sequence-diagrams)
- [Tech Stack](#tech-stack)
- [Project Structure](#project-structure)
- [Getting Started](#getting-started)
- [Testing the Demo](#testing-the-demo)
- [Observability](#observability)
- [Technical Documentation](#technical-documentation)
- [Author](#author)
- [Acknowledgments](#acknowledgments)
- [Support](#support)
- [License](#license)

---

## Overview

This project simulates a banking-grade payment platform that receives and processes two different financial messaging styles:

- ISO 8583 for card/POS transaction operations (authorization, hold, capture, debit, credit, reversal, refund).
- ISO 20022 for richer transfer-style operations (credit transfer).

Both producer services publish canonical payment events into Kafka. A single consumer service applies business rules, persists transactions, enforces idempotency, and routes failures to a dead-letter topic.

No frontend is included. APIs are designed for direct usage with cURL, tests, and integration tooling.

---

## Architecture

```mermaid
graph TB
	Client([Client / cURL / Load Test])

	subgraph Minikube Cluster
		subgraph ns_pay[Namespace: payment-poc]
			P8583[producer-iso8583\nSpring Boot :8081]
			P20022[producer-iso20022\nSpring Boot :8082]
			K[(Kafka\nKRaft)]
			C[consumer-banking\nSpring Boot :8083]
			PG[(PostgreSQL)]
			DLQ[payments.dlq]
			OTel[OpenTelemetry Collector]
			FB[Filebeat]
		end

		subgraph ns_obs[Observability]
			ES[(Elasticsearch)]
			KB[Kibana\nNodePort 30056]
		end
	end

	Client -->|POST /api/v1/iso8583/produce| P8583
	Client -->|POST /api/v1/iso20022/produce| P20022
	P8583 -->|payments.iso8583.in| K
	P20022 -->|payments.iso20022.in| K
	K --> C
	C --> PG
	C -->|on processing failure| DLQ

	P8583 -. OTLP traces/metrics .-> OTel
	P20022 -. OTLP traces/metrics .-> OTel
	C -. OTLP traces/metrics .-> OTel
	OTel --> ES
	FB -->|k8s container logs| ES
	ES --> KB
```

### How the pieces connect

1. The client sends HTTP requests to either producer API.
2. Producer services build a canonical PaymentEvent with channel-specific payload and publish to Kafka.
3. consumer-banking consumes both topics with manual acknowledgment.
4. The operation engine applies account rules (including overdraft policy for premium accounts).
5. Transactions and idempotency keys are persisted in PostgreSQL.
6. Failures are persisted as FAILED and published to payments.dlq.
7. Traces, metrics, and logs are centralized in Elasticsearch and explored in Kibana.

---

## Components

### Producer ISO 8583

| Property | Value |
|---|---|
| Framework | Spring Boot 3.4.3 |
| Service | producer-iso8583 |
| Port | 8081 |
| Role | Simulates card transaction messages and publishes to Kafka |
| Endpoint | POST /api/v1/iso8583/produce?operationType=... |

Supported operation types:

- AUTHORIZATION
- HOLD
- CAPTURE
- DEBIT
- CREDIT
- REVERSAL
- REFUND

### Producer ISO 20022

| Property | Value |
|---|---|
| Framework | Spring Boot 3.4.3 |
| Service | producer-iso20022 |
| Port | 8082 |
| Role | Simulates transfer-style messages and publishes to Kafka |
| Endpoint | POST /api/v1/iso20022/produce?operationType=CREDIT_TRANSFER |

### Consumer Banking

| Property | Value |
|---|---|
| Framework | Spring Boot 3.4.3 |
| Service | consumer-banking |
| Port | 8083 |
| Role | Consumes payment events, applies business rules, persists outcomes |
| Input topics | payments.iso8583.in, payments.iso20022.in |
| Failure topic | payments.dlq |

Business behavior:

- Idempotency check before processing.
- Balance updates by operation type.
- FAILED transaction persistence on exception.
- DLQ publication on processing error.

### Infrastructure Components

| Component | Runtime | Purpose |
|---|---|---|
| Kafka | KRaft in Kubernetes | Event ingestion and buffering |
| PostgreSQL | 16 | Transactions and idempotency persistence |
| OpenTelemetry Collector | otelcol | Receives and exports traces/metrics |
| Elasticsearch | 8.x | Stores traces, metrics, and logs |
| Kibana | 8.x | Dashboards, search, and alerts |
| Filebeat | 8.x | Kubernetes log shipping |

---

## Payment Flow Explained

### ISO 8583 in this PoC

ISO 8583 models card network messaging. In this project, each request creates a PaymentEvent with an Iso8583Payload (MTI, STAN, RRN, amount, and card context metadata) and sends it to payments.iso8583.in.

### ISO 20022 in this PoC

ISO 20022 models richer interbank-style messaging. In this project, each request creates a PaymentEvent with an Iso20022Payload (message type, debtor/creditor accounts, settlement amount, and remittance context) and sends it to payments.iso20022.in.

### Operation mapping in consumer-banking

- AUTHORIZATION, HOLD, CAPTURE, DEBIT: debit source account.
- CREDIT, REFUND: credit destination account.
- REVERSAL: credit source account.
- CREDIT_TRANSFER: debit source and credit destination.

If any operation breaks account policy, the transaction is stored as FAILED and sent to DLQ.

---

## Sequence Diagrams

### Scenario 1: Successful ISO 8583 Authorization

```mermaid
sequenceDiagram
	autonumber
	participant Client
	participant P8583 as producer-iso8583
	participant Kafka as payments.iso8583.in
	participant Consumer as consumer-banking
	participant DB as PostgreSQL

	Client->>P8583: POST /api/v1/iso8583/produce?operationType=AUTHORIZATION
	P8583->>P8583: Build PaymentEvent + Iso8583Payload
	P8583->>Kafka: Publish event
	Kafka->>Consumer: Deliver event
	Consumer->>DB: Check idempotency_keys
	Consumer->>DB: Apply debit operation on source account
	Consumer->>DB: Insert transactions(status=PROCESSED)
	Consumer->>DB: Insert idempotency_keys
	Consumer-->>Kafka: Ack offset
	Consumer-->>Client: Processed asynchronously
```

### Scenario 2: Failed Operation and DLQ Route

```mermaid
sequenceDiagram
	autonumber
	participant Client
	participant P20022 as producer-iso20022
	participant Kafka as payments.iso20022.in
	participant Consumer as consumer-banking
	participant DB as PostgreSQL
	participant DLQ as payments.dlq

	Client->>P20022: POST /api/v1/iso20022/produce?operationType=CREDIT_TRANSFER
	P20022->>Kafka: Publish event
	Kafka->>Consumer: Deliver event
	Consumer->>DB: Check idempotency_keys
	Consumer->>DB: Try debit + credit operation
	DB-->>Consumer: Business rule exception (example: insufficient funds)
	Consumer->>DB: Insert transactions(status=FAILED, failure_reason)
	Consumer->>DLQ: Publish original event + error context
	Consumer-->>Kafka: Ack offset
```

---

## Tech Stack

| Technology | Version | Purpose |
|---|---|---|
| Java | 21 | Runtime for all services |
| Spring Boot | 3.4.3 | Application framework |
| Spring Web | Starter | REST APIs |
| Spring Kafka | Starter | Kafka producer/consumer |
| Spring Data JPA | Starter | Persistence abstraction |
| PostgreSQL Driver | Runtime | JDBC connectivity |
| Spring Actuator | Starter | Health and runtime metrics |
| Micrometer Tracing OTel | Library | Trace bridge |
| OpenTelemetry OTLP Exporter | Library | OTLP export |
| Micrometer OTLP Registry | Library | OTLP metrics export |
| Apache Kafka | KRaft | Event streaming |
| PostgreSQL | 16 | Relational persistence |
| Elasticsearch | 8.x | Telemetry storage |
| Kibana | 8.x | Telemetry visualization |
| OpenTelemetry Collector | latest | Telemetry pipeline |
| Filebeat | 8.x | Kubernetes logs shipping |
| Kubernetes/Minikube | latest | Container orchestration |

---

## Project Structure

```text
credit-card-poc/
├── README.md
├── pom.xml
├── docker-compose.yml
├── dev/
│   ├── bootstrap-local.sh
│   ├── bootstrap-minikube-all.sh
│   ├── build-images-minikube.sh
│   ├── create-topics.sh
│   ├── deploy-minikube-services.sh
│   ├── deploy-observability-minikube.sh
│   ├── setup-kibana-baseline.sh
│   └── stress-iso8583-mixed.sh
├── docs/
│   ├── PRODUCER_SERVICES.md
│   ├── DATABASE_MODEL.md
│   ├── ARCHITECTURE_DIAGRAMS.md
│   ├── MESSAGE_CONTRACTS.md
│   └── CONSUMER_OPERATION_RULES.md
├── k8s/
│   ├── base/
│   ├── strimzi/
│   └── observability/
└── services/
	├── shared-model/
	├── producer-iso8583/
	├── producer-iso20022/
	└── consumer-banking/
```

---

## Getting Started

### Prerequisites

| Requirement | Installation |
|---|---|
| Docker | Docker Desktop |
| Java | JDK 21 |
| Maven | 3.9+ |
| Minikube | brew install minikube |
| kubectl | brew install kubectl |

### 1. Local bootstrap

```bash
./dev/bootstrap-local.sh
```

### 2. Build all modules

```bash
mvn -DskipTests install
```

### 3. Run services locally (three terminals)

```bash
mvn -pl services/producer-iso8583 spring-boot:run
mvn -pl services/producer-iso20022 spring-boot:run
mvn -pl services/consumer-banking spring-boot:run
```

### 4. Minikube deployment

```bash
./dev/reset-minikube.sh
./dev/deploy-minikube-services.sh
```

---

## Testing the Demo

### Send ISO 8583 sample

```bash
curl -X POST "http://localhost:8081/api/v1/iso8583/produce?operationType=AUTHORIZATION"
```

### Send ISO 20022 sample

```bash
curl -X POST "http://localhost:8082/api/v1/iso20022/produce?operationType=CREDIT_TRANSFER"
```

### Stress test card operations

```bash
./dev/stress-iso8583-mixed.sh 120 40
```

### Check persisted transactions

```bash
docker exec -e PGPASSWORD=postgres poc-postgres \
  psql -U postgres -d payments \
  -c "select id, transaction_id, channel, operation_type, amount, status from transactions order by id desc limit 10;"
```

---

## Observability

### Deploy observability stack

```bash
./dev/deploy-observability-minikube.sh
./dev/setup-kibana-baseline.sh
```

### Access Kibana

```bash
http://$(minikube ip):30056
```

Dashboards:

- payments-reliability-overview
- payments-observability-advanced

Core telemetry streams:

- payments-traces
- .ds-metrics-generic-default-*
- .ds-payments-k8s-logs-*

---

## Technical Documentation

- [Producer Services](docs/PRODUCER_SERVICES.md)
- [Database Model and Relationships](docs/DATABASE_MODEL.md)
- [Architecture and Sequence Diagrams](docs/ARCHITECTURE_DIAGRAMS.md)
- [Message Contracts](docs/MESSAGE_CONTRACTS.md)
- [Consumer Operation Rules](docs/CONSUMER_OPERATION_RULES.md)

---

## Author

Diego Alonso Espinosa Jimenez - [@netbns](https://github.com/netbns)

---

## Acknowledgments

- ISO 8583 and ISO 20022 communities and banking standards bodies.
- Spring, Kafka, PostgreSQL, OpenTelemetry, and Elastic open-source ecosystems.
- Spec Driven Development approach used for this PoC.

---

## Support

For questions or issues:

- Open an issue on GitHub: https://github.com/netbns/iso8583-iso20022-banking-poc/issues
- Email: da.espinosa@uniandes.edu.co

---

## License

This project is a Proof of Concept for educational purposes.

Built with ❤️ and Spec Driven Development.
