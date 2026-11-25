#!/usr/bin/env bash
# Unattended Daily PostgreSQL + Encryption Key Backup with SHA-256 Verification
# Scheduled via systemd timer (OnCalendar=*-*-* 08:30:00 UTC, Persistent=true)
set -euo pipefail
umask 077

BACKUP_DIR="/opt/backups/daily"
RETENTION_DAYS=14
TS="$(date -u +%Y%m%d_%H%M%SZ)"
mkdir -p "${BACKUP_DIR}"

N8N_DUMP="${BACKUP_DIR}/n8n_postgres_${TS}.dump"
N8N_CFG="${BACKUP_DIR}/n8n_config_${TS}.tar.gz"
MANIFEST="${BACKUP_DIR}/sha256sums_${TS}.txt"

echo "[${TS}] Starting online pg_dump (custom compressed format -Fc)..."
docker exec n8n-postgres pg_dump -U n8n -d n8n -Fc > "${N8N_DUMP}"

# Archive .env (containing N8N_ENCRYPTION_KEY) so credential rows remain decryptable on DR restore
tar -czf "${N8N_CFG}" -C /opt/n8n .env docker-compose.yml

(
  cd "${BACKUP_DIR}"
  sha256sum "$(basename "${N8N_DUMP}")" "$(basename "${N8N_CFG}")" > "$(basename "${MANIFEST}")"
  sha256sum -c "$(basename "${MANIFEST}")"
)

find "${BACKUP_DIR}" -type f -mtime +"${RETENTION_DAYS}" -delete
echo "[$(date -u +%Y%m%d_%H%M%SZ)] Backup & SHA-256 verification succeeded."
