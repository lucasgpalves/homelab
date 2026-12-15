# Homelab operations guide

[Português](guia-operacao.md) | **English**

Hands-on guide to bring up, maintain, and debug the environment.  
Complements `README.en.md` with day-to-day how-to.

---

## 1. Overview

```text
Client (Windows)
  DNS → Ubuntu IP (e.g. 10.1.1.10)
  Browser → https://*.lab.home.arpa
        │
        ▼
Ubuntu (core)                    Ubuntu (agent, optional)
  dnsmasq (:53, host)              node-exporter (host net)
  nginx (:80/:443)                 zabbix-agent2 (:10050)
       │
       ├─ *-proxy-net and/or homelab-net → UIs
       ├─ *-db-net → db (Postgres)
       └─ internal *-net (drone-net, zabbix-net, …)
```

The **same repository** runs on core and agent hosts. What starts on each machine comes from the **root** `.env` (gitignored).

### Root `.env` variables

| Variable | Role |
|----------|------|
| `HOST_STACKS_ENABLED` | `compose.yaml` folders on this host; **order = boot** (`down` = reverse) |
| `HOST_NETWORKS_ENABLED` | External networks to create (`inspect \|\| create`) |
| `DB_NETWORKS` | `*-db-net` attached to `db` → `db/compose.networks.yaml` |
| `PROXY_NETWORKS` | `*-proxy-net` attached to `nginx` → `nginx/compose.networks.yaml` |

See `.env.example` (core vs agent).

### Networks

| Kind | Example | Purpose |
|------|---------|---------|
| Legacy trunk | `homelab-net` | Nginx + UIs (migrate away gradually) |
| Proxy spoke | `gitea-proxy-net`, … | Nginx ↔ one UI |
| DB spoke | `gitea-db-net`, … | App ↔ Postgres |
| Internal | `drone-net`, `zabbix-net`, `nextcloud-net` | Stack plane |

**One Postgres, many databases:** `db/init/` loops over `*_DB_USER` / `*_DB_PASSWD` / `*_DB_NAME` (only on the **first** volume create).

Infra scripts: `scripts/generate-networks-*.sh`, `scripts/generate-certs.sh`.

---

## 2. Bootstrap

### Core

```bash
cd ~/projetos/homelab

cp .env.example .env
cp dnsmasq/dnsmasq.conf.example dnsmasq/dnsmasq.conf
cp dnsmasq/dnsmasq.hosts.example dnsmasq/dnsmasq.hosts
cp db/.env.db.example db/.env
cp gitea/.env.gitea.example gitea/.env
cp zabbix/.env.zabbix.example zabbix/.env
cp zabbix-agent2/.env.example zabbix-agent2/.env   # if the agent runs on core
cp grafana/.env.grafana.example grafana/.env
cp prometheus/.env.example prometheus/.env
cp nginx/.env.nginx.example nginx/.env
cp drone/.env.drone.example drone/.env
cp semaphore/.env.semaphore.example semaphore/.env
cp vaultwarden/.env.vaultwarden.example vaultwarden/.env
```

Typical edits:

1. Root `.env` — stacks and **every** `external` network used by enabled composes  
2. `dnsmasq.conf` → `listen-address=<LAN_IP>`  
3. `dnsmasq.hosts` → all lines use `<LAN_IP>`  
4. Align `db/.env` with app credentials  
5. Gitea: `GITEA_DB_HOST=db:5432` (name `db` on `gitea-db-net`)  
6. Zabbix: `ZABBIX_POSTGRES_HOST=db`  
7. Nginx: `DNS_SERVER=127.0.0.11` (Docker DNS)  
8. Vaultwarden: `VAULT_DATABASE_URL=...@db:5432/...`  
9. Drone: `DRONE_GITEA_SERVER=https://gitea.lab.home.arpa` (prefer URL, not `http://gitea:3000`)  
10. Agent on core: `ZABBIX_SERVER=zabbix-server` (name on `zabbix-net`)

```bash
make networks
make up
```

### Agent (e.g. homelab-2)

```bash
git pull
cp .env.example .env
# HOST_STACKS_ENABLED=node-exporter zabbix-agent2
# HOST_NETWORKS_ENABLED=zabbix-net
# DB_NETWORKS=   PROXY_NETWORKS=

cp zabbix-agent2/.env.example zabbix-agent2/.env
# AGENT_HOSTNAME=homelab-2
# ZABBIX_SERVER=<core_LAN_IP>   # not zabbix-server (different machine)

make networks
make up
```

In the Zabbix UI, the remote host interface is a LAN IP/DNS reachable on `:10050`, not the core’s Docker name `zabbix-agent2`.

> Postgres init runs only on the **first** data volume creation.

---

## 3. Makefile

| Command | Purpose |
|---------|---------|
| `make help` | Targets + active lists from `.env` |
| `make networks` | Create `HOST_NETWORKS_ENABLED` |
| `make db-networks` | Generate `db` attach (`scripts/…-database.sh`) |
| `make proxy-networks` | Generate `nginx` attach (`scripts/…-proxy.sh`) |
| `make check-env` | Validate root and enabled stack `.env` files |
| `make tls-certs` | mkcert CA/certs (`scripts/generate-certs.sh`) |
| `make up` / `down` / `restart` | Lifecycle from `HOST_STACKS_ENABLED` |
| `make ps` | Containers |
| `make logs STACK=zabbix` | Logs |
| `make gitea` (etc.) | Single stack |

There is no separate `up-infra` / `up-apps` anymore: the root `.env` list replaces that split.

---

## 4. DNS (dnsmasq)

### Conflict with systemd-resolved

Do not use `listen-address=0.0.0.0`. Bind only to the LAN IP:

```conf
listen-address=10.1.1.10
bind-interfaces
```

```bash
docker ps --filter name=dnsmasq
dig @10.1.1.10 gitea.lab.home.arpa +short
```

### Windows

1. **Connected** NIC: DNS = `LAN_IP`  
2. Chrome → Secure DNS (DoH) → Off  
3. `ipconfig /flushdns`  
4. `nslookup gitea.lab.home.arpa LAN_IP`

Shortcut (`hosts` file), example:

```text
10.1.1.10  gitea.lab.home.arpa
10.1.1.10  drone.lab.home.arpa
10.1.1.10  zabbix.lab.home.arpa
10.1.1.10  grafana.lab.home.arpa
10.1.1.10  prometheus.lab.home.arpa
10.1.1.10  semaphore.lab.home.arpa
10.1.1.10  vault.lab.home.arpa
10.1.1.10  cloud.lab.home.arpa
```

---

## 5. TLS (mkcert + Nginx)

```bash
make tls-certs
make nginx
# or: cd nginx && docker compose -f compose.yaml -f compose.networks.yaml up -d --force-recreate
```

| File | Use |
|------|-----|
| `nginx/certs/homelab.pem` | Site cert (`*.lab.home.arpa`) |
| `nginx/certs/homelab-key.pem` | Private key |
| `nginx/certs/rootCA.pem` | Import on Windows |
| `nginx/certs/rootCA-key.pem` | Server only |

Windows: install `rootCA.pem` under **Local Machine** → **Trusted Root Certification Authorities** → restart Chrome.

Drone with TLS: `DRONE_SERVER_PROTO=https`, `DRONE_SERVER_HOST=drone.lab.home.arpa`.

---

## 6. New service (checklist)

1. Folder + `compose.yaml` (+ `.env.example`)  
2. Networks: `*-proxy-net` (and `homelab-net` while migrating), `*-db-net` if using Postgres, `*-net` if the stack has an internal plane  
3. Postgres: `PREFIX_DB_USER` / `PASSWD` / `NAME` in `db/.env` (init on new volume) **or** manual SQL; add `*-db-net` to `DB_NETWORKS` and `HOST_NETWORKS_ENABLED`  
4. Line in `dnsmasq.hosts` (+ `.example` if documenting the pattern)  
5. `nginx/conf.d/<service>.conf`  
6. Add the stack to this host’s `HOST_STACKS_ENABLED`; when migrating the UI, add `*-proxy-net` to `PROXY_NETWORKS`  
7. `ALL_STACKS` / `REQUIRES_ENV` in the Makefile for standalone targets  
8. `make networks` and recreate nginx/db as needed  

---

## 7. Troubleshooting

| Symptom | Likely cause | Action |
|---------|--------------|--------|
| `network X declared as external, but could not be found` | Network missing from `HOST_NETWORKS_ENABLED` | Add to `.env` + `make networks` |
| `DNS_PROBE_FINISHED_NXDOMAIN` | Client not using dnsmasq / DoH | Fix NIC DNS; disable Secure DNS |
| `nslookup` timeout | dnsmasq down / wrong IP | `docker logs dnsmasq`; check `listen-address` |
| Certificate warning | CA not imported | Install `rootCA.pem` |
| App has no database | Init did not run / wrong network | `\l` in psql; check `*-db-net` |
| Zabbix *Connection reset by peer* on agent | `ZBX_SERVER_HOST` is LAN-only on same Docker host | Use `zabbix-server` (or a combined list) |
| Nginx TLS fails to start | Missing certs | `make tls-certs` |
| `drone-net not found` | Network without fixed `name:` | Set `drone-net.name: drone-net` in compose |

Debug order: **DNS → Docker networks → port/Nginx → upstream → app → TLS**.

---

## 8. Audit before GitHub

```bash
git ls-files | grep -E '\.env$' || echo OK
git ls-files | grep -E '\.pem$' || echo OK
git grep -iE 'PASSWORD=.+' $(git rev-list --all) | grep -v '<change me>' | grep -v '\${'
```

If a secret **already** landed in history, rotate it on the service and scrub Git with `git filter-repo` (or BFG) **before** a public push.
