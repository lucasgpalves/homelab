COMPOSE := docker compose

# Config local por máquina (gitignored). Copie de .env.example.
ifneq (,$(wildcard .env))
include .env
export
endif

ifndef HOST_STACKS_ENABLED
$(error Defina HOST_STACKS_ENABLED no .env da raiz (veja .env.example). Ordem da lista = ordem de subida.)
endif

# Ordem de HOST_STACKS_ENABLED é a ordem de boot; down usa a inversa.
STACKS := $(HOST_STACKS_ENABLED)

# Catálogo de pastas com compose.yaml (alvos avulsos: make <stack>)
ALL_STACKS := dnsmasq db nginx prometheus vaultwarden gitea zabbix grafana \
	drone semaphore nextcloud node-exporter zabbix-agent2

NETWORKS := homelab-net gitea-net zabbix-net vault-net semaphore-net

# Stacks que exigem <stack>/.env quando estão em HOST_STACKS_ENABLED
REQUIRES_ENV := db nginx prometheus vaultwarden gitea zabbix grafana \
	drone semaphore nextcloud zabbix-agent2

REQUIRED_ENV := $(filter $(REQUIRES_ENV),$(STACKS))

.PHONY: help networks up down restart ps logs check-env tls-certs $(ALL_STACKS)

help:
	@echo "Homelab — alvos disponíveis:"
	@echo "  make networks   - cria as redes Docker externas"
	@echo "  make check-env  - verifica .env da raiz e dos stacks ativos"
	@echo "  make tls-certs  - gera CA/certificados mkcert (*.lab.home.arpa)"
	@echo "  make up         - sobe HOST_STACKS_ENABLED (ordem do .env)"
	@echo "  make down       - para os stacks ativos (ordem inversa)"
	@echo "  make restart    - down + up"
	@echo "  make ps         - lista containers"
	@echo "  make logs STACK=<nome>  - logs de um stack (ex.: zabbix)"
	@echo "  make <stack>    - sobe um stack isolado"
	@echo ""
	@echo "HOST_STACKS_ENABLED: $(STACKS)"

tls-certs:
	@bash nginx/generate-certs.sh

networks:
	@for net in $(NETWORKS); do \
		docker network inspect $$net >/dev/null 2>&1 \
			|| (echo "Criando rede $$net" && docker network create $$net); \
	done
	@echo "Redes prontas: $(NETWORKS)"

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
	if [ $$missing -ne 0 ]; then \
		echo "Crie os .env necessários antes de subir o ambiente."; \
		exit 1; \
	fi; \
	echo "Arquivos .env OK para stacks: $(STACKS)"

up: check-env networks
	@if echo " $(STACKS) " | grep -q " nginx "; then \
		if [ ! -f nginx/certs/homelab.pem ] || [ ! -f nginx/certs/homelab-key.pem ]; then \
			echo "Certificados TLS ausentes — gerando com mkcert..."; \
			bash nginx/generate-certs.sh; \
		fi; \
	fi
	@for s in $(STACKS); do \
		if [ ! -f $$s/compose.yaml ]; then \
			echo "ERRO: stack '$$s' sem $$s/compose.yaml"; \
			exit 1; \
		fi; \
		echo ">> $$s"; \
		$(COMPOSE) -f $$s/compose.yaml --project-directory $$s up -d; \
	done
	@echo "Ambiente iniciado (HOST_STACKS_ENABLED)."
	@$(MAKE) --no-print-directory ps

down:
	@for s in $$(printf '%s\n' $(STACKS) | tac); do \
		echo "<< $$s"; \
		$(COMPOSE) -f $$s/compose.yaml --project-directory $$s down || true; \
	done

restart: down up

ps:
	@docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}'

logs:
ifndef STACK
	@echo "Uso: make logs STACK=<nome>   (ex.: make logs STACK=zabbix)"
	@exit 1
endif
	@$(COMPOSE) -f $(STACK)/compose.yaml --project-directory $(STACK) logs -f --tail=100

$(ALL_STACKS): networks
	@$(COMPOSE) -f $@/compose.yaml --project-directory $@ up -d
