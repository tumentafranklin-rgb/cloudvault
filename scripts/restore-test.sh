#!/usr/bin/env bash
# Restore the newest backup into an empty database and compare it
source "$(dirname "$0")/common.sh"

SITE=${1:-$SITE_A}
NAME=cloudvault-restore-test
started=$(date +%s)

# --rm makes Docker clean up this temporary database when it stops.
# It has no network, so it can never touch the real one
docker run -d --rm --name "$NAME" --network none \
  -e POSTGRES_USER=shop -e POSTGRES_DB=shop \
  -e POSTGRES_PASSWORD="$(openssl rand -hex 16)" postgres:17 >/dev/null
trap 'docker stop "$NAME" >/dev/null' EXIT

for _ in $(seq 60); do
  docker exec "$NAME" pg_isready -q -h localhost -U shop -d shop && break
  sleep 1
done

restic -r "$SITE" dump latest shop.dump |
  docker exec -i "$NAME" pg_restore -U shop -d shop --exit-on-error

# New orders may arrive after the backup, so compare only up to its last order
last=$(docker exec "$NAME" psql -U shop -d shop -tAc "SELECT coalesce(max(id), 0) FROM orders")
restored=$(docker exec "$NAME" psql -U shop -d shop -tAc "$FINGERPRINT")
live=$(docker compose exec -T db psql -U shop -d shop -tAc "$FINGERPRINT WHERE id <= $last")

echo "Live:     $live"
echo "Restored: $restored"
echo "Time:     $(($(date +%s) - started)) seconds"

if [ "$last" -gt 0 ] && [ "$live" = "$restored" ]; then
  echo "PASS: every order came back from $SITE"
else
  echo "FAIL: the backup in $SITE is empty or does not match"
  exit 1
fi
