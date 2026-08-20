# Локальные команды. В CI выполняются те же самые scripts/*.sh — Makefile
# лишь короткая запись, чтобы не набирать пути руками.
#
#   make validate ENV=dev
#   make plan ENV=stage
#   make local-up && make plan ENV=dev BACKEND=local
#
ENV ?= dev
BACKEND ?= cloud

COMPOSE := docker compose -f local-dev/docker-compose.yml

ifeq ($(BACKEND),local)
export TF_BACKEND := local
export AWS_ACCESS_KEY_ID := minioadmin
export AWS_SECRET_ACCESS_KEY := minioadmin
endif

.PHONY: help guard fmt validate init plan apply destroy output local-up local-down local-smoke clean

help:
	@echo "Использование: make <цель> ENV=<dev|stage|prod> [BACKEND=local]"
	@echo ""
	@echo "  guard        — проверить, что состояние не локальное и секретов в репозитории нет"
	@echo "  fmt          — проверить форматирование"
	@echo "  validate     — синтаксис и типы (без облака и без секретов)"
	@echo "  init         — инициализировать backend окружения"
	@echo "  plan         — построить план и сохранить его в <env>.tfplan"
	@echo "  apply        — применить сохранённый план"
	@echo "  output       — показать выходные значения из удалённого состояния"
	@echo ""
	@echo "  local-up     — поднять MinIO для локального S3-backend'а"
	@echo "  local-smoke  — доказать, что состояние уходит в S3 и блокировка работает"
	@echo "  local-down   — остановить MinIO и удалить данные"

guard:
	./scripts/check-no-local-state.sh

fmt:
	terraform fmt -recursive -check -diff .

validate:
	./scripts/tf.sh validate $(ENV)

init:
	./scripts/tf.sh init $(ENV)

plan:
	./scripts/tf.sh plan $(ENV)

apply:
	./scripts/tf.sh apply $(ENV)

destroy:
	./scripts/tf.sh destroy $(ENV)

output:
	./scripts/tf.sh output $(ENV)

local-up:
	$(COMPOSE) up -d
	@echo "MinIO: http://127.0.0.1:9001 (minioadmin / minioadmin)"

local-down:
	$(COMPOSE) down -v

# Дымовой тест backend'а: состояние уходит в MinIO, локального файла не остаётся.
local-smoke:
	AWS_ACCESS_KEY_ID=minioadmin AWS_SECRET_ACCESS_KEY=minioadmin \
	  terraform -chdir=local-dev/smoke init -reconfigure -input=false \
	    -backend-config=../backend-smoke.hcl
	AWS_ACCESS_KEY_ID=minioadmin AWS_SECRET_ACCESS_KEY=minioadmin \
	  terraform -chdir=local-dev/smoke apply -auto-approve -input=false
	@echo "--- локальный файл состояния (ожидается пусто) ---"
	@ls local-dev/smoke/*.tfstate 2>/dev/null || echo "локального состояния нет"
	@echo "--- объекты в бакете ---"
	@AWS_ACCESS_KEY_ID=minioadmin AWS_SECRET_ACCESS_KEY=minioadmin \
	  aws --endpoint-url http://127.0.0.1:9000 s3 ls s3://future20-tfstate-dev/ --recursive

clean:
	find . -type d -name .terraform -prune -exec rm -rf {} +
	find . -type f -name '*.tfplan' -delete
