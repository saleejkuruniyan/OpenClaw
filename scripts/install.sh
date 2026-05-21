#!/bin/bash
# ==============================================================================
# OpenClaw — Automated Installation Script
# ==============================================================================
# Usage:   bash scripts/install.sh
# Purpose: Full installation of OpenClaw on a new Ubuntu/Debian host with
#          Telegram integration and systemd user service management.
#
# What this script does:
#   1. Checks prerequisites (curl, git, nginx)
#   2. Installs nvm + Node.js if not present
#   3. Installs openclaw npm package globally
#   4. Writes the openclaw config template to ~/.openclaw/openclaw.json
#   5. Installs the systemd user service (via openclaw setup)
#   6. Installs and configures Nginx reverse proxy
#   7. Enables lingering so service starts at boot without login
# ==============================================================================

set -euo pipefail

# --- Colours ------------------------------------------------------------------
GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; BLUE='\033[0;34m'; NC='\033[0m'
log()  { echo -e "${GREEN}[✅ $(date +%H:%M:%S)]${NC} $1"; }
warn() { echo -e "${YELLOW}[⚠  $(date +%H:%M:%S)]${NC} $1"; }
err()  { echo -e "${RED}[❌ $(date +%H:%M:%S)]${NC} $1"; exit 1; }
info() { echo -e "${BLUE}[ℹ  $(date +%H:%M:%S)]${NC} $1"; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"
CONFIG_DIR="$REPO_DIR/config"
NODE_VERSION="20"          # LTS
OPENCLAW_CONFIG_DIR="$HOME/.openclaw"

echo ""
echo "══════════════════════════════════════════════════════════"
echo "  🦞 OpenClaw — Installation Script"
echo "══════════════════════════════════════════════════════════"
echo ""

# --- Step 1: Prerequisites ----------------------------------------------------
info "Step 1: Checking prerequisites..."

for pkg in curl git; do
  if ! command -v "$pkg" &>/dev/null; then
    warn "$pkg not found — installing..."
    sudo apt-get update -qq && sudo apt-get install -y "$pkg"
  fi
done
log "Prerequisites OK"

# --- Step 2: nvm + Node.js ----------------------------------------------------
info "Step 2: Checking Node.js / nvm..."

export NVM_DIR="$HOME/.nvm"

if [ ! -s "$NVM_DIR/nvm.sh" ]; then
  warn "nvm not found — installing..."
  curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.39.7/install.sh | bash
  [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
  log "nvm installed"
else
  [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
  log "nvm already installed"
fi

if ! node --version 2>/dev/null | grep -q "v${NODE_VERSION}"; then
  warn "Installing Node.js v${NODE_VERSION} LTS..."
  nvm install "$NODE_VERSION"
  nvm use "$NODE_VERSION"
  nvm alias default "$NODE_VERSION"
fi

log "Node.js: $(node --version) | npm: $(npm --version)"

# --- Step 3: Install OpenClaw -------------------------------------------------
info "Step 3: Installing OpenClaw..."

if command -v openclaw &>/dev/null; then
  CURRENT_VER=$(openclaw --version 2>/dev/null || echo "unknown")
  warn "OpenClaw already installed: $CURRENT_VER — updating..."
fi

npm install -g openclaw@latest
log "OpenClaw installed: $(openclaw --version)"

# --- Step 4: Config setup -----------------------------------------------------
info "Step 4: Setting up configuration..."

mkdir -p "$OPENCLAW_CONFIG_DIR"

if [ ! -f "$OPENCLAW_CONFIG_DIR/openclaw.json" ]; then
  cp "$CONFIG_DIR/openclaw.json.example" "$OPENCLAW_CONFIG_DIR/openclaw.json"
  chmod 600 "$OPENCLAW_CONFIG_DIR/openclaw.json"
  log "Created ~/.openclaw/openclaw.json from template"
else
  warn "~/.openclaw/openclaw.json already exists — not overwriting"
fi

echo ""
warn "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
warn " ACTION REQUIRED: Fill in your secrets"
warn "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "  Edit this file with your real API key, model, and Telegram bot token:"
echo "    nano ~/.openclaw/openclaw.json"
echo ""
echo "  Fields to update:"
echo "    env.vars.OPENAI_API_KEY     — your LLM API key"
echo "    env.vars.OPENAI_BASE_URL    — your LLM base URL"
echo "    env.vars.OPENAI_MODEL       — model id (e.g. gpt-4o-mini)"
echo "    env.vars.TELEGRAM_BOT_TOKEN — from @BotFather"
echo "    channels.telegram.allowFrom — your numeric Telegram user ID"
echo "      (message @userinfobot on Telegram to get your ID)"
echo ""
echo "  Also update models.providers.custom.models[0].id to match OPENAI_MODEL"
echo ""
read -rp "  Press ENTER after editing the config to continue, or Ctrl+C to stop..." _

# --- Step 5: systemd user service ---------------------------------------------
info "Step 5: Installing systemd user service..."

# openclaw setup installs the user-level systemd service
openclaw setup --mode local --yes 2>/dev/null || true

# Enable lingering so the service starts at boot even without a login session
if command -v loginctl &>/dev/null; then
  sudo loginctl enable-linger "$(whoami)" 2>/dev/null || warn "Could not enable linger (service may not start at boot)"
  log "Linger enabled for $(whoami)"
fi

systemctl --user daemon-reload
systemctl --user enable openclaw-gateway 2>/dev/null || true
systemctl --user restart openclaw-gateway
sleep 3

if systemctl --user is-active --quiet openclaw-gateway; then
  log "openclaw-gateway.service is running ✅"
else
  err "openclaw-gateway.service failed to start — check: journalctl --user -u openclaw-gateway -n 50 --no-pager -l"
fi

# --- Step 6: Nginx (optional) -------------------------------------------------
info "Step 6: Nginx reverse proxy (optional)..."

if command -v nginx &>/dev/null; then
  NGINX_CONF_SRC="$CONFIG_DIR/nginx-openclaw.conf"
  if [ -f "$NGINX_CONF_SRC" ]; then
    sudo cp "$NGINX_CONF_SRC" /etc/nginx/sites-available/openclaw
    if [ ! -L /etc/nginx/sites-enabled/openclaw ]; then
      sudo ln -s /etc/nginx/sites-available/openclaw /etc/nginx/sites-enabled/openclaw
    fi
    if sudo nginx -t 2>/dev/null; then
      sudo systemctl reload nginx
      log "Nginx configured and reloaded"
    else
      warn "Nginx config test failed — not reloading. Check: sudo nginx -t"
    fi
  fi
else
  warn "Nginx not installed — skipping reverse proxy setup"
  warn "Install with: sudo apt-get install -y nginx"
fi

# --- Step 7: Make scripts executable ------------------------------------------
chmod +x "$SCRIPT_DIR"/*.sh
log "Scripts made executable"

# --- Summary ------------------------------------------------------------------
echo ""
echo "══════════════════════════════════════════════════════════"
echo "  ✅ OpenClaw Installation Complete"
echo "══════════════════════════════════════════════════════════"
echo ""
echo "  Service status:"
systemctl --user status openclaw-gateway --no-pager -l 2>/dev/null | head -5
echo ""
echo "  Next steps:"
echo ""
echo "  1. Test your Telegram bot:"
echo "     Open Telegram → find your bot → send a message"
echo ""
echo "  2. View live logs:"
echo "     journalctl --user -u openclaw-gateway -f"
echo ""
echo "  3. Set up health-check cron (optional):"
echo "     crontab -e"
echo "     # Add: */5 * * * * bash $(realpath "$SCRIPT_DIR"/health-check.sh)"
echo ""
echo "  4. Back up config:"
echo "     bash scripts/backup-config.sh"
echo ""
echo "  Full docs: docs/ directory"
echo ""
