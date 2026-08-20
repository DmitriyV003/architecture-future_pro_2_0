# Тонкая обёртка над terraform, чтобы нельзя было случайно применить
# конфигурацию одного окружения с var-file другого.
#
#   make plan ENV=dev
#   make apply ENV=prod
#
ENV ?= dev
ENV_DIR := envs/$(ENV)
VAR_FILE := $(ENV).tfvars

VALID_ENVS := dev stage prod

.PHONY: help check fmt validate init plan apply destroy output clean

help:
	@echo "Использование: make <цель> ENV=<dev|stage|prod>"
	@echo ""
	@echo "  fmt       — привести форматирование кода к канону"
	@echo "  validate  — проверить синтаксис и типы (без обращения к облаку)"
	@echo "  init      — инициализировать окружение"
	@echo "  plan      — построить план изменений"
	@echo "  apply     — применить изменения (с подтверждением)"
	@echo "  destroy   — удалить ресурсы окружения"
	@echo "  output    — показать выходные значения"

check:
	@echo "$(VALID_ENVS)" | grep -qw "$(ENV)" || { echo "Неизвестное окружение '$(ENV)'. Допустимо: $(VALID_ENVS)"; exit 1; }

fmt:
	terraform fmt -recursive .

validate: check
	terraform -chdir=$(ENV_DIR) init -backend=false -input=false
	terraform -chdir=$(ENV_DIR) validate

init: check
	terraform -chdir=$(ENV_DIR) init -input=false

plan: check
	terraform -chdir=$(ENV_DIR) plan -var-file=$(VAR_FILE) -out=$(ENV).tfplan

apply: check
	terraform -chdir=$(ENV_DIR) apply -var-file=$(VAR_FILE)

destroy: check
	terraform -chdir=$(ENV_DIR) destroy -var-file=$(VAR_FILE)

output: check
	terraform -chdir=$(ENV_DIR) output

clean:
	find . -type d -name .terraform -prune -exec rm -rf {} +
	find . -type f -name '*.tfplan' -delete
