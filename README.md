# Credit Card PoC - Dual Channel Payments

This repository implements a backend-only payment simulation PoC in English.

## Scope

- ISO8583 producer service (card-style transactions with basic EMV fields)
- ISO20022 producer service (pacs.008-inspired transfer messages)
- Banking consumer service with PostgreSQL persistence and idempotency checks
- Kafka topics for channel input, processed events, audit, and DLQ
- Minikube-first runtime with Strimzi Kafka (KRaft)
- Observability-ready service setup (Actuator + tracing bridge)

No business frontend is included. Producers simulate client/card behavior through APIs.

## Modules

- `services/shared-model`
- `services/producer-iso8583`
- `services/producer-iso20022`
- `services/consumer-banking`

## Tech Stack

### Core Platform

- Java 21
- Maven multi-module project
- Spring Boot 3.4.3

### Application Libraries

- Spring Web (`spring-boot-starter-web`) for REST APIs
- Spring Kafka (`spring-kafka`) for producer/consumer messaging
- Spring Data JPA (`spring-boot-starter-data-jpa`) for persistence
- PostgreSQL JDBC driver (`org.postgresql:postgresql`)
- Spring Boot Actuator (`spring-boot-starter-actuator`) for health and metrics

### Observability Libraries

- Micrometer Tracing OTel bridge (`micrometer-tracing-bridge-otel`)
- OpenTelemetry OTLP exporter (`opentelemetry-exporter-otlp`)
- Micrometer OTLP registry (`micrometer-registry-otlp`)

### Infrastructure

- Apache Kafka (KRaft mode in Kubernetes)
- PostgreSQL
- Minikube + Kubernetes manifests
- OpenTelemetry Collector
- Elasticsearch + Kibana
- Filebeat

## Technical Documentation

- [Producer Services](docs/PRODUCER_SERVICES.md)
- [Database Model and Relationships](docs/DATABASE_MODEL.md)
- [Architecture and Sequence Diagrams](docs/ARCHITECTURE_DIAGRAMS.md)
- [Message Contracts](docs/MESSAGE_CONTRACTS.md)
- [Consumer Operation Rules](docs/CONSUMER_OPERATION_RULES.md)

## Quick Start (Local)

1. Start infrastructure:

```bash
./dev/bootstrap-local.sh
```

2. Build all modules:

```bash
mvn clean package
```

3. Run services in separate terminals:

```bash
mvn -pl services/producer-iso8583 spring-boot:run
mvn -pl services/producer-iso20022 spring-boot:run
mvn -pl services/consumer-banking spring-boot:run
```

4. Produce sample ISO8583 message:

```bash
curl -X POST "http://localhost:8081/api/v1/iso8583/produce?operationType=AUTHORIZATION"
```

5. Produce sample ISO20022 message:

```bash
curl -X POST "http://localhost:8082/api/v1/iso20022/produce?operationType=CREDIT_TRANSFER"
```

## Minikube Runtime

1. Reset cluster:

```bash
./dev/reset-minikube.sh
```

2. Deploy Kafka, Postgres, and all services:

```bash
./dev/deploy-minikube-services.sh
```

3. Build local images in Minikube Docker when code changes:

```bash
./dev/build-images-minikube.sh
```

## Observability Stack (Minikube)

Deploy Elasticsearch + Kibana + OpenTelemetry Collector:

```bash
./dev/deploy-observability-minikube.sh
```

This deploys:

- `otel-collector` for traces and OTLP metrics export
- `filebeat` for Kubernetes container log shipping to Elasticsearch
- Elasticsearch indices/data streams: `payments-traces`, `.ds-metrics-generic-default-*`, `payments-k8s-logs-*`

Create Kibana baseline assets (data view, dashboard, alerts):

```bash
./dev/setup-kibana-baseline.sh
```

Dashboards created:

- `payments-reliability-overview`
- `payments-observability-advanced` (latency percentile view, service error-rate view, consumer lag approximation, DLQ growth)

Kibana UI:

```bash
http://$(minikube ip):30056
```

Services are configured to export traces over OTLP HTTP to:

```bash
http://otel-collector.payment-poc.svc:4318/v1/traces
```

## Topic Baseline

- `payments.iso8583.in` (6 partitions)
- `payments.iso20022.in` (6 partitions)
- `payments.processed` (3 partitions)
- `payments.audit` (3 partitions)
- `payments.dlq` (3 partitions)

## Current Implementation Status

- Monorepo and modules scaffolded
- Canonical payment event model implemented
- Producer APIs implemented
- Consumer ingestion with manual acknowledgment implemented
- Operation engine implemented for auth/hold/capture/debit/credit/reversal/refund/credit-transfer
- Account model implemented with account-type overdraft policy (STANDARD vs PREMIUM)
- Idempotency key table and checks implemented
- DLQ publication path for processing failures implemented
- Local and Minikube Kafka bootstrap scripts implemented
- Consumer operation behavior documented in `docs/CONSUMER_OPERATION_RULES.md`

## Next Steps

- Add dashboards and alerts for transaction latency, DLQ growth, and consumer lag

## Author

Diego Alonso Espinosa Jimenez - [@netbns](https://github.com/netbns)

## Acknowledgments

- Thanks to the open-source communities behind Spring, Kafka, PostgreSQL, OpenTelemetry, and Elastic.
- Thanks to the Spec Driven Development mindset used to shape this PoC.

## Support

For questions or issues:

- Open an issue on GitHub
- Email: da.espinosa@uniandes.edu.co

## License

This project is a Proof of Concept for educational purposes.

Built with ❤️ and Spec Driven Development.

## Create GitHub Repository

This project is fully documented in English and ready to publish to GitHub.

If you have GitHub CLI authenticated, run:

```bash
gh repo create <owner>/<repo-name> --private --source=. --remote=origin --push
```

Example:

```bash
gh repo create diegoe-jimenez/credit-card-poc --private --source=. --remote=origin --push
```
