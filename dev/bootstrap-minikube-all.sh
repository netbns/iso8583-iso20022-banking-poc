#!/usr/bin/env bash
set -euo pipefail

./dev/reset-minikube.sh
./dev/build-images-minikube.sh
./dev/deploy-minikube-services.sh

echo "Minikube full bootstrap completed"
