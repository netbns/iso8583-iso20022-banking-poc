#!/usr/bin/env bash
set -euo pipefail

NAMESPACE="payment-poc"
SERVICE="producer-iso8583"
LOCAL_PORT="18083"
TARGET_PORT="8081"
REQ_PER_OP="${1:-100}"
PARALLELISM="${2:-30}"
OPS=(AUTHORIZATION HOLD CAPTURE DEBIT CREDIT REVERSAL REFUND)

START_UTC="$(date -u +"%Y-%m-%d %H:%M:%S")"

echo "[stress] start_utc=${START_UTC} req_per_op=${REQ_PER_OP} parallelism=${PARALLELISM}"

kubectl -n "${NAMESPACE}" port-forward "svc/${SERVICE}" "${LOCAL_PORT}:${TARGET_PORT}" >/tmp/pf-iso8583-stress.log 2>&1 &
PF_PID=$!
cleanup() {
  kill "${PF_PID}" >/dev/null 2>&1 || true
}
trap cleanup EXIT
sleep 2

for op in "${OPS[@]}"; do
  out="/tmp/stress_${op}.jsonl"
  echo "[stress] op=${op} requests=${REQ_PER_OP}"
  seq 1 "${REQ_PER_OP}" | xargs -P "${PARALLELISM}" -I{} curl -sS -X POST "http://127.0.0.1:${LOCAL_PORT}/api/v1/iso8583/produce?operationType=${op}" > "${out}"
  accepted=$(rg -o '"eventId"' "${out}" | wc -l | tr -d ' ')
  echo "[stress] op=${op} accepted=${accepted}"
done

echo "[stress] waiting_for_processing=20s"
sleep 20

echo "[stress] db_summary_by_operation_status"
kubectl -n "${NAMESPACE}" exec deploy/postgres -- env PGPASSWORD=postgres psql -U postgres -d payments -c "select operation_type, status, count(*) from transactions where channel='ISO8583' and processed_at >= '${START_UTC}+00'::timestamptz group by operation_type, status order by operation_type, status;"

echo "[stress] db_summary_by_status"
kubectl -n "${NAMESPACE}" exec deploy/postgres -- env PGPASSWORD=postgres psql -U postgres -d payments -c "select status, count(*) from transactions where channel='ISO8583' and processed_at >= '${START_UTC}+00'::timestamptz group by status order by status;"

echo "[stress] sample_failures"
kubectl -n "${NAMESPACE}" exec deploy/postgres -- env PGPASSWORD=postgres psql -U postgres -d payments -c "select operation_type, failure_reason, processed_at from transactions where channel='ISO8583' and status='FAILED' and processed_at >= '${START_UTC}+00'::timestamptz order by processed_at desc limit 10;"
