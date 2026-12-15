# Homelab

[Português](README.md) | **English**

Home lab mini-server running **Ubuntu Server 24.04** on mini-desktops (i3-8100, 8 GB RAM, 256 GB SSD), orchestrated with Docker Compose.

Goal: practice near-real infrastructure — Git, CI/CD, observability, internal DNS, and reverse proxy — without relying only on VMs. The same repo serves the **core host** and **agent** hosts (e.g. `homelab-2`).

---

## Stack

| Layer | Service | Role |
|-------|---------|------|
| DNS | dnsmasq | Resolves `*.lab.home.arpa` on the LAN |
| Proxy | Nginx | HTTP→HTTPS entrypoint (`:80` / `:443`) |
| TLS | mkcert | Local CA + `*.lab.home.arpa` certificate |
| Database | PostgreSQL 17 | Single instance; DBs from `*_DB_*` init (`gitea`, `zabbix`, `vaultwarden`, `semaphore`, `nextcloud`, …) |
| Git | Gitea | Repositories |
| CI/CD | Drone | Pipelines integrated with Gitea |
| Monitoring | Zabbix + Grafana + Prometheus | Metrics, alerts, and dashboards |
| Agents | zabbix-agent2, node-exporter | Per host (not tied to the server compose) |
| Automation | Semaphore | Ansible |
| Passwords | Vaultwarden | Admin credentials |
| Files | Nextcloud | (optional; may run on another host) |

---

## Multi-host and root `.env`

Each machine has a **local** `.env` (gitignored) that defines what runs **on that host**:

| Variable | Role |
|----------|------|
| `HOST_STACKS_ENABLED` | Folders with `compose.yaml`, in **boot order** (`make down` uses reverse order) |
| `HOST_NETWORKS_ENABLED` | External Docker networks to create (`inspect \|\| create`) |
| `DB_NETWORKS` | `*-db-net` networks attached to `db` (written to `db/compose.networks.yaml`) |
| `PROXY_NETWORKS` | `*-proxy-net` networks attached to `nginx` (written to `nginx/compose.networks.yaml`) |

See [`.env.example`](.env.example):

- **core:** DNS, db, nginx, apps, observability  
- **agent:** typically `node-exporter` + `zabbix-agent2`

```bash
cp .env.example .env
# Edit HOST_STACKS_ENABLED / networks for this host
```

---

## Docker networks (model)

| Kind | Example | Role |
|------|---------|------|
| Legacy trunk | `homelab-net` | Nginx + UIs (gradual migration away) |
| Proxy spoke | `gitea-proxy-net`, `zabbix-proxy-net`, … | Nginx ↔ one UI |
| DB spoke | `gitea-db-net`, `zabbix-db-net`, … | App ↔ Postgres (no lateral app-to-app on that net) |
| Internal | `drone-net`, `zabbix-net`, `nextcloud-net` | Stack plane (e.g. server↔runner, server↔agent/web) |

Infra scripts under `scripts/`:

- `generate-networks-database.sh` → `make db-networks`
- `generate-networks-proxy.sh` → `make proxy-networks`
- `generate-certs.sh` → `make tls-certs`

Every `external: true` network used by enabled stacks must appear in `HOST_NETWORKS_ENABLED` **before** `make up`.

---

## Quick start

```bash
sudo apt install -y make
docker compose version

cp .env.example .env
cp dnsmasq/dnsmasq.conf.example dnsmasq/dnsmasq.conf
cp dnsmasq/dnsmasq.hosts.example dnsmasq/dnsmasq.hosts
cp db/.env.db.example db/.env
cp gitea/.env.gitea.example gitea/.env
cp zabbix/.env.zabbix.example zabbix/.env
cp zabbix-agent2/.env.example zabbix-agent2/.env   # if this host runs the agent
cp grafana/.env.grafana.example grafana/.env
cp prometheus/.env.example prometheus/.env         # if using Prometheus
cp nginx/.env.nginx.example nginx/.env
cp drone/.env.drone.example drone/.env
cp semaphore/.env.semaphore.example semaphore/.env
cp vaultwarden/.env.vaultwarden.example vaultwarden/.env
# nextcloud/.env.example — if Nextcloud runs on this host

# Set LAN IP, HOST_* / DB_* / PROXY_*, passwords

make networks
make up
```

Useful commands: `make help`, `make ps`, `make logs STACK=gitea`, `make tls-certs`, `make db-networks`, `make proxy-networks`, `make down`.

Full guide: **[docs/operations-guide.md](docs/operations-guide.md)** · [Português](docs/guia-operacao.md)

---

## Layout

```text
homelab/
├── Makefile
├── .env.example          # HOST_STACKS / NETWORKS / DB_NETWORKS / PROXY_NETWORKS
├── scripts/              # Network generators + TLS (infra)
├── docs/
├── db/                   # Postgres + init (loop over *_DB_USER / PASSWD / NAME)
├── dnsmasq/
├── nginx/                # Proxy + conf.d; generated compose.networks.yaml
├── prometheus/
├── node-exporter/        # Per host (network_mode: host)
├── gitea/
├── drone/
├── zabbix/               # server + web
├── zabbix-agent2/        # Separate from server
├── grafana/
├── semaphore/
├── vaultwarden/
└── nextcloud/            # Optional / other host
```

Local files (gitignored): root and per-stack `.env`, `dnsmasq.conf`, `dnsmasq.hosts`, `nginx/certs/`, `db/compose.networks.yaml`, `nginx/compose.networks.yaml`.

---

## Repository security

- **Do not** commit `.env` files, certificates (`.pem`), or real IPs/passwords
- Keep only `*.example` files with placeholders
- After TLS, import `nginx/certs/rootCA.pem` on clients only; keep the CA key on the server

---

## Lessons learned (short)

- **Zabbix + MySQL** was unstable; **PostgreSQL** is the supported path.
- Agent on the same Docker host as the server: `ZBX_SERVER_HOST=zabbix-server` (LAN IP alone causes *connection reset* on passive checks).
- **dnsmasq** with `network_mode: host` should listen only on the LAN IP (avoid `systemd-resolved` clash).
- On Windows/Chrome, `DNS_PROBE_FINISHED_NXDOMAIN` is usually the wrong NIC DNS or DoH.
- **Let’s Encrypt** does not issue for `.local`; mkcert covers the padlock on a home LAN.

---

## License / usage

Personal lab project. Change IPs, passwords, and domains before any shared use.
