# Fraymus personal-OS helpers (run from this directory or: make -C docker/docker-compose/ollama <target>)
SHELL := /bin/bash
COMPOSE_FILE ?= docker-compose.yaml
HOST_COMPOSE_FILE ?= docker-compose.host-ollama.yaml

.PHONY: help up up-host down pull-model bootstrap verify install-clients \
	install-openclaw install-coding-agents install-hermes \
	enable-consolidation enable-consolidation-host seed-pages \
	export-bot-home doctor test-projection status config

help:
	@echo "Fraymus personal-OS targets:"
	@echo "  make up                 # sidecar Ollama + Hindsight"
	@echo "  make up-host            # Hindsight only (host Ollama / Metal)"
	@echo "  make pull-model         # ollama pull gpt-oss:20b into sidecar"
	@echo "  make bootstrap          # create bank fraymus (observations OFF)"
	@echo "  make verify             # retain→recall smoke"
	@echo "  make install-clients    # OpenClaw + coding-agents + Hermes"
	@echo "  make export-bot-home    # SOUL/PAGES projections → ~/.fraymus/bot-home"
	@echo "  make doctor             # personal-OS invariant checks"
	@echo "  make test-projection    # unit tests for bot-home renderer"
	@echo "  make enable-consolidation  # observations + pages (after verify)"
	@echo "  make seed-pages         # Knowledge Pages only"
	@echo "  make status / down / config"
	@echo "See PERSONAL-OS.md for product principles (Orca → Fraymus)."

up:
	docker compose -f "$(COMPOSE_FILE)" up -d

up-host:
	docker compose -f "$(HOST_COMPOSE_FILE)" up -d

down:
	docker compose -f "$(COMPOSE_FILE)" down

config:
	@python3 -c "import yaml; yaml.safe_load(open('$(COMPOSE_FILE)')); yaml.safe_load(open('$(HOST_COMPOSE_FILE)')); print('OK yaml')"
	@if command -v docker >/dev/null 2>&1; then \
		docker compose -f "$(COMPOSE_FILE)" config >/dev/null && \
		docker compose -f "$(HOST_COMPOSE_FILE)" config >/dev/null && \
		echo "OK docker compose config"; \
	else \
		echo "skip docker compose config (docker not on PATH)"; \
	fi

pull-model:
	./pull-model.sh

bootstrap:
	./bootstrap-fraymus-bank.sh

verify:
	./verify-fraymus.sh

install-clients:
	./install-clients.sh

install-openclaw:
	./install-openclaw.sh

install-coding-agents:
	./install-coding-agents.sh

install-hermes:
	./install-hermes.sh

enable-consolidation:
	./enable-consolidation.sh --update-clients

enable-consolidation-host:
	./enable-consolidation.sh --host-ollama --update-clients

seed-pages:
	./seed-knowledge-pages.sh

export-bot-home:
	./export-bot-home.sh

doctor:
	./doctor-personal-os.sh

test-projection:
	cd lib && python3 -m unittest test_bot_home_projection -v

status:
	@curl -fsS --max-time 5 "$${HINDSIGHT_API_URL:-http://localhost:8888}/health" \
		&& echo " API healthy" \
		|| (echo "API not reachable"; exit 1)
	@docker compose -f "$(COMPOSE_FILE)" ps 2>/dev/null || true
