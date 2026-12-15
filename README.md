# Homelab

**Português** | [English](README.en.md)

Mini-servidor doméstico com **Ubuntu Server 24.04** em *mini-desktops* (i3-8100, 8 GB RAM, 256 GB SSD), orquestrado com Docker Compose.

Objetivo: praticar infraestrutura próxima de cenários reais — Git, CI/CD, observabilidade, DNS interno e proxy reverso — sem depender só de VMs. O mesmo repositório serve o **host principal (core)** e hosts **agent** (ex.: `homelab-2`).

---

## Stack

| Camada | Serviço | Função |
|--------|---------|--------|
| DNS | dnsmasq | Resolve `*.lab.home.arpa` na LAN |
| Proxy | Nginx | Entrada HTTP→HTTPS (`:80` / `:443`) |
| TLS | mkcert | CA local + certificado `*.lab.home.arpa` |
| Banco | PostgreSQL 17 | Instância única; DBs via `*_DB_*` no init (`gitea`, `zabbix`, `vaultwarden`, `semaphore`, `nextcloud`, …) |
| Git | Gitea | Repositórios |
| CI/CD | Drone | Pipelines integrados ao Gitea |
| Monitoramento | Zabbix + Grafana + Prometheus | Métricas, alertas e dashboards |
| Agentes | zabbix-agent2, node-exporter | Por host (não acoplados ao server) |
| Automação | Semaphore | Ansible |
| Senhas | Vaultwarden | Credenciais de admin |
| Arquivos | Nextcloud | (opcional; pode rodar em outro host) |

---

## Multi-host e `.env` na raiz

Cada máquina tem um `.env` **local** (gitignored) que define o que sobe **nesse** host:

| Variável | Função |
|----------|--------|
| `HOST_STACKS_ENABLED` | Pastas com `compose.yaml`, **na ordem de subida** (`make down` usa a inversa) |
| `HOST_NETWORKS_ENABLED` | Redes Docker `external` a criar (`inspect \|\| create`) |
| `DB_NETWORKS` | `*-db-net` em que o container `db` entra (gerado em `db/compose.networks.yaml`) |
| `PROXY_NETWORKS` | `*-proxy-net` em que o `nginx` entra (gerado em `nginx/compose.networks.yaml`) |

Exemplos em [`.env.example`](.env.example):

- **core:** DNS, db, nginx, apps, observabilidade  
- **agent:** tipicamente `node-exporter` + `zabbix-agent2`

```bash
cp .env.example .env
# Edite HOST_STACKS_ENABLED / redes para este host
```

---

## Redes Docker (modelo)

| Tipo | Exemplo | Papel |
|------|---------|--------|
| Tronco legado | `homelab-net` | Nginx + UIs (migração gradual para fora) |
| Spoke proxy | `gitea-proxy-net`, `zabbix-proxy-net`, … | Nginx ↔ uma UI |
| Spoke banco | `gitea-db-net`, `zabbix-db-net`, … | App ↔ Postgres (sem conversa lateral entre apps) |
| Internas | `drone-net`, `zabbix-net`, `nextcloud-net` | Plano do stack (ex.: server↔runner, server↔agent/web) |

Scripts de infra em `scripts/`:

- `generate-networks-database.sh` → `make db-networks`
- `generate-networks-proxy.sh` → `make proxy-networks`
- `generate-certs.sh` → `make tls-certs`

Toda rede `external: true` usada pelos stacks ativos deve constar em `HOST_NETWORKS_ENABLED` **antes** do `make up`.

---

## Início rápido

```bash
sudo apt install -y make
docker compose version

cp .env.example .env
cp dnsmasq/dnsmasq.conf.example dnsmasq/dnsmasq.conf
cp dnsmasq/dnsmasq.hosts.example dnsmasq/dnsmasq.hosts
cp db/.env.db.example db/.env
cp gitea/.env.gitea.example gitea/.env
cp zabbix/.env.zabbix.example zabbix/.env
cp zabbix-agent2/.env.example zabbix-agent2/.env   # se o agent subir neste host
cp grafana/.env.grafana.example grafana/.env
cp prometheus/.env.example prometheus/.env         # se usar Prometheus
cp nginx/.env.nginx.example nginx/.env
cp drone/.env.drone.example drone/.env
cp semaphore/.env.semaphore.example semaphore/.env
cp vaultwarden/.env.vaultwarden.example vaultwarden/.env
# nextcloud/.env.example — se for subir Nextcloud neste host

# Ajuste IP da LAN, HOST_* / DB_* / PROXY_*, senhas

make networks
make up
```

Comandos úteis: `make help`, `make ps`, `make logs STACK=gitea`, `make tls-certs`, `make db-networks`, `make proxy-networks`, `make down`.

Guia completo: **[docs/guia-operacao.md](docs/guia-operacao.md)** · [English](docs/operations-guide.md)

---

## Estrutura

```text
homelab/
├── Makefile
├── .env.example          # HOST_STACKS / NETWORKS / DB_NETWORKS / PROXY_NETWORKS
├── scripts/              # Geradores de rede + TLS (infra)
├── docs/
├── db/                   # Postgres + init (loop *_DB_USER / PASSWD / NAME)
├── dnsmasq/
├── nginx/                # Proxy + conf.d; compose.networks.yaml gerado
├── prometheus/
├── node-exporter/        # Por host (network_mode: host)
├── gitea/
├── drone/
├── zabbix/               # server + web
├── zabbix-agent2/        # Separado do server
├── grafana/
├── semaphore/
├── vaultwarden/
└── nextcloud/            # Opcional / outro host
```

Arquivos locais (gitignored): `.env` (raiz e por stack), `dnsmasq.conf`, `dnsmasq.hosts`, `nginx/certs/`, `db/compose.networks.yaml`, `nginx/compose.networks.yaml`.

---

## Segurança do repositório

- **Não** versionar `.env`, certificados (`.pem`) nem IPs/senhas reais
- Usar só `*.example` com placeholders
- Após TLS, importe `nginx/certs/rootCA.pem` nos clientes; a chave da CA fica no servidor

---

## Aprendizados (resumo)

- **Zabbix + MySQL** foi instável; **PostgreSQL** é o caminho suportado.
- Agent no mesmo Docker que o server: `ZBX_SERVER_HOST=zabbix-server` (IP da LAN sozinho causa *connection reset* no check passivo).
- **dnsmasq** em `network_mode: host` escuta só no IP da LAN (evita conflito com `systemd-resolved`).
- No Windows/Chrome, `DNS_PROBE_FINISHED_NXDOMAIN` quase sempre é DNS da placa errada ou DoH.
- **Let’s Encrypt** não emite para `.local`; mkcert resolve o cadeado na LAN.

---

## Licença / uso

Projeto pessoal de laboratório. Adapte IPs, senhas e domínios antes de qualquer uso compartilhado.
