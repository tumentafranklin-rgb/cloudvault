# CloudVault

[![ci](https://github.com/tumentafranklin-rgb/cloudvault/actions/workflows/ci.yml/badge.svg)](https://github.com/tumentafranklin-rgb/cloudvault/actions/workflows/ci.yml)

Encrypted database backups that are restored and checked automatically.
The idea: **a backup doesn't count until you've restored it.**

This is a personal project. All orders and customers are made up.

## How it works

```mermaid
flowchart LR
    DB[(PostgreSQL)] -->|every 15 minutes| A[Encrypted copy A]
    A --> B[Encrypted copy B]
    A --> T[Hourly restore test]
    B --> T
    T -->|compare every order| DB
    T -->|failure| X[Alert]
```

- **Backup:** the data goes straight into an encrypted restic repository, so no readable copy is saved on disk.
- **Check:** every hour, both copies are checked for age and damage, then restored into a temporary database with no network.
- **Compare:** a fingerprint of every order must match the live database.
- **Alert:** a failed backup or check is written to `alerts.log`, and can be sent to a chat webhook.
- **Clean up:** keeps the last 8 backups, plus hourly ones for 24 hours and daily ones for 7 days.

## Recovery results

I deleted the orders table on purpose and restored it from copy B.

| | Goal | Result |
|---|---|---|
| Time to recover (RTO) | 10 minutes | 0.7 seconds for the restore command |
| Data lost (RPO) | 15 minutes | 1 order, placed after the last backup |

The database is tiny (1,000 orders). A real one would take longer, and so would
noticing the problem and deciding what to do.

## Pipeline

Every push backs up a new database, deletes the orders, recovers them, and then
damages a backup to prove the check catches it. It also lints the scripts, and
validates and scans the Terraform.

## AWS design

`infra/` describes the same idea with AWS Backup: a second region, a vault lock
that stops early deletion, and a weekly restore test. It is validated and
scanned, but **not deployed**.

## Run it

You need Docker, restic 0.17 or newer, and Python 3.11 or newer.

```bash
key=$(openssl rand -hex 32)
(umask 077; printf 'DB_PASSWORD=%s\nRESTIC_PASSWORD=%s\nRESTIC_FROM_PASSWORD=%s\n' \
  "$(openssl rand -hex 24)" "$key" "$key" > .env)
docker compose up -d --wait
./scripts/backup.sh
./scripts/check.sh
```

Keep a copy of the restic password somewhere safe. Without it, the backups
cannot be opened. The schedules are in `systemd/` and expect the project in
`~/cloudvault`.

## Limits

- Both copies are on one computer, so they would not survive losing its disk.
- The schedule runs only while the user is logged in, unless lingering is turned on.
- Without a webhook, alerts stay on the same computer.
- The restore test compares orders by number, so it expects old orders not to change.

I built this with help from an AI assistant, and ran and tested each step myself.
