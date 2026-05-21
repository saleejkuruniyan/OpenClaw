# OpenClaw — Operational Runbook

> **Service:** `openclaw-gateway` (systemd user service)  
> **Channel:** Telegram  
> **Updated:** 2026-05-21  

---

## Service Management

```bash
# Start
systemctl --user start openclaw-gateway

# Stop
systemctl --user stop openclaw-gateway

# Restart (most common)
systemctl --user restart openclaw-gateway

# Check status
systemctl --user status openclaw-gateway

# View live logs (follow)
journalctl --user -u openclaw-gateway -f

# View last 50 lines
journalctl --user -u openclaw-gateway -n 50 --no-pager -l
```

> ⚠️ **Never use `sudo`** with `--user` services. Drop `sudo` entirely.

---

## Quick Diagnostics

Run this block first for any issue:

```bash
echo "=== Service Status ===" && systemctl --user status openclaw-gateway --no-pager
echo "=== Last 30 Logs ===" && journalctl --user -u openclaw-gateway -n 30 --no-pager -l
echo "=== Telegram Status ===" && openclaw channels status --channel telegram
echo "=== Disk Space ===" && df -h /
echo "=== RAM ===" && free -h
```

---

## Configuration

### Main Config (secrets — lives outside repo)

```bash
# Edit OpenClaw config
nano ~/.openclaw/openclaw.json

# View formatted
cat ~/.openclaw/openclaw.json | python3 -m json.tool
```

**After any config change, restart the gateway:**
```bash
systemctl --user restart openclaw-gateway
```

### Setting up Telegram

1. Open Telegram → search `@BotFather`
2. Send `/newbot` → follow prompts → copy the **HTTP API Token**
3. Edit config:
   ```bash
   nano ~/.openclaw/openclaw.json
   ```
4. Set your real values in `env.vars`:
   ```json
   "OPENAI_API_KEY": "sk-...",
   "OPENAI_BASE_URL": "https://api.openai.com/v1",
   "OPENAI_MODEL": "gpt-4o-mini",
   "TELEGRAM_BOT_TOKEN": "123456789:ABC-xxx..."
   ```
5. Set `channels.telegram.allowFrom` to your **numeric** Telegram user ID  
   (Message `@userinfobot` on Telegram to find your ID)
6. Restart:
   ```bash
   systemctl --user restart openclaw-gateway
   ```

### Changing LLM Provider or Model

Edit `~/.openclaw/openclaw.json`:

```jsonc
{
  "env": {
    "vars": {
      "OPENAI_API_KEY": "your-new-key",
      "OPENAI_BASE_URL": "https://your-new-endpoint/v1",
      "OPENAI_MODEL": "new-model-id"
    }
  },
  "models": {
    "providers": {
      "custom": {
        "baseUrl": "${OPENAI_BASE_URL}",
        "apiKey": "${OPENAI_API_KEY}",
        "api": "openai-responses",
        "models": [
          { "id": "new-model-id", "name": "My Model" }
        ]
      }
    }
  }
}
```

Then restart: `systemctl --user restart openclaw-gateway`

---

## Telegram Channel Management

```bash
# Check Telegram connection status
openclaw channels status --channel telegram

# List all configured channels
openclaw channels list

# Re-authenticate (if token changed)
openclaw channels login --channel telegram
```

---

## Log Management

### Log Locations

| Source | Command |
|--------|---------|
| OpenClaw gateway | `journalctl --user -u openclaw-gateway` |
| Nginx access | `sudo tail -f /var/log/nginx/openclaw-access.log` |
| Nginx error | `sudo tail -f /var/log/nginx/openclaw-error.log` |
| Health check | `tail -f logs/health.log` |
| OpenClaw runtime | `tail -f /tmp/openclaw/openclaw-$(date +%Y-%m-%d).log` |

### Clear journald logs for openclaw

```bash
# Remove all logs for this service
journalctl --user --rotate
journalctl --user --vacuum-time=1d
```

---

## Backups

```bash
# Manual backup of ~/.openclaw config
bash scripts/backup-config.sh

# Schedule daily at 2am via cron
crontab -e
# Add: 0 2 * * * bash /home/admin1/DevOps/OpenClaw/scripts/backup-config.sh
```

---

## Security Operations

### Rotate API Keys

1. Get new key from your LLM provider dashboard
2. Edit `~/.openclaw/openclaw.json` → update `env.vars.OPENAI_API_KEY`
3. Restart: `systemctl --user restart openclaw-gateway`
4. Verify in logs: `journalctl --user -u openclaw-gateway -n 20 --no-pager`
5. Revoke the old key in your provider dashboard

### Firewall Rules

```bash
# View current rules
sudo ufw status verbose

# Allow Nginx HTTP (if not already)
sudo ufw allow 80/tcp

# Block a specific IP
sudo ufw deny from 1.2.3.4
```

---

## System Maintenance

### Update OpenClaw

```bash
# Check current version
openclaw --version

# Update to latest
npm update -g openclaw

# Restart after update
systemctl --user restart openclaw-gateway

# Verify
openclaw --version
journalctl --user -u openclaw-gateway -n 10 --no-pager
```

### Update Node.js

```bash
# List available LTS versions
nvm ls-remote --lts | tail -10

# Install new version
nvm install 22

# Reinstall global packages on new version
nvm reinstall-packages 20

# Update alias
nvm alias default 22
```

After changing Node.js version, update the `ExecStart` path in the systemd service:
```bash
# Find the new node path
which openclaw
# Re-run openclaw setup to regenerate the service file
openclaw setup --mode local --yes
systemctl --user daemon-reload
systemctl --user restart openclaw-gateway
```

### Disk Space

```bash
df -h /
du -sh ~/.openclaw/
du -sh /tmp/openclaw/
# Clean old runtime logs
find /tmp/openclaw/ -name "*.log" -mtime +7 -delete 2>/dev/null
```

---

## Reboot Procedure

The service is configured to start automatically at boot via systemd lingering.

**Verify after reboot:**
```bash
# Check service started automatically
systemctl --user status openclaw-gateway

# If not started
systemctl --user start openclaw-gateway

# Ensure linger is enabled (run once, as sudo)
sudo loginctl enable-linger admin1
```

---

## Monitoring Integration

The host may run `node-exporter` (Prometheus). Consider adding:

```bash
# Health-check cron (every 5 min)
crontab -e
# Add: */5 * * * * bash /home/admin1/DevOps/OpenClaw/scripts/health-check.sh

# Or via systemd timer for more robust scheduling
```

OpenClaw health URL for uptime monitoring:
```
http://127.0.0.1:18789/health
# or via Nginx:
http://<server-ip>/openclaw/health
```
