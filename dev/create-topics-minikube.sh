#!/usr/bin/env bash
set -euo pipefail

NAMESPACE="${NAMESPACE:-payment-poc}"
KAFKA_POD="$(kubectl get pod -n "$NAMESPACE" -l app=kafka -o jsonpath='{.items[0].metadata.name}')"

create_topic() {
  local name="$1"
  local partitions="$2"
  local retention_ms="$3"

  kubectl exec -n "$NAMESPACE" "$KAFKA_POD" -- bash -lc "\
    if command -v kafka-topics >/dev/null 2>&1; then TOPIC_CMD=kafka-topics; \
    elif command -v kafka-topics.sh >/dev/null 2>&1; then TOPIC_CMD=kafka-topics.sh; \
    else TOPIC_CMD=/opt/kafka/bin/kafka-topics.sh; fi; \
    \$TOPIC_CMD --bootstrap-server kafka:9092 --create --if-not-exists \
      --topic '$name' --partitions '$partitions' --replication-factor 1 \
      --config min.insync.replicas=1 --config retention.ms='$retention_ms'"
}

create_topic "payments.iso8583.in" 6 259200000
create_topic "payments.iso20022.in" 6 259200000
create_topic "payments.processed" 3 259200000
create_topic "payments.audit" 3 604800000
create_topic "payments.dlq" 3 604800000

echo "Minikube topics created successfully"
