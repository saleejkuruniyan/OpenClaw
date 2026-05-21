# 🦞 OpenClaw — Telegram AI Agent Deployment

> **OpenClaw** is a self-hosted AI agent gateway that lets you control an LLM-powered assistant via **Telegram**. This repo contains everything needed to install, configure, and operate OpenClaw on any Linux host.

---

## 📋 Table of Contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Configuration](#configuration)
- [Architecture](#architecture)
- [Directory Structure](#directory-structure)
- [Operations](#operations)
- [Troubleshooting](#troubleshooting)
- [Documentation Index](#documentation-index)

---

## Overview

| Feature | Detail |
|---------|--------|
| **Channel** | Telegram (via Bot API) |
| **LLM Provider** | OpenAI-compatible (supports custom base URLs — works with LiteLLM, Azure, Ollama, etc.) |
| **Service Manager** | systemd user service (`openclaw-gateway`) |
| **Reverse Proxy** | Nginx (optional, for external access) |
| **Platform** | Ubuntu/Debian Linux with Node.js via nvm |

---

## Prerequisites

| Requirement | Version | Notes |
|-------------|---------|-------|
| Linux (Ubuntu/Debian) | 20.04+ | Tested on Ubuntu 22.04 |
| Node.js | v20+ | Installed via `nvm` |
| nvm | any | For Node.js version management |
| Nginx | 1.18+ | Optional, for reverse proxy |
| Telegram Bot Token | — | From `@BotFather` |
| OpenAI-compatible API Key | — | OpenAI, LiteLLM, Azure, etc. |

---

## Quick Start

### 1. Clone this repo

```bash
git clone <your-repo-url> ~/DevOps/OpenClaw
cd ~/DevOps/OpenClaw
```

### 2. Install OpenClaw

```bash
bash scripts/install.sh
```

The script will:
- Install Node.js (v20 LTS) via nvm if not present
- Install the `openclaw` npm package globally
- Install and enable the systemd user service
- Install and configure Nginx (optional)

### 3. Create your Telegram Bot

1. Open Telegram and message **`@BotFather`**
2. Send `/newbot` and follow the prompts
3. Copy the **HTTP API Token** you receive (format: `123456789:ABC-xxx...`)

### 4. Configure credentials

```bash
cp config/.env.example config/.env
nano config/.env           # Set your secrets (never commit this file!)
nano ~/.openclaw/openclaw.json  # Update bot token, allowed user IDs, model
```

See [Configuration](#configuration) below for details.

### 5. Start the gateway

```bash
systemctl --user restart openclaw-gateway
systemctl --user status openclaw-gateway
```

### 6. Test it

Open Telegram, find your bot by username, and send it a message. The AI agent will reply.

---

## Configuration

### `config/.env` — Secrets (never commit)

```bash
OPENAI_API_KEY=sk-your-key-here
OPENAI_BASE_URL=https://api.openai.com/v1    # Or your custom LiteLLM/Azure URL
OPENAI_MODEL=gpt-4o                          # Or azure/gpt-4o-mini, etc.
TELEGRAM_BOT_TOKEN=123456789:ABC-xxx...
```

### `~/.openclaw/openclaw.json` — OpenClaw config

Use `config/openclaw.json.example` as a template. Key fields:

```jsonc
{
  "env": {
    "vars": {
      "OPENAI_API_KEY": "sk-...",
      "OPENAI_BASE_URL": "https://litellm.example.com/v1",
      "OPENAI_MODEL": "azure/gpt-4o-mini",
      "TELEGRAM_BOT_TOKEN": "123456789:ABC-..."
    }
  },
  "models": {
    "providers": {
      "custom": {
        "baseUrl": "${OPENAI_BASE_URL}",
        "apiKey": "${OPENAI_API_KEY}",
        "api": "openai-responses",
        "models": [
          { "id": "azure/gpt-4o-mini", "name": "GPT-4o Mini" }
        ]
      }
    }
  },
  "channels": {
    "telegram": {
      "botToken": "${TELEGRAM_BOT_TOKEN}",
      "allowFrom": ["YOUR_NUMERIC_TELEGRAM_USER_ID"]
    }
  }
}
```

> **Finding your Telegram User ID:** Message `@userinfobot` on Telegram — it replies with your numeric user ID.

### Nginx — Reverse Proxy

The file `config/nginx-openclaw.conf` proxies port 80 to OpenClaw's local port.
OpenClaw itself binds to port **18789** (managed by the systemd service).

```bash
sudo cp config/nginx-openclaw.conf /etc/nginx/sites-available/openclaw
sudo ln -s /etc/nginx/sites-available/openclaw /etc/nginx/sites-enabled/openclaw
sudo nginx -t && sudo systemctl reload nginx
```

---

## Architecture

```
You ──Telegram──▶ Telegram Bot API
                        │
                        ▼ (long-polling)
              ┌─────────────────────┐
              │   OpenClaw Gateway  │
              │   (port 18789)      │
              │   systemd user svc  │
              └─────────┬───────────┘
                        │
                        ▼
              ┌─────────────────────┐
              │  OpenAI-compatible  │
              │  LLM API            │
              │  (custom base URL)  │
              └─────────────────────┘

Optional:
Internet ──HTTP──▶ Nginx (port 80)
                        │
                        ▼
              OpenClaw Gateway (127.0.0.1:18789)
```

**Key design decisions:**
- OpenClaw runs as a **systemd user service** (no root required)
- Telegram uses **long-polling** — no inbound port/webhook needed (firewall-friendly)
- LLM credentials are injected via `env.vars` in `openclaw.json` (referenced as `${VAR}`)
- All secrets live in `~/.openclaw/openclaw.json` which is **not** in this repo

---

## Directory Structure

```
OpenClaw/
├── README.md                   # This file
├── config/
│   ├── .env.example            # Template for secrets (copy → .env, never commit)
│   ├── nginx-openclaw.conf     # Nginx reverse-proxy config
│   └── openclaw.json.example   # Template for ~/.openclaw/openclaw.json
├── scripts/
│   ├── install.sh              # Full automated installation
│   ├── health-check.sh         # Cron health-check script
│   └── backup-config.sh        # Backup ~/.openclaw config
├── docs/
│   ├── 01-host-network-analysis.md  # Host & network analysis
│   ├── 02-implementation-plan.md    # Detailed deployment plan
│   ├── 03-runbook.md                # Day-to-day operations
│   └── 04-troubleshooting.md        # Issue diagnosis & resolution
├── logs/                       # Runtime logs (gitignored)
└── backups/                    # Config backups (gitignored)
```

---

## Operations

### Service Management

```bash
# Start / stop / restart
systemctl --user start openclaw-gateway
systemctl --user stop openclaw-gateway
systemctl --user restart openclaw-gateway

# Check status
systemctl --user status openclaw-gateway

# View live logs
journalctl --user -u openclaw-gateway -f

# View last 50 lines
journalctl --user -u openclaw-gateway -n 50 --no-pager
```

### OpenClaw CLI

```bash
# Check overall status
openclaw status

# Check Telegram channel status
openclaw channels status --channel telegram

# View current config
cat ~/.openclaw/openclaw.json | python3 -m json.tool

# Check version
openclaw --version
```

### Health Check

```bash
# Quick health check (runs against Nginx proxy)
curl http://127.0.0.1:18789/health

# Run the health-check script manually
bash scripts/health-check.sh

# Add to crontab for automatic monitoring
# crontab -e
# */5 * * * * bash /home/admin1/DevOps/OpenClaw/scripts/health-check.sh
```

### Backup Config

```bash
bash scripts/backup-config.sh
```

### Update OpenClaw

```bash
npm update -g openclaw
systemctl --user restart openclaw-gateway
openclaw --version
```

---

## Troubleshooting

See [docs/04-troubleshooting.md](docs/04-troubleshooting.md) for the full guide.

### Quick fixes

| Symptom | Command |
|---------|---------|
| Service won't start | `journalctl --user -u openclaw-gateway -n 50 --no-pager -l` |
| Telegram not responding | `openclaw channels status --channel telegram` |
| Invalid API key error | Check `OPENAI_API_KEY` in `~/.openclaw/openclaw.json` |
| Config schema error | `openclaw doctor --fix` |
| allowFrom warning | Use numeric user IDs (message `@userinfobot`) |

### Common Errors

**`TELEGRAM_BOT_TOKEN is missing or empty`**  
→ Set the token in `~/.openclaw/openclaw.json` under `env.vars.TELEGRAM_BOT_TOKEN`

**`401 Incorrect API key`**  
→ Your `OPENAI_API_KEY` is wrong or the custom `OPENAI_BASE_URL` doesn't accept it

**`models: Unrecognized key: "default"`**  
→ Do not add a `"default"` key to `models` — use the `models.providers.<name>.models` array

**`Start request repeated too quickly`**  
→ The service is in a crash-loop. Fix the config error first, then restart.

**`sudo systemctl --user` fails with "Failed to connect to bus"`**  
→ Never use `sudo` with `--user` services. Drop `sudo`: `systemctl --user restart openclaw-gateway`

---

## Documentation Index

| # | File | Description |
|---|------|-------------|
| 1 | [docs/01-host-network-analysis.md](docs/01-host-network-analysis.md) | Host & network environment analysis |
| 2 | [docs/02-implementation-plan.md](docs/02-implementation-plan.md) | Step-by-step deployment plan |
| 3 | [docs/03-runbook.md](docs/03-runbook.md) | Day-to-day operational procedures |
| 4 | [docs/04-troubleshooting.md](docs/04-troubleshooting.md) | Issue diagnosis & resolution |

---

## Security Notes

- `config/.env` contains secrets — **never commit it** (it is in `.gitignore`)
- `~/.openclaw/openclaw.json` also contains secrets — it lives outside the repo
- The `allowFrom` list in `openclaw.json` controls who can send commands to the bot
- Nginx blocks access to `.env`, `.json`, and `.git` paths
- The systemd service runs as a **user service** (not root)

---

## License

This deployment configuration is for internal use. OpenClaw itself is © its respective authors.
