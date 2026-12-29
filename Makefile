SHELL := /bin/bash

.PHONY: help doctor up up-release deploy-release down ps logs admin-create admin-reset rotate-master-key backup restore config

COMPOSE := docker compose
BACKUP_DIR ?= ./backup

help: ## Show this help
	@grep -E '^[a-zA-Z0-9_-]+:.*## ' $(MAKEFILE_LIST) | sed 's/:.*## /\t/' | sort

doctor: ## Check .env and this host before starting, and say what's wrong (changes nothing)
	@./doctor.sh

config: ## Check docker-compose.yml and .env, starting nothing
	$(COMPOSE) config -q

up: ## Build the hub from ../veirahub and start it
	$(COMPOSE) build veirahub
	$(COMPOSE) up -d

up-release: ## Start the image GitHub publishes for IMAGE_TAG, building nothing
	$(COMPOSE) pull
	$(COMPOSE) up -d --no-build

deploy-release: ## Move to the image of IMAGE_TAG, recreating only the hub; backs up first (SKIP_BACKUP=1 to skip)
	@# The new version upgrades the database when it starts: a dump taken
	@# just before is the way back.
	@[ -n "$(SKIP_BACKUP)" ] || $(MAKE) --no-print-directory -f $(firstword $(MAKEFILE_LIST)) backup
	$(COMPOSE) pull veirahub
	$(COMPOSE) up -d --no-build --no-deps veirahub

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

rotate-master-key: ## New VEIRAHUB_MASTER_KEY: stops the hub, re-encrypts every stored secret, prints the new key for .env
	@command -v openssl >/dev/null || { echo "needs openssl"; exit 2; }
	$(COMPOSE) stop veirahub
	@key=$$(openssl rand -hex 32); \
	printf '%s\n' "$$key" | $(COMPOSE) run --rm -T --no-deps veirahub master-key rotate && \
	printf '\nNew key: %s\nPut it in .env as VEIRAHUB_MASTER_KEY now (keep the old one until a backup made with the new one exists), then start the hub again (make up-release or make up).\n' "$$key"

backup: ## Dump the database to $(BACKUP_DIR) (keep VEIRAHUB_MASTER_KEY with it)
	@# Readable by this user only (password hashes, sealed secrets), and
	@# named as a backup only once pg_dump has finished.
	@mkdir -p $(BACKUP_DIR) && chmod 700 $(BACKUP_DIR)
	@umask 077; f=$(BACKUP_DIR)/veirahub-$$(date +%Y%m%d%H%M%S).sql; \
	if $(COMPOSE) exec -T postgres pg_dump -U veirahub veirahub > "$$f.partial" && [ -s "$$f.partial" ]; then \
		mv "$$f.partial" "$$f" && echo "Backed up to $$f"; \
	else rm -f "$$f.partial"; echo "Backup failed: nothing written." >&2; exit 1; fi
	@# BACKUP_KEEP=N (make's or .env's): only the newest N dumps stay; unset keeps all.
	@keep="$(BACKUP_KEEP)"; [ -n "$$keep" ] || keep=$$(sed -n 's/^BACKUP_KEEP=//p' .env 2>/dev/null | tail -n 1 | tr -d '[:space:]"'); \
	case "$$keep" in ""|0|*[!0-9]*) ;; *) \
		ls -1 $(BACKUP_DIR)/veirahub-*.sql 2>/dev/null | sort -r | tail -n +$$((keep + 1)) | \
		while read -r old; do rm -f "$$old" && echo "Removed old backup $$old"; done ;; \
	esac

restore: ## Replace the database with a dump from make backup: make restore FILE=backup/veirahub-<timestamp>.sql
	@test -f "$(FILE)" || { echo "Usage: make restore FILE=backup/veirahub-<timestamp>.sql"; exit 1; }
	@read -r -p "This replaces veirahub's whole database with $(FILE) (the current one is dumped first). Type restore to go on: " answer; [ "$$answer" = restore ] || { echo "Not restored."; exit 1; }
	$(MAKE) backup
	$(COMPOSE) stop veirahub
	@# Dropping and making the database takes the cluster's superuser: a new
	@# install's veirahub role isn't one (postgres-init/), an older
	@# install's is and has no other.
	$(COMPOSE) exec -T postgres sh -c 'su=veirahub; psql -U "$$POSTGRES_USER" -d postgres -Atc "select 1" >/dev/null 2>&1 && su="$$POSTGRES_USER"; psql -U "$$su" -d postgres -v ON_ERROR_STOP=1 -c "DROP DATABASE IF EXISTS veirahub WITH (FORCE)" -c "CREATE DATABASE veirahub OWNER veirahub"'
	$(COMPOSE) exec -T postgres psql -U veirahub -d veirahub -v ON_ERROR_STOP=1 -q -o /dev/null < "$(FILE)"
	$(COMPOSE) start veirahub
