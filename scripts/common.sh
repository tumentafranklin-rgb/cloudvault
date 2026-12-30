# shellcheck shell=bash disable=SC2034
# Settings shared by every script
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

set -a
source .env
set +a

SITE_A=backups/site-a
SITE_B=backups/site-b

# One line that changes if any order is lost or altered
FINGERPRINT="SELECT count(*) || ' orders, total ' || sum(amount) || ', check ' ||
  md5(string_agg(id || customer || amount || extract(epoch FROM created_at), ',' ORDER BY id))
  FROM orders"
