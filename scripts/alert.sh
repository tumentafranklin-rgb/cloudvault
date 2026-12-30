#!/usr/bin/env bash
# Write down what failed, and send it to a chat if ALERT_WEBHOOK is in .env
source "$(dirname "$0")/common.sh"

message="CloudVault problem: $1 failed at $(date '+%F %T')"
echo "$message" | tee -a alerts.log

if [ -n "${ALERT_WEBHOOK:-}" ]; then
  body=$(python3 -c 'import json, sys; print(json.dumps({"content": sys.argv[1]}))' "$message")
  curl --fail --silent --show-error --max-time 10 \
    -H "Content-Type: application/json" -d "$body" "$ALERT_WEBHOOK"
fi
