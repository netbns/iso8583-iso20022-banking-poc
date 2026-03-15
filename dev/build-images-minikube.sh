#!/usr/bin/env bash
set -euo pipefail

eval "$(minikube -p minikube docker-env)"

docker build -t producer-iso8583:local -f services/producer-iso8583/Dockerfile .
docker build -t producer-iso20022:local -f services/producer-iso20022/Dockerfile .
docker build -t consumer-banking:local -f services/consumer-banking/Dockerfile .

echo "Minikube-local images built successfully"
