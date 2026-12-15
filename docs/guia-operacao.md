# Guia de operação do Homelab

**Português** | [English](operations-guide.md)

Documento prático para subir, manter e depurar o ambiente.  
Complementa o `README.md` com o “como fazer” do dia a dia.

---

## 1. Visão geral

```text
Cliente (Windows)
  DNS → IP do Ubuntu (ex.: 10.1.1.10)
  Browser → https://*.lab.home.arpa
        │
        ▼
Ubuntu (core)                    Ubuntu (agent, opcional)
  dnsmasq (:53, host)              node-exporter (host net)
  nginx (:80/:443)                 zabbix-agent2 (:10050)
       │
       ├─ *-proxy-net e/ou homelab-net → UIs
       ├─ *-db-net → db (Postgres)
       └─ *-net internas (drone-net, zabbix-net, …)
```

O **mesmo repositório** roda no core e nos agents. O que sobe em cada máquina vem do `.env` da **raiz** (gitignored).

### Variáveis do `.env` (raiz)

| Variável | Função |
|----------|--------|
| `HOST_STACKS_ENABLED` | Pastas `compose.yaml` neste host; **ordem = boot** (`down` = inversa) |
| `HOST_NETWORKS_ENABLED` | Redes `external` a criar (`inspect \|\| create`) |
| `DB_NETWORKS` | `*-db-net` anexadas ao `db` → `db/compose.networks.yaml` |
| `PROXY_NETWORKS` | `*-proxy-net` anexadas ao `nginx` → `nginx/compose.networks.yaml` |

Veja `.env.example` (core vs agent).

### Redes

| Tipo | Exemplo | Papel |
|------|---------|--------|
| Tronco legado | `homelab-net` | Nginx + UIs (sair aos poucos) |
| Spoke proxy | `gitea-proxy-net`, … | Nginx ↔ uma UI |
| Spoke banco | `gitea-db-net`, … | App ↔ Postgres |
| Interna | `drone-net`, `zabbix-net`, `nextcloud-net` | Plano do stack |

**Um Postgres, vários databases:** init em `db/init/` percorre `*_DB_USER` / `*_DB_PASSWD` / `*_DB_NAME` (só na **primeira** criação do volume).

Scripts de infra: `scripts/generate-networks-*.sh`, `scripts/generate-certs.sh`.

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
cp zabbix-agent2/.env.example zabbix-agent2/.env   # se o agent rodar no core
cp grafana/.env.grafana.example grafana/.env
cp prometheus/.env.example prometheus/.env
cp nginx/.env.nginx.example nginx/.env
cp drone/.env.drone.example drone/.env
cp semaphore/.env.semaphore.example semaphore/.env
cp vaultwarden/.env.vaultwarden.example vaultwarden/.env
```

Ajustes típicos:

1. `.env` (raiz) — stacks e **todas** as redes `external` usadas pelos composes ativos  
2. `dnsmasq.conf` → `listen-address=<IP_LAN>`  
3. `dnsmasq.hosts` → linhas com `<IP_LAN>` (+ `prometheus`, `cloud`, etc. se existirem)  
4. `db/.env` alinhado com apps (`GITEA_*`, `ZABBIX_*`, …)  
5. Gitea: `GITEA_DB_HOST=db:5432` (hostname `db` na `gitea-db-net`)  
6. Zabbix: `ZABBIX_POSTGRES_HOST=db`  
7. Nginx: `DNS_SERVER=127.0.0.11` (DNS Docker)  
8. Vaultwarden: `VAULT_DATABASE_URL=...@db:5432/...`  
9. Drone: `DRONE_GITEA_SERVER=https://gitea.lab.home.arpa` (preferir URL, não `http://gitea:3000`)  
10. Agent no core: `ZABBIX_SERVER=zabbix-server` (nome na `zabbix-net`)

```bash
make networks
make up
```

### Agent (ex.: homelab-2)

```bash
git pull
cp .env.example .env
# HOST_STACKS_ENABLED=node-exporter zabbix-agent2
# HOST_NETWORKS_ENABLED=zabbix-net
# DB_NETWORKS=   PROXY_NETWORKS=

cp zabbix-agent2/.env.example zabbix-agent2/.env
# AGENT_HOSTNAME=homelab-2
# ZABBIX_SERVER=<IP_LAN_do_core>   # não zabbix-server (outra máquina)

make networks
make up
```

No Zabbix UI, interface do host remoto = IP LAN / DNS alcançável na `:10050`, não o nome Docker do agent do core.

> Init do Postgres só na **primeira** criação do volume de dados.

---

## 3. Makefile

| Comando | Função |
|---------|--------|
| `make help` | Alvos + listas ativas do `.env` |
| `make networks` | Cria `HOST_NETWORKS_ENABLED` |
| `make db-networks` | Gera attach do `db` (`scripts/…-database.sh`) |
| `make proxy-networks` | Gera attach do `nginx` (`scripts/…-proxy.sh`) |
| `make check-env` | Valida `.env` da raiz e dos stacks ativos |
| `make tls-certs` | CA/certs mkcert (`scripts/generate-certs.sh`) |
| `make up` / `down` / `restart` | Ciclo conforme `HOST_STACKS_ENABLED` |
| `make ps` | Containers |
| `make logs STACK=zabbix` | Logs |
| `make gitea` (etc.) | Stack isolado |

Não existe mais `up-infra` / `up-apps` separados: a lista do `.env` substitui isso.

---

## 4. DNS (dnsmasq)

### Conflito com systemd-resolved

Não use `listen-address=0.0.0.0`. Escute só no IP da LAN:

```conf
listen-address=10.1.1.10
bind-interfaces
```

```bash
docker ps --filter name=dnsmasq
dig @10.1.1.10 gitea.lab.home.arpa +short
```

### Windows

1. Interface **conectada**: DNS = `IP_LAN`  
2. Chrome → DNS seguro (DoH) → desativado  
3. `ipconfig /flushdns`  
4. `nslookup gitea.lab.home.arpa IP_LAN`

Atalho (`hosts`), exemplo:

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
# ou: cd nginx && docker compose -f compose.yaml -f compose.networks.yaml up -d --force-recreate
```

| Arquivo | Uso |
|---------|-----|
| `nginx/certs/homelab.pem` | Cert do site (`*.lab.home.arpa`) |
| `nginx/certs/homelab-key.pem` | Chave |
| `nginx/certs/rootCA.pem` | Importar no Windows |
| `nginx/certs/rootCA-key.pem` | Só no servidor |

Windows: `rootCA.pem` → **Autoridades de Certificação Raiz Confiáveis** (máquina local) → reiniciar o Chrome.

Drone com TLS: `DRONE_SERVER_PROTO=https`, `DRONE_SERVER_HOST=drone.lab.home.arpa`.

---

## 6. Novo serviço (checklist)

1. Pasta + `compose.yaml` (+ `.env.example`)  
2. Redes: `*-proxy-net` (e `homelab-net` enquanto migrar), `*-db-net` se usar Postgres, `*-net` se houver plano interno  
3. Postgres: trio `PREFIX_DB_USER` / `PASSWD` / `NAME` no `db/.env` (init em volume novo) **ou** SQL manual; incluir a `*-db-net` em `DB_NETWORKS` e `HOST_NETWORKS_ENABLED`  
4. Linha em `dnsmasq.hosts` (+ `.example` se for padrão)  
5. `nginx/conf.d/<servico>.conf`  
6. Incluir o stack em `HOST_STACKS_ENABLED` neste host; se for UI, acrescentar `*-proxy-net` em `PROXY_NETWORKS` quando for migrar o Nginx  
7. `ALL_STACKS` / `REQUIRES_ENV` no Makefile se for alvo avulso  
8. `make networks` e recreate nginx/db conforme o caso  

---

## 7. Troubleshooting

| Sintoma | Causa comum | Ação |
|---------|-------------|------|
| `network X declared as external, but could not be found` | Rede fora de `HOST_NETWORKS_ENABLED` | Incluir no `.env` + `make networks` |
| `DNS_PROBE_FINISHED_NXDOMAIN` | Cliente sem dnsmasq / DoH | DNS da placa; desligar DNS seguro |
| `nslookup` timeout | dnsmasq down / IP errado | `docker logs dnsmasq`; `listen-address` |
| Aviso de certificado | CA não importada | Instalar `rootCA.pem` |
| App sem banco | Init não rodou / rede | `\l` no psql; conferir `*-db-net` |
| Zabbix *Connection reset by peer* no agent | `ZBX_SERVER_HOST` só com IP LAN no mesmo Docker | Usar `zabbix-server` (ou lista composta) |
| Nginx TLS não sobe | Sem certs | `make tls-certs` |
| `drone-net not found` | Rede sem `name:` fixo | `drone-net.name: drone-net` no compose |

Ordem: **DNS → redes Docker → porta/Nginx → upstream → app → TLS**.

---

## 8. Auditoria antes do GitHub

```bash
git ls-files | grep -E '\.env$' || echo OK
git ls-files | grep -E '\.pem$' || echo OK
git grep -iE 'PASSWORD=.+' $(git rev-list --all) | grep -v '<change me>' | grep -v '\${'
```

Segredo já no histórico: rotacionar no serviço e limpar com `git filter-repo` (ou BFG) **antes** do push público.
