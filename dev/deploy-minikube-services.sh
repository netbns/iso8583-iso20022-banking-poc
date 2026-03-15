#!/usr/bin/env bash
set -euo pipefail

kubectl get namespace payment-poc >/dev/null 2>&1 || kubectl create namespace payment-poc

kubectl apply -f k8s/base/kafka-zookeeper.yaml
kubectl rollout status deployment/kafka -n payment-poc --timeout=360s
./dev/create-topics-minikube.sh

kubectl apply -f k8s/base/postgres.yaml
kubectl rollout status deployment/postgres -n payment-poc --timeout=180s

kubectl apply -f k8s/base/producer-iso8583.yaml
kubectl apply -f k8s/base/producer-iso20022.yaml
kubectl apply -f k8s/base/consumer-banking.yaml

kubectl rollout status deployment/producer-iso8583 -n payment-poc --timeout=240s
kubectl rollout status deployment/producer-iso20022 -n payment-poc --timeout=240s
kubectl rollout status deployment/consumer-banking -n payment-poc --timeout=240s

echo "Application services deployed successfully"
