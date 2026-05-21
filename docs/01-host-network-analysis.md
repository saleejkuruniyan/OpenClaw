# OpenClaw Deployment — Host & Network Analysis

> **Generated:** 2026-05-20  
> **Analyst:** Antigravity AI  
> **Target Host:** `nutanix-access`  

---

## 1. Host Overview

| Property         | Value                                      |
|------------------|--------------------------------------------|
| **Hostname**     | `nutanix-access`                           |
| **OS**           | Ubuntu 24.04.3 LTS (Noble Numbat)          |
| **Kernel**       | Linux 6.8.0-90-generic (x86_64)            |
| **Uptime**       | 112+ days (stable server)                  |
| **CPU**          | Intel Xeon Gold 6348 @ 2.60GHz — 2 vCPUs  |
| **RAM**          | 3.7 GiB total / ~1.5 GiB available        |
| **Swap**         | 3.7 GiB total / 3.4 GiB free              |
| **Root Disk**    | 48 GB LVM / 31 GB used / **15 GB free**   |
| **Boot Disk**    | 2.0 GB / 196 MB used / 1.6 GB free        |

### Disk Note
Root volume is at **69% utilisation**. OpenClaw installation (~200–400 MB) is fine within existing headroom. Monitor disk periodically.

---

## 2. Network Configuration

### 2.1 Interfaces

| Interface  | Type       | MAC Address         | IP Address        | Subnet       | State   |
|------------|------------|---------------------|-------------------|--------------|---------|
| `lo`       | Loopback   | 00:00:00:00:00:00   | 127.0.0.1/8       | —            | UP      |
| `ens3`     | Ethernet   | 50:6b:8d:f4:f9:15   | **10.10.55.20/24**| 10.10.55.0/24| UP      |
| `docker0`  | Docker Bridge | 02:42:68:7a:9f:85| 172.17.0.1/16     | 172.17.0.0/16| DOWN (no containers) |

### 2.2 Routing Table

| Destination       | Gateway         | Interface | Protocol |
|-------------------|-----------------|-----------|----------|
| Default (0.0.0.0) | 10.10.55.254    | ens3      | DHCP     |
| 10.10.55.0/24     | (direct)        | ens3      | kernel   |
| 172.17.0.0/16     | (direct)        | docker0   | kernel   |

### 2.3 Public IP
```
176.44.69.176
```
This is the host's externally reachable IP address — important for webhook-based integrations.

### 2.4 DNS
System uses `systemd-resolved` (127.0.0.53) with stub at 127.0.0.54.

---

## 3. Open Ports & Services

| Port  | Protocol | Bind Address    | Process / Notes                        |
|-------|----------|-----------------|----------------------------------------|
| 22    | TCP      | 0.0.0.0 / ::   | **SSH** — OpenSSH (admin access)       |
| 80    | TCP      | 0.0.0.0 / ::   | **Nginx** (default site + reverse proxy)|
| 8080  | TCP      | 0.0.0.0        | **Nginx** → proxies to 10.10.55.28:80  |
| 5432  | TCP      | 127.0.0.1       | **PostgreSQL 16** (local only)         |
| 6379  | TCP      | 127.0.0.1 / ::1 | **Redis** (local only, responding)     |
| 53    | TCP      | 127.0.0.53/.54  | systemd-resolved (DNS)                 |
| Various | TCP   | 127.0.0.1       | Node.js language server, agent processes|

---

## 4. Installed Software Stack

| Component       | Version / Status            | Notes                               |
|-----------------|-----------------------------|-------------------------------------|
| **Node.js**     | v24.7.0                     | ✅ Exceeds OpenClaw requirement (v22+)|
| **npm**         | 11.5.1                      | ✅ Current                           |
| **nvm**         | 0.39.7                      | ✅ Installed for Node version management|
| **Docker**      | Engine 29.1.3 / Server 27.5.1 | ✅ Running, no active containers    |
| **Nginx**       | Running                     | ✅ Active — needs OpenClaw vhost     |
| **PostgreSQL**  | 16.13                       | ✅ Running — available for OpenClaw  |
| **Redis**       | Running (responds to PING)  | ✅ Can be used for session/queue     |
| **pm2**         | NOT installed               | ⚠️ Needed for process management    |
| **OpenClaw**    | NOT installed               | ❌ Target of this deployment         |

### Docker Images Present
- `node-exporter:v1.9.1-distroless` (Prometheus monitoring)
- `nginx:latest` (from internal registry)

---

## 5. Existing Nginx Configuration

### Port 8080 (Reverse Proxy)
```nginx
server {
    listen 8080;
    location / {
        proxy_pass http://10.10.55.28:80;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }
}
```
This proxies to another host (`10.10.55.28`) on the LAN. This port is **available** for repurposing or the OpenClaw web UI can be placed on a sub-path of port 80.

### Port 80 (Default)
Serves `/var/www/html` with standard Nginx default page. This will be **reconfigured** to proxy to OpenClaw's local port.

---

## 6. Security Posture

| Item                  | Status                              | Action Required                        |
|-----------------------|-------------------------------------|----------------------------------------|
| **UFW Firewall**      | ❌ Not installed                    | Install & configure ufw                |
| **iptables**          | Present (default rules)             | Rules will be managed via ufw          |
| **SSH**               | Exposed on all interfaces (:22)     | Restrict to management VLAN or key-only|
| **PostgreSQL**        | Bound to 127.0.0.1 only             | ✅ Secure (no external exposure)        |
| **Redis**             | Bound to 127.0.0.1 only             | ✅ Secure (no external exposure)        |
| **OpenClaw API port** | (Not yet deployed)                  | Bind to 127.0.0.1, expose via Nginx    |

---

## 7. WhatsApp Bridge Requirements

OpenClaw's WhatsApp integration uses the **Baileys** library (unofficial WhatsApp Web multi-device bridge). Key considerations:

| Requirement          | Detail                                         |
|----------------------|------------------------------------------------|
| **Phone number**     | Dedicated/secondary number strongly recommended |
| **Account risk**     | Unofficial bridge — risk of WhatsApp TOS ban   |
| **QR scanning**      | One-time scan via WhatsApp Linked Devices      |
| **Session storage**  | Auth tokens stored in `~/.openclaw/` or custom path |
| **Internet access**  | Host needs outbound HTTPS (443) to WhatsApp servers |

Outbound internet connectivity confirmed via public IP check (`176.44.69.176`).

---

## 8. Summary & Readiness Assessment

| Check                        | Status | Notes                                   |
|------------------------------|--------|-----------------------------------------|
| OS compatibility             | ✅     | Ubuntu 24.04 LTS — fully supported      |
| Node.js version (≥22)        | ✅     | v24.7.0 installed                       |
| npm available                | ✅     | v11.5.1                                 |
| Docker available             | ✅     | For containerised option                |
| Nginx for reverse proxy      | ✅     | Already running                         |
| PostgreSQL (optional DB)     | ✅     | Available if needed                     |
| Redis (optional queue/cache) | ✅     | Available if needed                     |
| Disk space                   | ⚠️     | 15 GB free — sufficient, monitor        |
| RAM                          | ⚠️     | 1.5 GB available — sufficient but tight |
| pm2 process manager          | ❌     | Must install                            |
| OpenClaw                     | ❌     | Must install                            |
| Firewall (ufw)               | ❌     | Must install and configure              |
| WhatsApp dedicated number    | ❓     | User must provide                       |
| LLM API key                  | ❓     | User must provide                       |
