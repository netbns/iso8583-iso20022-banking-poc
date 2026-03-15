#!/usr/bin/env bash
set -euo pipefail

kubectl apply -f k8s/strimzi/kafka-cluster.yaml
kubectl wait --for=condition=Ready kafka/payment-kafka -n payment-poc --timeout=300s
kubectl apply -f k8s/strimzi/topics.yaml

echo "Strimzi Kafka cluster and topics deployed"
