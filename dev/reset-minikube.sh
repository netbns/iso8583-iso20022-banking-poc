#!/usr/bin/env bash
set -euo pipefail

MINIKUBE_CPUS="${MINIKUBE_CPUS:-6}"
MINIKUBE_MEMORY_MB="${MINIKUBE_MEMORY_MB:-12288}"

minikube delete --all --purge
minikube start --cpus="$MINIKUBE_CPUS" --memory="$MINIKUBE_MEMORY_MB" --addons=metrics-server

kubectl create namespace payment-poc --dry-run=client -o yaml | kubectl apply -f -

echo "Minikube reset complete"
