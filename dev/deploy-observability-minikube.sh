#!/usr/bin/env bash
set -euo pipefail

kubectl get namespace payment-poc >/dev/null 2>&1 || kubectl create namespace payment-poc

kubectl apply -f k8s/observability/elasticsearch.yaml
kubectl rollout status deployment/elasticsearch -n payment-poc --timeout=360s

kubectl apply -f k8s/observability/kibana.yaml
kubectl apply -f k8s/observability/otel-collector.yaml
kubectl apply -f k8s/observability/filebeat.yaml

kubectl rollout status deployment/kibana -n payment-poc --timeout=360s
kubectl rollout status deployment/otel-collector -n payment-poc --timeout=180s
kubectl rollout status daemonset/filebeat -n payment-poc --timeout=240s

echo "Observability stack deployed successfully"
echo "Kibana URL: $(minikube ip):30056"
