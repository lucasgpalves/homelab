COMPOSE := docker compose
# Geradores de rede e utilitários de infra (não pertencem a um app).
SCRIPTS := scripts

# Config local por máquina (gitignored). Copie de .env.example.
ifneq (,$(wildcard .env))
include .env
export
endif

ifndef HOST_STACKS_ENABLED
$(error Defina HOST_STACKS_ENABLED no .env da raiz (veja .env.example). Ordem da lista = ordem de subida.)
endif

ifeq ($(origin HOST_NETWORKS_ENABLED),undefined)
$(error Defina HOST_NETWORKS_ENABLED no .env da raiz (veja .env.example). Lista vazia é permitida.)
endif

# Ordem de HOST_STACKS_ENABLED é a ordem de boot; down usa a inversa.
STACKS := $(HOST_STACKS_ENABLED)

# Redes Docker externas neste host (idempotente: inspect || create).
NETWORKS := $(HOST_NETWORKS_ENABLED)

# Redes em que o container db se anexa (hub-and-spoke *-db-net).
DB_NETWORKS ?=

# Redes *-proxy-net em que o nginx se anexa (além de homelab-net no compose base).
PROXY_NETWORKS ?=

# Catálogo de pastas com compose.yaml (alvos avulsos: make <stack>)
ALL_STACKS := dnsmasq db nginx prometheus vaultwarden gitea zabbix grafana \
	drone semaphore nextcloud node-exporter zabbix-agent2

# Stacks que exigem <stack>/.env quando estão em HOST_STACKS_ENABLED
REQUIRES_ENV := db nginx prometheus vaultwarden gitea zabbix grafana \
	drone semaphore nextcloud zabbix-agent2

REQUIRED_ENV := $(filter $(REQUIRES_ENV),$(STACKS))

.PHONY: help networks db-networks proxy-networks up down restart ps logs check-env tls-certs show-infra $(ALL_STACKS)

help:
	@echo "Homelab — alvos disponíveis:"
	@echo "  make networks      - cria as redes Docker externas"
	@echo "  make db-networks    - $(SCRIPTS)/generate-networks-database.sh → db/compose.networks.yaml"
	@echo "  make proxy-networks - $(SCRIPTS)/generate-networks-proxy.sh → nginx/compose.networks.yaml"
	@echo "  make check-env     - verifica .env da raiz e dos stacks ativos"
	@echo "  make tls-certs     - gera CA/certificados mkcert (*.lab.home.arpa)"
	@echo "  make up            - sobe HOST_STACKS_ENABLED (ordem do .env)"
	@echo "  make down          - para os stacks ativos (ordem inversa)"
	@echo "  make restart       - down + up"
	@echo "  make ps            - lista containers"
	@echo "  make logs STACK=<nome>  - logs de um stack (ex.: zabbix)"
	@echo "  make <stack>       - sobe um stack isolado"
	@echo "  make show-infra       	- lista recursos de networks"

tls-certs:
	@bash $(SCRIPTS)/generate-certs.sh

networks:
	@if [ -z "$(NETWORKS)" ]; then \
		echo "Nenhuma rede externa $(HOST_NETWORKS_ENABLED vazio)."; \
	else \
		for net in $(NETWORKS); do \
			if docker network inspect $$net >/dev/null 2>&1; then \
				continue; \
			fi; \
			case " $(DB_NETWORKS) " in \
				*" $$net "*) echo "Criando rede interna $$net"; docker network create --internal $$net ;; \
				*)           echo "Criando rede $$net";          docker network create $$net ;; \
			esac; \
		done; \
		echo "Redes prontas: $(NETWORKS)"; \
	fi

db-networks:
	@DB_NETWORKS="$(DB_NETWORKS)" bash $(SCRIPTS)/generate-networks-database.sh

proxy-networks:
	@PROXY_NETWORKS="$(PROXY_NETWORKS)" bash $(SCRIPTS)/generate-networks-proxy.sh

check-env:
	@missing=0; \
	if [ ! -f .env ]; then \
		echo "Faltando: .env (copie de .env.example)"; \
		missing=1; \
	fi; \
	for s in $(REQUIRED_ENV); do \
		if [ ! -f $$s/.env ]; then \
			echo "Faltando: $$s/.env"; \
			missing=1; \
		fi; \
	done; \
	if echo " $(STACKS) " | grep -q " db "; then \
		if [ -z "$(DB_NETWORKS)" ]; then \
			echo "Faltando: DB_NETWORKS no .env (obrigatório com stack db)"; \
			missing=1; \
		fi; \
	fi; \
	if [ $$missing -ne 0 ]; then \
		echo "Crie os .env necessários antes de subir o ambiente."; \
		exit 1; \
	fi; \
	echo "Arquivos .env OK para stacks: $(STACKS)"

up: check-env networks
	@if echo " $(STACKS) " | grep -q " nginx "; then \
		if [ ! -f nginx/certs/homelab.pem ] || [ ! -f nginx/certs/homelab-key.pem ]; then \
			echo "Certificados TLS ausentes — gerando com mkcert..."; \
			bash $(SCRIPTS)/generate-certs.sh; \
		fi; \
	fi
	@for s in $(STACKS); do \
		if [ ! -f $$s/compose.yaml ]; then \
			echo "ERRO: stack '$$s' sem $$s/compose.yaml"; \
			exit 1; \
		fi; \
		echo ">> $$s"; \
		if [ "$$s" = "db" ]; then \
			$(MAKE) --no-print-directory db-networks; \
			$(COMPOSE) -f db/compose.yaml -f db/compose.networks.yaml --project-directory db up -d; \
		elif [ "$$s" = "nginx" ]; then \
			$(MAKE) --no-print-directory proxy-networks; \
			$(COMPOSE) -f nginx/compose.yaml -f nginx/compose.networks.yaml --project-directory nginx up -d; \
		else \
			$(COMPOSE) -f $$s/compose.yaml --project-directory $$s up -d; \
		fi; \
	done
	@echo "Ambiente iniciado $(HOST_STACKS_ENABLED)."
	@$(MAKE) --no-print-directory ps

down:
	@for s in $$(printf '%s\n' $(STACKS) | tac); do \
		echo "<< $$s"; \
		if [ "$$s" = "db" ]; then \
			if [ ! -f db/compose.networks.yaml ]; then $(MAKE) --no-print-directory db-networks; fi; \
			$(COMPOSE) -f db/compose.yaml -f db/compose.networks.yaml --project-directory db down || true; \
		elif [ "$$s" = "nginx" ]; then \
			if [ ! -f nginx/compose.networks.yaml ]; then $(MAKE) --no-print-directory proxy-networks; fi; \
			$(COMPOSE) -f nginx/compose.yaml -f nginx/compose.networks.yaml --project-directory nginx down || true; \
		else \
			$(COMPOSE) -f $$s/compose.yaml --project-directory $$s down || true; \
		fi; \
	done

restart: down up

ps:
	@docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}'

logs:
ifndef STACK
	@echo "Uso: make logs STACK=<nome>   (ex.: make logs STACK=zabbix)"
	@exit 1
endif
ifeq ($(STACK),db)
	@$(COMPOSE) -f db/compose.yaml -f db/compose.networks.yaml --project-directory db logs -f --tail=100
else ifeq ($(STACK),nginx)
	@$(COMPOSE) -f nginx/compose.yaml -f nginx/compose.networks.yaml --project-directory nginx logs -f --tail=100
else
	@$(COMPOSE) -f $(STACK)/compose.yaml --project-directory $(STACK) logs -f --tail=100
endif

$(ALL_STACKS): networks
	@echo ">> $@"
	@if [ "$@" = "db" ]; then \
		$(MAKE) --no-print-directory db-networks; \
		$(COMPOSE) -f db/compose.yaml -f db/compose.networks.yaml --project-directory db up -d; \
	elif [ "$@" = "nginx" ]; then \
		$(MAKE) --no-print-directory proxy-networks; \
		$(COMPOSE) -f nginx/compose.yaml -f nginx/compose.networks.yaml --project-directory nginx up -d; \
	else \
		$(COMPOSE) -f $@/compose.yaml --project-directory $@ up -d; \
	fi

show-infra:
	@echo "HOST_STACKS_ENABLED:   $(STACKS)"
	@echo "HOST_NETWORKS_ENABLED: $(NETWORKS)"
	@echo "DB_NETWORKS:           $(DB_NETWORKS)"
	@echo "PROXY_NETWORKS:        $(PROXY_NETWORKS)"