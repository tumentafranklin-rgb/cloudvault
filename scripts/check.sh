#!/usr/bin/env bash
# Are the backups new, undamaged, and able to be restored?
source "$(dirname "$0")/common.sh"

MAX_AGE=30

for site in "$SITE_A" "$SITE_B"; do
  age=$(restic -r "$site" snapshots --latest 1 --json | python3 -c '
import json, sys
from datetime import datetime, timezone
times = [datetime.fromisoformat(item["time"]) for item in json.load(sys.stdin)]
print(int((datetime.now(timezone.utc) - max(times)).total_seconds() // 60))')

  if [ "$age" -gt "$MAX_AGE" ]; then
    echo "FAIL: the newest backup in $site is $age minutes old"
    exit 1
  fi
  echo "The newest backup in $site is $age minutes old"
  restic -r "$site" check --quiet
  ./scripts/restore-test.sh "$site"
done
echo "All checks passed: $(date '+%F %T')"
