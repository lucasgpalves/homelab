COMPOSE := docker compose
NETWORKS := homelab-net gitea-net zabbix-net vault-net semaphore-net

INFRA := dnsmasq db nginx prometheus vaultwarden
APPS  := gitea zabbix grafana drone semaphore

REQUIRED_ENV := db gitea zabbix grafana
OPTIONAL_ENV := drone semaphore nginx vaultwarden

.PHONY: help networks up down restart ps logs check-env tls-certs \
	up-infra up-apps \
	$(INFRA) $(APPS)

help:
	@echo "Homelab — alvos disponíveis:"
	@echo "  make networks   - cria as redes Docker externas"
	@echo "  make check-env  - verifica se os .env necessários existem"
	@echo "  make tls-certs  - gera CA/certificados mkcert (*.lab.home.arpa)"
	@echo "  make up         - sobe o ambiente completo (redes + stacks)"
	@echo "  make up-infra   - sobe $(INFRA)"
	@echo "  make up-apps    - sobe $(APPS)"
	@echo "  make down       - para todos os stacks (redes preservadas)"
	@echo "  make restart    - reinicia o ambiente"
	@echo "  make ps         - lista containers"
	@echo "  make logs STACK=<nome>  - logs de um stack (ex.: zabbix)"
	@echo "  make <stack>    - sobe um stack isolado"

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
	for s in $(REQUIRED_ENV); do \
		if [ ! -f $$s/.env ]; then echo "Faltando: $$s/.env"; missing=1; fi; \
	done; \
	for s in $(OPTIONAL_ENV); do \
		if [ ! -f $$s/.env ]; then \
			echo "Aviso: $$s/.env não encontrado (copie de $$s/.env.$$s.example)"; \
		fi; \
	done; \
	if [ $$missing -ne 0 ]; then \
		echo "Crie os .env obrigatórios antes de subir o ambiente."; \
		exit 1; \
	fi; \
	echo "Arquivos .env obrigatórios OK."

up-infra: networks
	@if [ ! -f nginx/certs/homelab.pem ] || [ ! -f nginx/certs/homelab-key.pem ]; then \
		echo "Certificados TLS ausentes — gerando com mkcert..."; \
		bash nginx/generate-certs.sh; \
	fi
	@for s in $(INFRA); do \
		$(COMPOSE) -f $$s/compose.yaml --project-directory $$s up -d; \
	done


up-apps: check-env networks
	@for s in $(APPS); do \
		$(COMPOSE) -f $$s/compose.yaml --project-directory $$s up -d; \
	done

up: check-env up-infra up-apps
	@echo "Ambiente iniciado."
	@$(MAKE) --no-print-directory ps

down:
	@for stack in $$(printf '%s\n' $(APPS) | tac) $$(printf '%s\n' $(INFRA) | tac); do \
		echo "<< $$stack"; \
		$(COMPOSE) -f $$stack/compose.yaml --project-directory $$stack down || true; \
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

$(INFRA) $(APPS): networks
	@$(COMPOSE) -f $@/compose.yaml --project-directory $@ up -d

$(REQUIRED_ENV): check-env
