#!/usr/bin/env bash
set -euo pipefail

docker compose up -d
./dev/create-topics.sh

echo "Local Kafka and Postgres are up"
