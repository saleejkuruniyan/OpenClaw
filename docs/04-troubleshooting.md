# OpenClaw — Troubleshooting Guide

> **Service:** `openclaw-gateway` (systemd user service)  
> **Channel:** Telegram  
> **Updated:** 2026-05-21  

---

## Quick Diagnostics

Run this first for any issue:

```bash
echo "=== Service ===" && systemctl --user status openclaw-gateway --no-pager
echo "=== Logs ===" && journalctl --user -u openclaw-gateway -n 40 --no-pager -l
echo "=== Telegram ===" && openclaw channels status --channel telegram
echo "=== Port ===" && ss -tlnp | grep 18789
echo "=== Disk ===" && df -h /
echo "=== RAM ===" && free -h
```

---

## Issue: Service Won't Start

### Symptom
`systemctl --user status openclaw-gateway` shows `failed` or `inactive`.

### Step 1 — Check the logs
```bash
journalctl --user -u openclaw-gateway -n 50 --no-pager -l
```

### Step 2 — Look for these common errors

---

**Error: `TELEGRAM_BOT_TOKEN is missing or empty`**

```
SecretRefResolutionError: Environment variable "TELEGRAM_BOT_TOKEN" is missing or empty.
```

**Fix:** The token is not set or is still the placeholder value.
```bash
nano ~/.openclaw/openclaw.json
# Set env.vars.TELEGRAM_BOT_TOKEN to your real bot token from @BotFather
systemctl --user restart openclaw-gateway
```

---

**Error: `Invalid config at ~/.openclaw/openclaw.json`**

```
models.providers.custom.models: Invalid input
models: Unrecognized key: "default"
```

**Fix:** The `models` block has an incorrect schema. Follow this exact structure:
```jsonc
"models": {
  "providers": {
    "custom": {
      "baseUrl": "${OPENAI_BASE_URL}",
      "apiKey": "${OPENAI_API_KEY}",
      "api": "openai-responses",
      "models": [
        { "id": "your-model-id", "name": "Your Model Name" }
      ]
    }
  }
}
```
- `models` is an **array of objects** with `id` and `name` — not an array of strings
- There is **no** `"default"` key at the top level of `models`

Run `openclaw doctor --fix` to auto-repair, then restart.

---

**Error: `Start request repeated too quickly`**

The service hit its restart limit (5 restarts in 60s) because the config is broken.

**Fix:** Fix the config error first, then:
```bash
# Reset the failure counter
systemctl --user reset-failed openclaw-gateway
# Now restart
systemctl --user restart openclaw-gateway
```

---

**Error: `openclaw gateway --port` not found / binary not found**

The service file points to an old Node.js binary path.

**Fix:** Re-run the OpenClaw setup to regenerate the service file with the current binary path:
```bash
openclaw setup --mode local --yes
systemctl --user daemon-reload
systemctl --user restart openclaw-gateway
```

---

## Issue: Telegram Bot Not Responding

### Symptom
Service is running, but messages to the bot get no reply.

### Diagnosis
```bash
openclaw channels status --channel telegram
journalctl --user -u openclaw-gateway -n 30 --no-pager -l | grep -i telegram
```

### Common causes

---

**Warning: `allowFrom entry ... expects numeric Telegram sender user IDs`**

```
Invalid allowFrom entry: "@username" — allowFrom/groupAllowFrom authorization expects numeric Telegram sender user IDs only.
```

**Fix:** Use your **numeric** Telegram user ID, not your username.
- Message `@userinfobot` on Telegram — it replies with your numeric ID
- Update `~/.openclaw/openclaw.json`:
  ```json
  "allowFrom": ["88116442"]
  ```
- Restart: `systemctl --user restart openclaw-gateway`

---

**Bot token invalid**

If the logs show `Unauthorized` from the Telegram API, the bot token is wrong.

**Fix:**
```bash
# Verify the token works
curl "https://api.telegram.org/bot<YOUR_TOKEN>/getMe"
# Should return {"ok":true,"result":{...}}
```
If it fails, get a new token from `@BotFather` → `/mybot` → `API Token`.

---

**User not in `allowFrom`**

If you can see the bot online but messages get silently ignored, your user ID is not in the allowed list.

**Fix:**
```bash
nano ~/.openclaw/openclaw.json
# Add your numeric ID to channels.telegram.allowFrom
systemctl --user restart openclaw-gateway
```

---

## Issue: LLM API Errors

### Symptom
Bot responds with "I encountered an error" or similar.

### Diagnosis
```bash
journalctl --user -u openclaw-gateway -n 30 --no-pager -l | grep -iE "error|api|401|429|quota"
```

### Common errors

| Error | Cause | Fix |
|-------|-------|-----|
| `401 Incorrect API key` | Wrong API key | Update `OPENAI_API_KEY` in `openclaw.json` |
| `401 Incorrect API key` with LiteLLM | Key rejected by your proxy | Verify key is correct for your LiteLLM endpoint |
| `429 Too Many Requests` | Rate limit | Wait or upgrade API tier |
| `insufficient_quota` | Quota exhausted | Add credits to account |
| `Connection refused` / `ECONNREFUSED` | Custom URL is wrong | Check `OPENAI_BASE_URL` is reachable |
| `Connection timeout` | Network issue | `curl -v ${OPENAI_BASE_URL}/models` to test |

---

## Issue: `sudo systemctl --user` Fails

### Symptom
```
Failed to connect to bus: No medium found
```

### Cause
`sudo` runs as root, which has a **different** user bus than your user session. You cannot `sudo` into a user service.

### Fix
Drop `sudo` entirely:
```bash
# ❌ Wrong
sudo systemctl --user restart openclaw-gateway

# ✅ Correct
systemctl --user restart openclaw-gateway
```

---

## Issue: Service Not Starting at Boot

### Symptom
After a reboot, `systemctl --user status openclaw-gateway` shows the service is not running.

### Cause
Systemd user instances only start when a user is logged in, unless **lingering** is enabled.

### Fix
```bash
sudo loginctl enable-linger $(whoami)
# Verify
loginctl show-user $(whoami) | grep Linger
# Should output: Linger=yes
```

---

## Issue: Nginx 502 Bad Gateway

### Symptom
`curl http://<server>/openclaw/health` returns `502 Bad Gateway`.

### Diagnosis
```bash
sudo nginx -t
sudo tail -20 /var/log/nginx/openclaw-error.log
ss -tlnp | grep 18789
```

### Fix

**OpenClaw not running:**
```bash
systemctl --user restart openclaw-gateway
systemctl --user status openclaw-gateway
```

**Wrong port in Nginx config:**
```bash
grep proxy_pass /etc/nginx/sites-enabled/openclaw
# Should be: proxy_pass http://127.0.0.1:18789/;
# Fix then reload:
sudo nginx -t && sudo systemctl reload nginx
```

---

## Issue: High Memory / CPU

### Diagnosis
```bash
top -bn1 | head -20
ps aux --sort=-%mem | head -10
```

### Fix
```bash
# Graceful restart (clears memory leaks)
systemctl --user restart openclaw-gateway
```

---

## Network Connectivity Tests

### Test your LLM endpoint
```bash
# Replace with your actual base URL
curl -v https://api.openai.com/v1/models \
  -H "Authorization: Bearer $OPENAI_API_KEY" | head -30
```

### Test Telegram API reachability
```bash
curl -v https://api.telegram.org/bot<YOUR_TOKEN>/getMe
```

### Test OpenClaw gateway HTTP port
```bash
curl -v http://127.0.0.1:18789/health
```

---

## Nuclear Reset

If everything is broken and you need a clean slate:

```bash
# 1. Stop the service
systemctl --user stop openclaw-gateway

# 2. Back up existing config
cp ~/.openclaw/openclaw.json ~/.openclaw/openclaw.json.bak.$(date +%Y%m%d)

# 3. Reset config from template
cp /home/admin1/DevOps/OpenClaw/config/openclaw.json.example ~/.openclaw/openclaw.json
nano ~/.openclaw/openclaw.json   # Fill in your credentials

# 4. Restart
systemctl --user restart openclaw-gateway
journalctl --user -u openclaw-gateway -n 30 --no-pager -l
```

---

## Useful Reference Commands

```bash
# OpenClaw CLI
openclaw --version
openclaw status
openclaw channels list
openclaw channels status --channel telegram
openclaw doctor --fix

# View config (formatted)
cat ~/.openclaw/openclaw.json | python3 -m json.tool

# View schema reference
openclaw config schema > /tmp/schema.json

# System service info
systemctl --user show openclaw-gateway

# Reset failed restart counter
systemctl --user reset-failed openclaw-gateway

# Linger status
loginctl show-user $(whoami) | grep Linger
```
