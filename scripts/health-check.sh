#!/bin/bash
# ==============================================================================
# OpenClaw — Health Check Script
# ==============================================================================
# Usage:        bash scripts/health-check.sh
# Cron example: */5 * * * * bash /home/admin1/DevOps/OpenClaw/scripts/health-check.sh
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_DIR="$(dirname "$SCRIPT_DIR")/logs"
LOG_FILE="$LOG_DIR/health.log"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

# Resolve the OpenClaw gateway port from the service file (default: 18789)
GATEWAY_PORT=$(systemctl --user show openclaw-gateway -p Environment 2>/dev/null \
  | grep -oP 'OPENCLAW_GATEWAY_PORT=\K[0-9]+' || echo "18789")

mkdir -p "$LOG_DIR"

# --- Check 1: systemd service active ------------------------------------------
if ! systemctl --user is-active --quiet openclaw-gateway 2>/dev/null; then
  echo "[$TIMESTAMP] ❌ openclaw-gateway.service is NOT active — attempting restart..." | tee -a "$LOG_FILE"
  systemctl --user restart openclaw-gateway
  sleep 5
  if systemctl --user is-active --quiet openclaw-gateway 2>/dev/null; then
    echo "[$TIMESTAMP] ✅ Restarted successfully." | tee -a "$LOG_FILE"
  else
    echo "[$TIMESTAMP] ❌ Restart failed. Check: journalctl --user -u openclaw-gateway -n 20" | tee -a "$LOG_FILE"
    exit 1
  fi
fi

# --- Check 2: HTTP health endpoint --------------------------------------------
HTTP_STATUS=$(curl -sf -o /dev/null -w "%{http_code}" \
  --max-time 5 "http://127.0.0.1:${GATEWAY_PORT}/health" 2>/dev/null || echo "000")

if [ "$HTTP_STATUS" = "200" ]; then
  echo "[$TIMESTAMP] ✅ OpenClaw healthy (HTTP $HTTP_STATUS, port $GATEWAY_PORT)"
else
  echo "[$TIMESTAMP] ⚠ OpenClaw HTTP check returned $HTTP_STATUS (port $GATEWAY_PORT) — restarting..." | tee -a "$LOG_FILE"
  systemctl --user restart openclaw-gateway
  sleep 5
  HTTP_STATUS2=$(curl -sf -o /dev/null -w "%{http_code}" \
    --max-time 5 "http://127.0.0.1:${GATEWAY_PORT}/health" 2>/dev/null || echo "000")
  echo "[$TIMESTAMP] Post-restart status: HTTP $HTTP_STATUS2" | tee -a "$LOG_FILE"
fi

# --- Keep log file from growing unbounded ------------------------------------
if [ -f "$LOG_FILE" ]; then
  LOG_LINES=$(wc -l < "$LOG_FILE")
  if [ "$LOG_LINES" -gt 500 ]; then
    tail -200 "$LOG_FILE" > "$LOG_FILE.tmp" && mv "$LOG_FILE.tmp" "$LOG_FILE"
  fi
fi
