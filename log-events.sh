#!/usr/bin/env bash
# Prints the Avro events of every Arcadia Editions service, one line per event: [topic] {json}
# Follows new events (and new topics) until Ctrl+C. Retry/DLQ topics are skipped.
# Usage: ./log-events.sh [--new] [topic-regex]
#   default: every event from the beginning; --new: only events produced from now on
#   topic-regex default: every <service>.<event>.event.avro.v1 topic
# The topic comes from the value schema id: TopicNameStrategy registers the schema as subject <topic>-value.
set -euo pipefail
cd "$(dirname "$0")"

FROM=--from-beginning
if [[ ${1:-} == --new ]]; then FROM=; shift; fi
INCLUDE=${1:-'[a-z-]+\.[a-z-]+\.event\.avro\.v1'}
REGISTRY=${REGISTRY:-http://localhost:8081}

echo "Starting consumer (~20s before the first event)..." >&2

docker compose exec -T schema-registry kafka-avro-console-consumer \
  --bootstrap-server kafka:19093 --include "$INCLUDE" $FROM \
  --group "log-events-$(date +%s)-$$" \
  --property schema.registry.url=http://schema-registry:8081 \
  --property print.schema.ids=true \
  --consumer-property metadata.max.age.ms=5000 </dev/null \
| awk -F'\t' -v registry="$REGISTRY" '
  /^\{/ {
    id = $NF
    if (!(id in topic)) {
      cmd = "curl -s " registry "/schemas/ids/" id "/subjects"
      cmd | getline subjects; close(cmd)
      match(subjects, /"[^"]+-value"/)
      topic[id] = (RSTART ? substr(subjects, RSTART + 1, RLENGTH - 8) : "schema " id)
    }
    printf "[%s] %s\n", topic[id], $1
    fflush()
  }'
