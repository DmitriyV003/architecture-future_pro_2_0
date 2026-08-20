#!/usr/bin/env bash
#
# check-no-local-state.sh — гард, который не даёт состоянию Terraform
# оказаться в репозитории или в локальном backend'е.
#
# Запускается первым шагом пайплайна и падает раньше, чем что-либо будет
# применено. Проверяет пять вещей:
#   1. в git не отслеживаются файлы состояния;
#   2. backend "local" не используется нигде, кроме bootstrap (там он неизбежен);
#   3. у каждого окружения объявлен backend "s3";
#   4. у каждого окружения есть backend.hcl с непустым bucket и key;
#   5. в закоммиченных файлах нет похожих на секреты значений.
#
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly ROOT_DIR
readonly ENVS_DIR="${ROOT_DIR}/envs"

failures=0

ok()   { printf '  \033[1;32m✓\033[0m %s\n' "$*"; }
bad()  { printf '  \033[1;31m✗\033[0m %s\n' "$*"; failures=$((failures + 1)); }
section() { printf '\n\033[1m%s\033[0m\n' "$*"; }

###############################################################################
section "1. Файлы состояния не отслеживаются git"
###############################################################################

tracked_state="$(git -C "$ROOT_DIR" ls-files -- '*.tfstate' '*.tfstate.*' '*.tfplan' 2>/dev/null || true)"
if [[ -n "$tracked_state" ]]; then
  bad "в индексе git найдены файлы состояния или планов:"
  printf '      %s\n' $tracked_state
else
  ok "в git нет ни *.tfstate, ни *.tfplan"
fi

###############################################################################
section "2. backend \"local\" используется только в bootstrap"
###############################################################################

local_backends="$(grep -rl --include='*.tf' 'backend[[:space:]]*"local"' "$ROOT_DIR" 2>/dev/null || true)"
unexpected=""
for file in $local_backends; do
  case "$file" in
    "${ROOT_DIR}/bootstrap/"*) ;;                 # ожидаемо: bootstrap создаёт сам бакет
    *) unexpected="${unexpected} ${file}" ;;
  esac
done

if [[ -n "${unexpected// /}" ]]; then
  bad "локальный backend вне bootstrap:"
  printf '      %s\n' $unexpected
else
  ok "локальный backend объявлен только в bootstrap/"
fi

###############################################################################
section "3-4. Каждое окружение использует S3-совместимый backend"
###############################################################################

for env_dir in "$ENVS_DIR"/*/; do
  env_name="$(basename "$env_dir")"

  if grep -rq --include='*.tf' 'backend[[:space:]]*"s3"' "$env_dir"; then
    ok "$env_name: объявлен backend \"s3\""
  else
    bad "$env_name: backend \"s3\" не найден"
  fi

  backend_file="${env_dir}backend.hcl"
  if [[ ! -f "$backend_file" ]]; then
    bad "$env_name: отсутствует backend.hcl"
    continue
  fi

  for key in bucket key; do
    value="$(grep -E "^[[:space:]]*${key}[[:space:]]*=" "$backend_file" | head -1 | cut -d'"' -f2 || true)"
    if [[ -z "$value" ]]; then
      bad "$env_name: в backend.hcl не задан '$key'"
    else
      ok "$env_name: $key = $value"
    fi
  done

  if grep -Eq '^[[:space:]]*use_lockfile[[:space:]]*=[[:space:]]*true' "$backend_file"; then
    ok "$env_name: блокировка состояния включена"
  else
    bad "$env_name: use_lockfile не включён — параллельные apply не защищены"
  fi
done

# Бакеты состояния должны быть разными: общий бакет ломает изоляцию окружений.
bucket_total="$(grep -h -E '^[[:space:]]*bucket[[:space:]]*=' "$ENVS_DIR"/*/backend.hcl | cut -d'"' -f2 | wc -l | tr -d ' ')"
bucket_unique="$(grep -h -E '^[[:space:]]*bucket[[:space:]]*=' "$ENVS_DIR"/*/backend.hcl | cut -d'"' -f2 | sort -u | wc -l | tr -d ' ')"
if [[ "$bucket_total" -ne "$bucket_unique" ]]; then
  bad "окружения делят один бакет состояния — изоляция нарушена"
else
  ok "у каждого окружения свой бакет состояния"
fi

###############################################################################
section "5. В закоммиченных файлах нет секретов"
###############################################################################

# YCAJ… — статические ключи доступа Yandex Object Storage,
# AKIA… — ключи AWS, PRIVATE KEY — приватные ключи любого вида.
secret_hits="$(grep -rInE '(YCAJ[0-9A-Za-z_-]{20,}|AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY)' \
  --include='*.tf' --include='*.tfvars' --include='*.hcl' --include='*.yml' --include='*.yaml' \
  "$ROOT_DIR" 2>/dev/null || true)"

if [[ -n "$secret_hits" ]]; then
  bad "найдены значения, похожие на секреты:"
  printf '      %s\n' "$secret_hits"
else
  ok "секретов в закоммиченных файлах не найдено"
fi

###############################################################################

printf '\n'
if [[ "$failures" -gt 0 ]]; then
  printf '\033[1;31mПроверка не пройдена: %d проблем(ы).\033[0m\n' "$failures"
  exit 1
fi
printf '\033[1;32mПроверка пройдена: состояние хранится удалённо, секретов в репозитории нет.\033[0m\n'
