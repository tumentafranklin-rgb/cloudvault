#!/usr/bin/env bash
# Make an encrypted backup, copy it to a second place, then clean up old ones
source "$(dirname "$0")/common.sh"

if [ ! -f "$SITE_A/config" ]; then
  restic -r "$SITE_A" init
fi
if [ ! -f "$SITE_B/config" ]; then
  restic -r "$SITE_B" init --from-repo "$SITE_A" --copy-chunker-params
fi

# restic stops with an error if pg_dump fails, so a broken backup is not saved
restic -r "$SITE_A" backup --stdin-filename shop.dump --stdin-from-command -- \
  docker compose exec -T db pg_dump -U shop -d shop --format=custom --compress=0

restic -r "$SITE_B" copy --from-repo "$SITE_A"

# Runs only after both copies are safe, because any error above stops the script
for site in "$SITE_A" "$SITE_B"; do
  restic -r "$site" forget --keep-last 8 --keep-hourly 24 --keep-daily 7 --prune
done
echo "Backup finished: $(date '+%F %T')"
