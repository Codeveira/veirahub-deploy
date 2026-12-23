SHELL := /bin/bash

.PHONY: help up up-release down ps logs admin-create admin-reset backup config

COMPOSE := docker compose
BACKUP_DIR ?= ./backup

help: ## Show this help
	@grep -E '^[a-zA-Z0-9_-]+:.*## ' $(MAKEFILE_LIST) | sed 's/:.*## /\t/' | sort

config: ## Check docker-compose.yml and .env, starting nothing
	$(COMPOSE) config -q

up: ## Build the hub from ../veirahub and start it
	$(COMPOSE) build veirahub
	$(COMPOSE) up -d

up-release: ## Start the image GitHub publishes for IMAGE_TAG, building nothing
	$(COMPOSE) pull
	$(COMPOSE) up -d --no-build

down: ## Stop it
	$(COMPOSE) down

ps: ## How the services are doing
	$(COMPOSE) ps

logs: ## Follow the logs
	$(COMPOSE) logs -f --tail=200

admin-create: ## Create the emergency admin: make admin-create USERNAME=rescue (asks for the password)
	@read -s -p "Password (12+ characters): " pw; echo; printf '%s' "$$pw" | $(COMPOSE) exec -T veirahub /veirahub admin create -username "$(USERNAME)"

admin-reset: ## New password and authenticator for the emergency admin, unlocked and logged out: make admin-reset USERNAME=rescue
	@read -s -p "New password (12+ characters): " pw; echo; printf '%s' "$$pw" | $(COMPOSE) exec -T veirahub /veirahub admin reset -username "$(USERNAME)"

backup: ## Dump the database to $(BACKUP_DIR) (keep VEIRAHUB_MASTER_KEY with it)
	mkdir -p $(BACKUP_DIR)
	$(COMPOSE) exec -T postgres pg_dump -U veirahub veirahub > $(BACKUP_DIR)/veirahub-$$(date +%Y%m%d%H%M%S).sql
