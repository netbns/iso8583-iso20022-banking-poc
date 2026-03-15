#!/usr/bin/env bash
set -euo pipefail

NAMESPACE="payment-poc"
KIBANA_LOCAL_PORT="15601"
KIBANA_URL="http://127.0.0.1:${KIBANA_LOCAL_PORT}"

# Baseline tuning profile for higher traffic environments (e.g., 200+ TPS).
RULE_SCHEDULE_INTERVAL="${RULE_SCHEDULE_INTERVAL:-1m}"
ALERT_WINDOW_MINUTES="${ALERT_WINDOW_MINUTES:-5}"
LATENCY_SPAN_DURATION_THRESHOLD="${LATENCY_SPAN_DURATION_THRESHOLD:-750000}"
LATENCY_COUNT_THRESHOLD="${LATENCY_COUNT_THRESHOLD:-120}"
ERROR_COUNT_THRESHOLD="${ERROR_COUNT_THRESHOLD:-20}"
DLQ_COUNT_THRESHOLD="${DLQ_COUNT_THRESHOLD:-5}"

cleanup() {
  if [[ -n "${PF_PID:-}" ]]; then
    kill "${PF_PID}" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

kubectl -n "${NAMESPACE}" port-forward svc/kibana "${KIBANA_LOCAL_PORT}":5601 >/tmp/pf-kibana.log 2>&1 &
PF_PID=$!

for _ in {1..60}; do
  if curl -sS "${KIBANA_URL}/api/status" >/dev/null 2>&1; then
    break
  fi
  sleep 2
done

status_code=$(curl -sS -o /tmp/kibana-status.json -w "%{http_code}" "${KIBANA_URL}/api/status")
if [[ "${status_code}" -lt 200 || "${status_code}" -ge 300 ]]; then
  echo "Kibana is not reachable"
  cat /tmp/kibana-status.json
  exit 1
fi

call_kibana() {
  local method="$1"
  local path="$2"
  local payload_file="$3"

  local code
  code=$(curl -sS -o /tmp/kibana-api.json -w "%{http_code}" \
    -X "${method}" "${KIBANA_URL}${path}" \
    -H "kbn-xsrf: true" \
    -H "Content-Type: application/json" \
    --data-binary "@${payload_file}")

  if [[ "${code}" -lt 200 || "${code}" -ge 300 ]]; then
    echo "Kibana API call failed: ${method} ${path} (HTTP ${code})"
    cat /tmp/kibana-api.json
    exit 1
  fi
}

cat > /tmp/index-pattern.json <<'JSON'
{
  "attributes": {
    "title": "payments-traces",
    "timeFieldName": "@timestamp",
    "allowNoIndex": true,
    "fieldAttrs": "{}",
    "fields": "[]"
  }
}
JSON
call_kibana "POST" "/api/saved_objects/index-pattern/payments-traces-dv?overwrite=true" "/tmp/index-pattern.json"

cat > /tmp/index-pattern-logs.json <<'JSON'
{
  "attributes": {
    "title": "payments-k8s-logs-*",
    "timeFieldName": "@timestamp",
    "allowNoIndex": true,
    "fieldAttrs": "{}",
    "fields": "[]"
  }
}
JSON
call_kibana "POST" "/api/saved_objects/index-pattern/payments-logs-dv?overwrite=true" "/tmp/index-pattern-logs.json"

cat > /tmp/index-pattern-metrics.json <<'JSON'
{
  "attributes": {
    "title": ".ds-metrics-generic-default*",
    "timeFieldName": "@timestamp",
    "allowNoIndex": true,
    "fieldAttrs": "{}",
    "fields": "[]"
  }
}
JSON
call_kibana "POST" "/api/saved_objects/index-pattern/payments-metrics-dv?overwrite=true" "/tmp/index-pattern-metrics.json"

cat > /tmp/search-latency.json <<'JSON'
{
  "attributes": {
    "title": "Payments Traces - High Latency",
    "description": "Top spans by duration",
    "columns": ["@timestamp", "Resource.service.name", "Name", "Duration", "TraceStatus"],
    "sort": [["Duration", "desc"]],
    "kibanaSavedObjectMeta": {
      "searchSourceJSON": "{\"query\":{\"language\":\"kuery\",\"query\":\"Duration >= 10000\"},\"filter\":[],\"indexRefName\":\"kibanaSavedObjectMeta.searchSourceJSON.index\"}"
    }
  },
  "references": [
    {
      "id": "payments-traces-dv",
      "name": "kibanaSavedObjectMeta.searchSourceJSON.index",
      "type": "index-pattern"
    }
  ]
}
JSON
call_kibana "POST" "/api/saved_objects/search/payments-traces-latency-search?overwrite=true" "/tmp/search-latency.json"

cat > /tmp/search-errors.json <<'JSON'
{
  "attributes": {
    "title": "Payments Traces - Error Spans",
    "description": "Spans with non-success status",
    "columns": ["@timestamp", "Resource.service.name", "Name", "TraceStatus", "Attributes.outcome", "Attributes.status"],
    "sort": [["@timestamp", "desc"]],
    "kibanaSavedObjectMeta": {
      "searchSourceJSON": "{\"query\":{\"language\":\"kuery\",\"query\":\"TraceStatus > 0 or Attributes.outcome : \\\"FAILURE\\\"\"},\"filter\":[],\"indexRefName\":\"kibanaSavedObjectMeta.searchSourceJSON.index\"}"
    }
  },
  "references": [
    {
      "id": "payments-traces-dv",
      "name": "kibanaSavedObjectMeta.searchSourceJSON.index",
      "type": "index-pattern"
    }
  ]
}
JSON
call_kibana "POST" "/api/saved_objects/search/payments-traces-errors-search?overwrite=true" "/tmp/search-errors.json"

cat > /tmp/search-dlq.json <<'JSON'
{
  "attributes": {
    "title": "Payments Traces - DLQ Signals",
    "description": "Potential DLQ-related spans",
    "columns": ["@timestamp", "Resource.service.name", "Name", "Attributes.uri", "Attributes.http.url", "Attributes.exception"],
    "sort": [["@timestamp", "desc"]],
    "kibanaSavedObjectMeta": {
      "searchSourceJSON": "{\"query\":{\"language\":\"kuery\",\"query\":\"Name : *dlq* or Attributes.uri : *dlq* or Attributes.http.url : *dlq*\"},\"filter\":[],\"indexRefName\":\"kibanaSavedObjectMeta.searchSourceJSON.index\"}"
    }
  },
  "references": [
    {
      "id": "payments-traces-dv",
      "name": "kibanaSavedObjectMeta.searchSourceJSON.index",
      "type": "index-pattern"
    }
  ]
}
JSON
call_kibana "POST" "/api/saved_objects/search/payments-traces-dlq-search?overwrite=true" "/tmp/search-dlq.json"

cat > /tmp/search-latency-percentiles.json <<'JSON'
{
  "attributes": {
    "title": "Payments Traces - Latency Percentile View",
    "description": "Tail latency view using sorted span durations",
    "columns": ["@timestamp", "Resource.service.name", "Name", "Duration"],
    "sort": [["Duration", "desc"]],
    "kibanaSavedObjectMeta": {
      "searchSourceJSON": "{\"query\":{\"language\":\"kuery\",\"query\":\"Duration >= 1000\"},\"filter\":[],\"indexRefName\":\"kibanaSavedObjectMeta.searchSourceJSON.index\"}"
    }
  },
  "references": [
    {
      "id": "payments-traces-dv",
      "name": "kibanaSavedObjectMeta.searchSourceJSON.index",
      "type": "index-pattern"
    }
  ]
}
JSON
call_kibana "POST" "/api/saved_objects/search/payments-traces-latency-percentiles-search?overwrite=true" "/tmp/search-latency-percentiles.json"

cat > /tmp/search-service-error-rate.json <<'JSON'
{
  "attributes": {
    "title": "Payments Traces - Service Error Rate View",
    "description": "Errors by service with recent failed spans",
    "columns": ["@timestamp", "Resource.service.name", "Name", "TraceStatus", "Attributes.outcome", "Attributes.status"],
    "sort": [["@timestamp", "desc"]],
    "kibanaSavedObjectMeta": {
      "searchSourceJSON": "{\"query\":{\"language\":\"kuery\",\"query\":\"TraceStatus > 0 or Attributes.outcome : \\\"FAILURE\\\"\"},\"filter\":[],\"indexRefName\":\"kibanaSavedObjectMeta.searchSourceJSON.index\"}"
    }
  },
  "references": [
    {
      "id": "payments-traces-dv",
      "name": "kibanaSavedObjectMeta.searchSourceJSON.index",
      "type": "index-pattern"
    }
  ]
}
JSON
call_kibana "POST" "/api/saved_objects/search/payments-service-error-rate-search?overwrite=true" "/tmp/search-service-error-rate.json"

cat > /tmp/search-consumer-lag.json <<'JSON'
{
  "attributes": {
    "title": "Payments Metrics - Consumer Lag Approximation",
    "description": "Lag-oriented Kafka consumer metrics",
    "columns": ["@timestamp", "resource.attributes.service.name", "metric.name", "value", "sum"],
    "sort": [["@timestamp", "desc"]],
    "kibanaSavedObjectMeta": {
      "searchSourceJSON": "{\"query\":{\"language\":\"kuery\",\"query\":\"metric.name : *lag*\"},\"filter\":[],\"indexRefName\":\"kibanaSavedObjectMeta.searchSourceJSON.index\"}"
    }
  },
  "references": [
    {
      "id": "payments-metrics-dv",
      "name": "kibanaSavedObjectMeta.searchSourceJSON.index",
      "type": "index-pattern"
    }
  ]
}
JSON
call_kibana "POST" "/api/saved_objects/search/payments-consumer-lag-search?overwrite=true" "/tmp/search-consumer-lag.json"

cat > /tmp/search-dlq-growth-logs.json <<'JSON'
{
  "attributes": {
    "title": "Payments Logs - DLQ Growth Signals",
    "description": "Log-based DLQ growth and processing failures",
    "columns": ["@timestamp", "kubernetes.pod.name", "message"],
    "sort": [["@timestamp", "desc"]],
    "kibanaSavedObjectMeta": {
      "searchSourceJSON": "{\"query\":{\"language\":\"kuery\",\"query\":\"message : *dlq* or message : *failed*\"},\"filter\":[],\"indexRefName\":\"kibanaSavedObjectMeta.searchSourceJSON.index\"}"
    }
  },
  "references": [
    {
      "id": "payments-logs-dv",
      "name": "kibanaSavedObjectMeta.searchSourceJSON.index",
      "type": "index-pattern"
    }
  ]
}
JSON
call_kibana "POST" "/api/saved_objects/search/payments-dlq-growth-logs-search?overwrite=true" "/tmp/search-dlq-growth-logs.json"

cat > /tmp/dashboard.json <<'JSON'
{
  "attributes": {
    "title": "Payments Reliability Overview",
    "description": "Latency, errors, and DLQ signals based on trace data",
    "hits": 0,
    "optionsJSON": "{\"useMargins\":true,\"syncColors\":false,\"hidePanelTitles\":false}",
    "panelsJSON": "[{\"version\":\"8.17.3\",\"type\":\"search\",\"gridData\":{\"x\":0,\"y\":0,\"w\":48,\"h\":12,\"i\":\"1\"},\"panelIndex\":\"1\",\"panelRefName\":\"panel_0\",\"embeddableConfig\":{}},{\"version\":\"8.17.3\",\"type\":\"search\",\"gridData\":{\"x\":0,\"y\":12,\"w\":24,\"h\":12,\"i\":\"2\"},\"panelIndex\":\"2\",\"panelRefName\":\"panel_1\",\"embeddableConfig\":{}},{\"version\":\"8.17.3\",\"type\":\"search\",\"gridData\":{\"x\":24,\"y\":12,\"w\":24,\"h\":12,\"i\":\"3\"},\"panelIndex\":\"3\",\"panelRefName\":\"panel_2\",\"embeddableConfig\":{}}]",
    "timeRestore": false,
    "kibanaSavedObjectMeta": {
      "searchSourceJSON": "{\"query\":{\"language\":\"kuery\",\"query\":\"\"},\"filter\":[]}"
    }
  },
  "references": [
    {
      "id": "payments-traces-latency-search",
      "name": "panel_0",
      "type": "search"
    },
    {
      "id": "payments-traces-errors-search",
      "name": "panel_1",
      "type": "search"
    },
    {
      "id": "payments-traces-dlq-search",
      "name": "panel_2",
      "type": "search"
    }
  ]
}
JSON
call_kibana "POST" "/api/saved_objects/dashboard/payments-reliability-overview?overwrite=true" "/tmp/dashboard.json"

cat > /tmp/dashboard-advanced.json <<'JSON'
{
  "attributes": {
    "title": "Payments Observability Advanced",
    "description": "Latency percentile view, service error-rate view, consumer lag approximation, and DLQ growth",
    "hits": 0,
    "optionsJSON": "{\"useMargins\":true,\"syncColors\":false,\"hidePanelTitles\":false}",
    "panelsJSON": "[{\"version\":\"8.17.3\",\"type\":\"search\",\"gridData\":{\"x\":0,\"y\":0,\"w\":24,\"h\":11,\"i\":\"1\"},\"panelIndex\":\"1\",\"panelRefName\":\"panel_0\",\"embeddableConfig\":{}},{\"version\":\"8.17.3\",\"type\":\"search\",\"gridData\":{\"x\":24,\"y\":0,\"w\":24,\"h\":11,\"i\":\"2\"},\"panelIndex\":\"2\",\"panelRefName\":\"panel_1\",\"embeddableConfig\":{}},{\"version\":\"8.17.3\",\"type\":\"search\",\"gridData\":{\"x\":0,\"y\":11,\"w\":24,\"h\":11,\"i\":\"3\"},\"panelIndex\":\"3\",\"panelRefName\":\"panel_2\",\"embeddableConfig\":{}},{\"version\":\"8.17.3\",\"type\":\"search\",\"gridData\":{\"x\":24,\"y\":11,\"w\":24,\"h\":11,\"i\":\"4\"},\"panelIndex\":\"4\",\"panelRefName\":\"panel_3\",\"embeddableConfig\":{}}]",
    "timeRestore": false,
    "kibanaSavedObjectMeta": {
      "searchSourceJSON": "{\"query\":{\"language\":\"kuery\",\"query\":\"\"},\"filter\":[]}"
    }
  },
  "references": [
    {
      "id": "payments-traces-latency-percentiles-search",
      "name": "panel_0",
      "type": "search"
    },
    {
      "id": "payments-service-error-rate-search",
      "name": "panel_1",
      "type": "search"
    },
    {
      "id": "payments-consumer-lag-search",
      "name": "panel_2",
      "type": "search"
    },
    {
      "id": "payments-dlq-growth-logs-search",
      "name": "panel_3",
      "type": "search"
    }
  ]
}
JSON
call_kibana "POST" "/api/saved_objects/dashboard/payments-observability-advanced?overwrite=true" "/tmp/dashboard-advanced.json"

recreate_rule() {
  local rule_name="$1"
  local payload_file="$2"
  local code

  local find_json
  find_json=$(curl -sS \
    -H "kbn-xsrf: true" \
    "${KIBANA_URL}/api/alerting/rules/_find?search=${rule_name// /%20}&search_fields=name&per_page=100")

  while IFS= read -r existing_id; do
    [[ -z "${existing_id}" ]] && continue
    curl -sS -o /tmp/kibana-rule-delete.json -w "%{http_code}" \
      -X DELETE "${KIBANA_URL}/api/alerting/rule/${existing_id}" \
      -H "kbn-xsrf: true" >/tmp/kibana-rule-delete-code.txt
  done < <(echo "${find_json}" | jq -r --arg name "${rule_name}" '.data[] | select(.name == $name) | .id')

  code=$(curl -sS -o /tmp/kibana-rule.json -w "%{http_code}" \
    -X POST "${KIBANA_URL}/api/alerting/rule" \
    -H "kbn-xsrf: true" \
    -H "Content-Type: application/json" \
    --data-binary "@${payload_file}")

  if [[ "${code}" -lt 200 || "${code}" -ge 300 ]]; then
    echo "Kibana alert rule creation failed (HTTP ${code})"
    cat /tmp/kibana-rule.json
    exit 1
  fi
}

cat > /tmp/rule-latency.json <<JSON
{
  "name": "Payments High Latency Spans",
  "rule_type_id": ".es-query",
  "consumer": "stackAlerts",
  "schedule": { "interval": "${RULE_SCHEDULE_INTERVAL}" },
  "notify_when": "onActiveAlert",
  "tags": ["payments", "latency"],
  "params": {
    "searchType": "esQuery",
    "index": ["payments-traces"],
    "timeField": "@timestamp",
    "esQuery": "{\"query\":{\"range\":{\"Duration\":{\"gte\":${LATENCY_SPAN_DURATION_THRESHOLD}}}}}",
    "aggType": "count",
    "groupBy": "all",
    "termSize": 5,
    "timeWindowSize": ${ALERT_WINDOW_MINUTES},
    "timeWindowUnit": "m",
    "threshold": [${LATENCY_COUNT_THRESHOLD}],
    "thresholdComparator": ">",
    "size": 100,
    "excludeHitsFromPreviousRun": true
  },
  "actions": []
}
JSON
recreate_rule "Payments High Latency Spans" "/tmp/rule-latency.json"

cat > /tmp/rule-errors.json <<JSON
{
  "name": "Payments Error Trace Spans",
  "rule_type_id": ".es-query",
  "consumer": "stackAlerts",
  "schedule": { "interval": "${RULE_SCHEDULE_INTERVAL}" },
  "notify_when": "onActiveAlert",
  "tags": ["payments", "errors"],
  "params": {
    "searchType": "esQuery",
    "index": ["payments-traces"],
    "timeField": "@timestamp",
    "esQuery": "{\"query\":{\"bool\":{\"should\":[{\"range\":{\"TraceStatus\":{\"gt\":0}}},{\"match\":{\"Attributes.outcome\":\"FAILURE\"}}],\"minimum_should_match\":1}}}",
    "aggType": "count",
    "groupBy": "all",
    "termSize": 5,
    "timeWindowSize": ${ALERT_WINDOW_MINUTES},
    "timeWindowUnit": "m",
    "threshold": [${ERROR_COUNT_THRESHOLD}],
    "thresholdComparator": ">=",
    "size": 100,
    "excludeHitsFromPreviousRun": true
  },
  "actions": []
}
JSON
recreate_rule "Payments Error Trace Spans" "/tmp/rule-errors.json"

cat > /tmp/rule-dlq.json <<JSON
{
  "name": "Payments DLQ Signal Growth",
  "rule_type_id": ".es-query",
  "consumer": "stackAlerts",
  "schedule": { "interval": "${RULE_SCHEDULE_INTERVAL}" },
  "notify_when": "onActiveAlert",
  "tags": ["payments", "dlq"],
  "params": {
    "searchType": "esQuery",
    "index": ["payments-traces"],
    "timeField": "@timestamp",
    "esQuery": "{\"query\":{\"bool\":{\"should\":[{\"wildcard\":{\"Name\":\"*dlq*\"}},{\"wildcard\":{\"Attributes.uri\":\"*dlq*\"}},{\"wildcard\":{\"Attributes.http.url\":\"*dlq*\"}}],\"minimum_should_match\":1}}}",
    "aggType": "count",
    "groupBy": "all",
    "termSize": 5,
    "timeWindowSize": ${ALERT_WINDOW_MINUTES},
    "timeWindowUnit": "m",
    "threshold": [${DLQ_COUNT_THRESHOLD}],
    "thresholdComparator": ">=",
    "size": 100,
    "excludeHitsFromPreviousRun": true
  },
  "actions": []
}
JSON
recreate_rule "Payments DLQ Signal Growth" "/tmp/rule-dlq.json"

echo "Kibana baseline objects created:"
echo "- Data view: payments-traces-dv"
echo "- Data view: payments-logs-dv"
echo "- Data view: payments-metrics-dv"
echo "- Dashboard: payments-reliability-overview"
echo "- Dashboard: payments-observability-advanced"
echo "- Alerts: Payments High Latency Spans, Payments Error Trace Spans, Payments DLQ Signal Growth"
