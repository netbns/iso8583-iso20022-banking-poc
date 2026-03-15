#!/usr/bin/env bash
set -euo pipefail

BOOTSTRAP_SERVERS="${KAFKA_BOOTSTRAP_SERVERS:-localhost:9092}"

create_topic() {
  local name="$1"
  local partitions="$2"
  local retention_ms="$3"

  docker exec poc-kafka kafka-topics \
    --bootstrap-server "$BOOTSTRAP_SERVERS" \
    --create --if-not-exists \
    --topic "$name" \
    --partitions "$partitions" \
    --replication-factor 1 \
    --config min.insync.replicas=1 \
    --config retention.ms="$retention_ms"
}

create_topic "payments.iso8583.in" 6 259200000
create_topic "payments.iso20022.in" 6 259200000
create_topic "payments.processed" 3 259200000
create_topic "payments.audit" 3 604800000
create_topic "payments.dlq" 3 604800000

echo "Topics created successfully"
