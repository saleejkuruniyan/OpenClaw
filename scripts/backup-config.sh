#!/bin/bash
# ==============================================================================
# OpenClaw — Config Backup Script
# ==============================================================================
# Backs up ~/.openclaw/ (the live config with secrets) to the backups/ dir.
# Keeps the last 7 backups, removes older ones automatically.
# ==============================================================================
# Usage: bash scripts/backup-config.sh
# Cron:  0 2 * * * bash /home/admin1/DevOps/OpenClaw/scripts/backup-config.sh
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$(dirname "$SCRIPT_DIR")/backups"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="$BACKUP_DIR/openclaw-config-$TIMESTAMP.tar.gz"

mkdir -p "$BACKUP_DIR"

echo "[$(date '+%Y-%m-%d %H:%M:%S')] Starting OpenClaw config backup..."

# Backup ~/.openclaw directory (contains openclaw.json with all secrets)
if tar czf "$BACKUP_FILE" -C "$HOME" .openclaw 2>/dev/null; then
  chmod 600 "$BACKUP_FILE"
  SIZE=$(du -sh "$BACKUP_FILE" | cut -f1)
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] ✅ Backup saved: $BACKUP_FILE ($SIZE)"
else
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] ❌ Backup failed!" >&2
  exit 1
fi

# Keep only the last 7 backups
cd "$BACKUP_DIR"
BACKUP_COUNT=$(ls openclaw-config-*.tar.gz 2>/dev/null | wc -l)
if [ "$BACKUP_COUNT" -gt 7 ]; then
  ls -t openclaw-config-*.tar.gz | tail -n +8 | xargs -r rm --
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] Pruned old backups. Retained: $(ls openclaw-config-*.tar.gz 2>/dev/null | wc -l)"
fi
