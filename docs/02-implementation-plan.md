# OpenClaw — Implementation Plan
## Install, Configure & Control via WhatsApp

> **Document:** Implementation Plan  
> **Host:** `nutanix-access` (10.10.55.20)  
> **Public IP:** 176.44.69.176  
> **Date:** 2026-05-20  
> **Status:** 📋 PENDING APPROVAL  

---

## Executive Summary

This plan covers the complete installation and configuration of **OpenClaw AI Agent** on the `nutanix-access` host, enabling WhatsApp-based conversational control of the AI agent. The deployment uses the native Node.js installation (v24.7.0), pm2 for process management, and Nginx as a reverse proxy. The agent will be secured behind localhost-only binding with Nginx fronting on port 80.

---

## Architecture Overview

```
WhatsApp ←─── Baileys Bridge ───→ OpenClaw Daemon (port 3000, localhost)
                                         │
                                    Nginx (port 80)
                                    reverse proxy
                                         │
                                   10.10.55.20 (ens3)
                                         │
                                    Internet (176.44.69.176)
```

**Process Stack:**
```
systemd (boot) → pm2 → openclaw-gateway (Node.js process)
                      ↓
              ~/.openclaw/config/  (YAML/JSON config)
              ~/.openclaw/sessions/ (WhatsApp auth tokens)
```

---

## Prerequisites & Assumptions

| Item                        | Required Value                    | Status       |
|-----------------------------|-----------------------------------|--------------|
| Node.js                     | ≥ v22                             | ✅ v24.7.0    |
| npm                         | ≥ v8                              | ✅ v11.5.1    |
| OS                          | Ubuntu 24.04 LTS                  | ✅ Confirmed  |
| Outbound HTTPS (443)        | To WhatsApp & LLM API servers     | ✅ Confirmed  |
| LLM API Key                 | OpenAI / Anthropic / Gemini       | ❓ User needed|
| WhatsApp dedicated number   | Secondary SIM recommended         | ❓ User needed|
| pm2 (process manager)       | Latest                            | ❌ To install |
| ufw (firewall)              | Latest                            | ❌ To install |

---

## Phase 1 — System Hardening & Preparation

### 1.1 Install ufw Firewall

```bash
sudo apt-get update
sudo apt-get install -y ufw

# Default: deny all inbound, allow all outbound
sudo ufw default deny incoming
sudo ufw default allow outgoing

# Allow SSH (critical — do this BEFORE enabling)
sudo ufw allow 22/tcp comment "SSH"

# Allow Nginx
sudo ufw allow 80/tcp comment "Nginx HTTP"
sudo ufw allow 443/tcp comment "Nginx HTTPS (future)"

# Enable firewall
sudo ufw --force enable
sudo ufw status verbose
```

> ⚠️ **Critical:** Always allow SSH before enabling ufw to avoid locking yourself out.

### 1.2 Install pm2 Process Manager

```bash
npm install -g pm2

# Configure pm2 to start on boot
pm2 startup systemd -u admin1 --hp /home/admin1
# Run the command that pm2 outputs (with sudo)

# Verify
pm2 --version
```

### 1.3 Create OpenClaw Working Directory

```bash
mkdir -p /home/admin1/DevOps/OpenClaw/{config,logs,sessions,scripts}

# Set permissions
chmod 700 /home/admin1/DevOps/OpenClaw/sessions   # sensitive auth tokens
chmod 750 /home/admin1/DevOps/OpenClaw/config
```

---

## Phase 2 — OpenClaw Installation

### 2.1 Install OpenClaw via npm

```bash
# Global install (recommended for CLI usage)
npm install -g openclaw@latest

# Verify installation
openclaw --version
```

**Alternative — Install script method:**
```bash
curl -fsSL https://openclaw.ai/install.sh | bash
```

> ⚠️ **Security note:** Review the install script contents before piping to bash.  
> Recommended: `curl -fsSL https://openclaw.ai/install.sh -o install-openclaw.sh && cat install-openclaw.sh && bash install-openclaw.sh`

### 2.2 Verify Binary Location

```bash
which openclaw
openclaw --version
```

Expected output: `/home/admin1/.nvm/versions/node/v24.7.0/bin/openclaw`

---

## Phase 3 — OpenClaw Configuration

### 3.1 Run Onboarding Wizard

```bash
openclaw onboard
```

During onboarding, you will be prompted for:

| Prompt                  | Recommended Value                          |
|-------------------------|--------------------------------------------|
| LLM Provider            | `openai` / `anthropic` / `gemini`         |
| API Key                 | Your LLM provider API key                  |
| Agent Name              | e.g. `nutanix-agent`                       |
| Working Directory       | `/home/admin1/DevOps/OpenClaw`             |
| Port                    | `3000` (localhost only)                    |

### 3.2 Core Configuration File

After onboarding, the config is created at `~/.openclaw/openclaw.json`. Edit to match:

```json
{
  "agentName": "nutanix-agent",
  "host": "127.0.0.1",
  "port": 3000,
  "logLevel": "info",
  "logDir": "/home/admin1/DevOps/OpenClaw/logs",
  "workingDir": "/home/admin1/DevOps/OpenClaw",
  "channels": {
    "whatsapp": {
      "enabled": true,
      "sessionDir": "/home/admin1/DevOps/OpenClaw/sessions",
      "groupPolicy": "allowlist",
      "allowedNumbers": []
    }
  },
  "llm": {
    "provider": "openai",
    "model": "gpt-4o",
    "apiKey": "${OPENAI_API_KEY}"
  }
}
```

> 🔐 **Security:** Never hardcode API keys in config files. Use environment variables.

### 3.3 Environment Variables File

Create `/home/admin1/DevOps/OpenClaw/config/.env`:

```bash
# LLM Provider (choose one)
OPENAI_API_KEY=sk-your-api-key-here
# ANTHROPIC_API_KEY=sk-ant-your-key-here
# GOOGLE_API_KEY=your-gemini-key-here

# OpenClaw Settings
OPENCLAW_PORT=3000
OPENCLAW_HOST=127.0.0.1
OPENCLAW_LOG_LEVEL=info
NODE_ENV=production
```

Set strict permissions:
```bash
chmod 600 /home/admin1/DevOps/OpenClaw/config/.env
```

---

## Phase 4 — WhatsApp Integration

### 4.1 Add WhatsApp Channel

```bash
openclaw channels add --channel whatsapp
```

### 4.2 Authenticate WhatsApp (QR Scan)

```bash
openclaw channels login --channel whatsapp
```

A QR code will appear in the terminal. On your phone:
1. Open **WhatsApp**
2. Go to **Settings → Linked Devices → Link a Device**
3. Scan the QR code
4. Wait for confirmation ("WhatsApp connected")

> ⚠️ **Use a dedicated/secondary WhatsApp number** — not your primary personal number.  
> Auth tokens are stored in `/home/admin1/DevOps/OpenClaw/sessions/`.

### 4.3 Verify WhatsApp Channel

```bash
openclaw channels list
openclaw channels status --channel whatsapp
```

### 4.4 Configure Allowed Users (Security)

Edit `~/.openclaw/openclaw.json` to restrict who can command the agent:

```json
"channels": {
  "whatsapp": {
    "enabled": true,
    "groupPolicy": "allowlist",
    "allowedNumbers": [
      "+1234567890",
      "+0987654321"
    ]
  }
}
```

This ensures only authorised phone numbers can interact with the agent.

---

## Phase 5 — Process Management with pm2

### 5.1 Create pm2 Ecosystem File

Create `/home/admin1/DevOps/OpenClaw/ecosystem.config.js`:

```javascript
module.exports = {
  apps: [
    {
      name: 'openclaw-gateway',
      script: 'openclaw',
      args: 'start',
      cwd: '/home/admin1/DevOps/OpenClaw',
      interpreter: 'none',
      env_file: '/home/admin1/DevOps/OpenClaw/config/.env',
      log_file: '/home/admin1/DevOps/OpenClaw/logs/pm2-combined.log',
      out_file: '/home/admin1/DevOps/OpenClaw/logs/pm2-out.log',
      error_file: '/home/admin1/DevOps/OpenClaw/logs/pm2-error.log',
      log_date_format: 'YYYY-MM-DD HH:mm:ss Z',
      max_restarts: 10,
      restart_delay: 5000,
      watch: false,
      autorestart: true,
      env: {
        NODE_ENV: 'production',
        OPENCLAW_HOST: '127.0.0.1',
        OPENCLAW_PORT: '3000'
      }
    }
  ]
};
```

### 5.2 Start with pm2

```bash
cd /home/admin1/DevOps/OpenClaw
pm2 start ecosystem.config.js

# Save pm2 process list (survives reboots)
pm2 save

# Verify
pm2 status
pm2 logs openclaw-gateway --lines 50
```

---

## Phase 6 — Nginx Reverse Proxy Configuration

### 6.1 Create OpenClaw Virtual Host

Create `/etc/nginx/sites-available/openclaw`:

```nginx
# OpenClaw AI Agent — Nginx Reverse Proxy
# Host: nutanix-access (10.10.55.20)

server {
    listen 80;
    server_name openclaw.local 10.10.55.20;

    # Security headers
    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header X-XSS-Protection "1; mode=block" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;

    # OpenClaw API / Web UI
    location /openclaw/ {
        proxy_pass http://127.0.0.1:3000/;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_cache_bypass $http_upgrade;
        proxy_read_timeout 300s;
        proxy_connect_timeout 75s;
    }

    # Health check endpoint
    location /openclaw/health {
        proxy_pass http://127.0.0.1:3000/health;
        access_log off;
    }

    # Block direct access to sensitive paths
    location ~ /\.(env|openclaw|json)$ {
        deny all;
        return 404;
    }

    # Existing default location (keep existing site working)
    location / {
        root /var/www/html;
        index index.html index.htm;
        try_files $uri $uri/ =404;
    }

    access_log /var/log/nginx/openclaw-access.log;
    error_log /var/log/nginx/openclaw-error.log;
}
```

### 6.2 Enable Site

```bash
# Enable the site
sudo ln -s /etc/nginx/sites-available/openclaw /etc/nginx/sites-enabled/openclaw

# Test configuration
sudo nginx -t

# Reload Nginx
sudo systemctl reload nginx
```

---

## Phase 7 — Systemd Service (Alternative/Backup)

If pm2 is not preferred, a systemd service can be created directly:

Create `/etc/systemd/system/openclaw.service`:

```ini
[Unit]
Description=OpenClaw AI Agent Gateway
Documentation=https://openclaw.ai
After=network.target network-online.target
Wants=network-online.target
StartLimitIntervalSec=500
StartLimitBurst=5

[Service]
Type=simple
User=admin1
Group=admin1
WorkingDirectory=/home/admin1/DevOps/OpenClaw
EnvironmentFile=/home/admin1/DevOps/OpenClaw/config/.env
ExecStart=/home/admin1/.nvm/versions/node/v24.7.0/bin/openclaw start
ExecReload=/bin/kill -HUP $MAINPID
Restart=on-failure
RestartSec=10s
StandardOutput=append:/home/admin1/DevOps/OpenClaw/logs/openclaw.log
StandardError=append:/home/admin1/DevOps/OpenClaw/logs/openclaw-error.log
NoNewPrivileges=true
PrivateTmp=true

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable openclaw
sudo systemctl start openclaw
sudo systemctl status openclaw
```

---

## Phase 8 — Verification & Testing

### 8.1 Service Health Check

```bash
# pm2 status
pm2 status
pm2 logs openclaw-gateway --lines 100

# Port check
ss -tlnp | grep 3000

# Curl health check
curl -s http://127.0.0.1:3000/health | python3 -m json.tool
```

### 8.2 Nginx Verification

```bash
# Nginx config test
sudo nginx -t

# Check Nginx is serving OpenClaw
curl -s http://10.10.55.20/openclaw/health

# Check access logs
tail -f /var/log/nginx/openclaw-access.log
```

### 8.3 WhatsApp Integration Test

```bash
# Check channel status
openclaw channels status --channel whatsapp

# Send a test message from your authorised WhatsApp number
# Message the linked WhatsApp number with: "hello"
# Expected: Agent responds with a greeting
```

---

## Directory Structure (Final)

```
/home/admin1/DevOps/OpenClaw/
├── docs/
│   ├── 01-host-network-analysis.md    ← This analysis
│   ├── 02-implementation-plan.md      ← This plan
│   ├── 03-runbook.md                  ← Operational runbook
│   └── 04-troubleshooting.md          ← Troubleshooting guide
├── config/
│   ├── .env                           ← API keys (chmod 600)
│   └── openclaw.json                  ← Main config
├── logs/
│   ├── pm2-combined.log
│   ├── pm2-out.log
│   ├── pm2-error.log
│   └── openclaw.log
├── sessions/
│   └── whatsapp/                      ← WhatsApp auth tokens (chmod 700)
├── scripts/
│   ├── install.sh                     ← Installation script
│   ├── backup-sessions.sh             ← Session backup script
│   └── health-check.sh                ← Health check script
└── ecosystem.config.js               ← pm2 config
```

---

## Risk Register

| Risk                          | Likelihood | Impact | Mitigation                                |
|-------------------------------|------------|--------|-------------------------------------------|
| WhatsApp account ban          | Medium     | High   | Use dedicated secondary number            |
| LLM API key exposure          | Low        | Critical | Use env vars, chmod 600, no git commit  |
| OpenClaw process crash        | Low        | Medium | pm2 auto-restart + systemd fallback       |
| Disk space exhaustion (logs)  | Low        | Medium | Log rotation via logrotate                |
| RAM exhaustion                | Low        | Medium | Monitor with node-exporter (already present)|
| WhatsApp session expiry       | Medium     | Low    | Document re-auth procedure in runbook     |
| Unauthorised agent access     | Low        | High   | allowedNumbers allowlist in config        |

---

## Open Questions (Action Required)

Before execution, the following must be confirmed:

1. **LLM Provider:** Which AI provider and model?
   - OpenAI (GPT-4o) — requires `OPENAI_API_KEY`
   - Anthropic (Claude 3.5 Sonnet) — requires `ANTHROPIC_API_KEY`
   - Google Gemini — requires `GOOGLE_API_KEY`

2. **WhatsApp Number:** What dedicated phone number will be used for the agent?

3. **Allowed Users:** Which phone numbers are authorised to send commands?

4. **Agent Name/Persona:** What should the agent be called? (e.g. "nutanix-agent", "DevOps Bot")

5. **External Access:** Should OpenClaw be accessible externally (176.44.69.176) or internal-only (10.10.55.20)?

6. **Skills / Plugins:** Should any specific OpenClaw skills be installed? (e.g. file management, system monitoring, kubernetes integration)

7. **Port 8080:** The current 8080 → 10.10.55.28 proxy — should this be preserved or can it be changed?

---

## Execution Timeline

| Phase | Description                          | Estimated Time | Dependencies              |
|-------|--------------------------------------|----------------|---------------------------|
| 1     | System hardening (ufw, pm2)          | 15 min         | sudo access               |
| 2     | OpenClaw installation                | 10 min         | Internet access           |
| 3     | OpenClaw configuration               | 20 min         | LLM API key               |
| 4     | WhatsApp integration                 | 15 min         | Dedicated phone number    |
| 5     | pm2 process management               | 10 min         | Phase 2 & 3 complete      |
| 6     | Nginx configuration                  | 15 min         | Phase 2 complete          |
| 7     | Verification & testing               | 20 min         | All phases complete       |
| **Total** | **Complete deployment**          | **~1.5 hours** |                           |
