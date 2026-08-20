#!/usr/bin/env bash
#
# tf.sh — единая точка входа для Terraform: и локально, и в CI.
#
# Зачем скрипт, а не голые команды в пайплайне:
#   * невозможно применить конфигурацию одного окружения с backend'ом другого —
#     окружение выбирается один раз и определяет и -backend-config, и -var-file;
#   * отсутствие обязательной переменной окружения обнаруживается сразу,
#     а не на середине apply;
#   * одинаковое поведение локально и в CI: воспроизвести падение пайплайна
#     можно одной командой на своей машине;
#   * ни одно секретное значение не печатается — только имена переменных.
#
# Использование:
#   scripts/tf.sh <команда> <окружение> [дополнительные аргументы terraform]
#
#   команды:    init | validate | plan | apply | destroy | output | show | fmt
#   окружения:  dev | stage | prod
#
# Переменные окружения:
#   AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY  — доступ к бакету состояния (backend)
#   YC_TOKEN  или  YC_SERVICE_ACCOUNT_KEY_FILE — доступ к API Yandex Cloud (провайдер)
#   TF_VAR_cloud_id, TF_VAR_folder_id,
#   TF_VAR_subnet_ids, TF_VAR_ssh_public_key   — привязка к конкретному облаку
#   TF_BACKEND=local                           — использовать локальный MinIO
#                                                вместо Object Storage
#
set -euo pipefail

readonly VALID_COMMANDS="init validate plan apply destroy output show fmt"
readonly VALID_ENVS="dev stage prod"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly ROOT_DIR

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*" >&2; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

usage() {
  sed -n '2,30p' "${BASH_SOURCE[0]}" | sed 's/^#\{1,2\} \{0,1\}//'
  exit 1
}

# --- Разбор аргументов -------------------------------------------------------

[[ $# -ge 2 ]] || usage

COMMAND="$1"; shift
ENVIRONMENT="$1"; shift

grep -qw -- "$COMMAND" <<<"$VALID_COMMANDS" \
  || die "Неизвестная команда '$COMMAND'. Доступны: $VALID_COMMANDS"
grep -qw -- "$ENVIRONMENT" <<<"$VALID_ENVS" \
  || die "Неизвестное окружение '$ENVIRONMENT'. Доступны: $VALID_ENVS"

readonly COMMAND ENVIRONMENT
readonly ENV_DIR="${ROOT_DIR}/envs/${ENVIRONMENT}"
readonly VAR_FILE="${ENVIRONMENT}.tfvars"
readonly PLAN_FILE="${ENVIRONMENT}.tfplan"

[[ -d "$ENV_DIR" ]] || die "Каталог окружения не найден: $ENV_DIR"

# Backend: облачный по умолчанию, локальный MinIO — по явному запросу.
if [[ "${TF_BACKEND:-}" == "local" ]]; then
  BACKEND_CONFIG="${ROOT_DIR}/local-dev/backend-${ENVIRONMENT}.hcl"
  warn "TF_BACKEND=local — состояние уйдёт в локальный MinIO, не в Object Storage"
else
  BACKEND_CONFIG="${ENV_DIR}/backend.hcl"
fi
readonly BACKEND_CONFIG

[[ -f "$BACKEND_CONFIG" ]] || die "Не найден backend-config: $BACKEND_CONFIG"

# --- Проверка обязательного окружения ---------------------------------------

require_env() {
  local missing=()
  local name
  for name in "$@"; do
    [[ -n "${!name:-}" ]] || missing+=("$name")
  done
  if [[ ${#missing[@]} -gt 0 ]]; then
    die "Не заданы переменные окружения: ${missing[*]}"
  fi
}

require_backend_credentials() {
  require_env AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY
}

require_cloud_credentials() {
  if [[ -z "${YC_TOKEN:-}" && -z "${YC_SERVICE_ACCOUNT_KEY_FILE:-}" ]]; then
    die "Нужен доступ к API облака: задайте YC_TOKEN или YC_SERVICE_ACCOUNT_KEY_FILE"
  fi
  require_env TF_VAR_cloud_id TF_VAR_folder_id TF_VAR_subnet_ids TF_VAR_ssh_public_key
}

# --- Общие настройки запуска -------------------------------------------------

# Terraform не должен ничего спрашивать в неинтерактивном окружении и не должен
# советовать интерактивные действия в логах CI.
export TF_IN_AUTOMATION=1
export TF_INPUT=0

# Общий кеш провайдеров: init в изолированном TF_DATA_DIR (см. validate)
# не должен каждый раз выкачивать провайдер заново.
export TF_PLUGIN_CACHE_DIR="${TF_PLUGIN_CACHE_DIR:-${HOME}/.terraform.d/plugin-cache}"
mkdir -p "$TF_PLUGIN_CACHE_DIR"

# terraform validate не понимает -input, поэтому наборов аргументов два.
TF_ARGS=(-no-color -input=false)
TF_ARGS_NO_INPUT=(-no-color)

run() {
  log "terraform $*"
  terraform -chdir="$ENV_DIR" "$@"
}

# --- Команды -----------------------------------------------------------------

case "$COMMAND" in
  fmt)
    terraform fmt -recursive -check -diff "$ROOT_DIR"
    ;;

  validate)
    # Валидация синтаксиса не требует ни облака, ни состояния, ни секретов —
    # это первый шаг пайплайна, он выполняется даже на pull request из форка.
    #
    # TF_DATA_DIR уводит служебный каталог во временное место: иначе terraform
    # подхватил бы backend, настроенный предыдущим init, и полез бы в хранилище
    # состояния за списком workspace'ов.
    tmp_data_dir="$(mktemp -d)"
    trap 'rm -rf "$tmp_data_dir"' EXIT
    export TF_DATA_DIR="$tmp_data_dir"

    run init -backend=false "${TF_ARGS[@]}"
    run validate "${TF_ARGS_NO_INPUT[@]}"
    ;;

  init)
    require_backend_credentials
    log "backend-config: ${BACKEND_CONFIG#"$ROOT_DIR"/}"
    run init -backend-config="$BACKEND_CONFIG" -reconfigure "${TF_ARGS[@]}" "$@"
    ;;

  plan)
    require_backend_credentials
    require_cloud_credentials
    # -detailed-exitcode: 0 — изменений нет, 2 — изменения есть, 1 — ошибка.
    # Пайплайн использует это, чтобы не запускать apply впустую.
    run plan -var-file="$VAR_FILE" -out="$PLAN_FILE" -detailed-exitcode \
      -lock-timeout=5m "${TF_ARGS[@]}" "$@"
    ;;

  apply)
    require_backend_credentials
    require_cloud_credentials
    # Применяется только сохранённый план: apply выполняет ровно то,
    # что было показано на review, без повторного разрешения выражений.
    [[ -f "${ENV_DIR}/${PLAN_FILE}" ]] \
      || die "Не найден файл плана ${PLAN_FILE}. Сначала выполните: $0 plan $ENVIRONMENT"
    run apply -lock-timeout=5m "${TF_ARGS[@]}" "$@" "$PLAN_FILE"
    ;;

  destroy)
    require_backend_credentials
    require_cloud_credentials
    [[ "$ENVIRONMENT" != "prod" ]] \
      || die "destroy для prod через этот скрипт запрещён: удаление продуктива — ручная процедура с отдельным согласованием"
    run destroy -var-file="$VAR_FILE" -lock-timeout=5m "${TF_ARGS[@]}" "$@"
    ;;

  output)
    require_backend_credentials
    run output "${TF_ARGS[@]}" "$@"
    ;;

  show)
    run show "${TF_ARGS[@]}" "$@" "$PLAN_FILE"
    ;;
esac
