#!/usr/bin/env bash
set -euo pipefail

STRIMZI_VERSION="${STRIMZI_VERSION:-0.45.0}"
NAMESPACE="${NAMESPACE:-payment-poc}"

kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f "https://github.com/strimzi/strimzi-kafka-operator/releases/download/${STRIMZI_VERSION}/strimzi-cluster-operator-${STRIMZI_VERSION}.yaml" -n "$NAMESPACE"
kubectl apply -f k8s/strimzi/leader-election-rbac.yaml

echo "Strimzi operator installation started in namespace $NAMESPACE"
