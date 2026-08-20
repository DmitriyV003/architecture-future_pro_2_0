#!/usr/bin/env bash
#
# plan-summary.sh — превращает бинарный план Terraform в markdown-сводку
# для комментария в pull request и для Job Summary в GitHub Actions.
#
# Почему не публикуем сырой вывод terraform plan:
#   * он длинный и в PR его никто не читает;
#   * в нём встречаются значения переменных, которые не должны попадать
#     в комментарий на публичной странице PR.
# Скрипт печатает только список действий по ресурсам: что создаётся,
# что меняется, что удаляется, что пересоздаётся.
#
# Использование:
#   scripts/plan-summary.sh <окружение> [путь к файлу плана]
#
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly ROOT_DIR

ENVIRONMENT="${1:?укажите окружение: dev | stage | prod}"
PLAN_FILE="${2:-${ENVIRONMENT}.tfplan}"
readonly ENVIRONMENT PLAN_FILE

readonly ENV_DIR="${ROOT_DIR}/envs/${ENVIRONMENT}"

[[ -f "${ENV_DIR}/${PLAN_FILE}" ]] || {
  echo "Файл плана не найден: ${ENV_DIR}/${PLAN_FILE}" >&2
  exit 1
}

terraform -chdir="$ENV_DIR" show -json "$PLAN_FILE" | python3 - "$ENVIRONMENT" <<'PY'
import json, sys

environment = sys.argv[1]
plan = json.load(sys.stdin)

# Читаемые названия действий Terraform.
LABELS = {
    ("create",):            ("создать",       "🟢"),
    ("delete",):            ("удалить",       "🔴"),
    ("update",):            ("изменить",      "🟡"),
    ("delete", "create"):   ("пересоздать",   "🟠"),
    ("create", "delete"):   ("пересоздать",   "🟠"),
    ("read",):              ("прочитать",     "⚪"),
    ("no-op",):             ("без изменений", "⚪"),
}

rows = []
counts = {}

for change in plan.get("resource_changes", []):
    actions = tuple(change["change"]["actions"])
    if actions in (("no-op",), ("read",)):
        continue
    label, icon = LABELS.get(actions, ("/".join(actions), "❔"))
    counts[label] = counts.get(label, 0) + 1
    rows.append((icon, label, change["address"], change.get("type", "")))

print(f"### Terraform plan — окружение `{environment}`\n")

if not rows:
    print("Изменений нет: инфраструктура совпадает с кодом.")
else:
    summary = ", ".join(f"**{label}**: {n}" for label, n in sorted(counts.items()))
    print(f"Итого — {summary}\n")
    print("| | Действие | Ресурс |")
    print("|---|---|---|")
    for icon, label, address, _type in sorted(rows, key=lambda r: r[2]):
        print(f"| {icon} | {label} | `{address}` |")

output_changes = [
    name for name, oc in plan.get("output_changes", {}).items()
    if oc.get("actions") != ["no-op"]
]
if output_changes:
    print(f"\nИзменяются выходные значения: {', '.join(f'`{o}`' for o in sorted(output_changes))}")

print(
    "\n<sub>Сводка построена из сохранённого плана. "
    "apply выполнит ровно этот план — повторного planа не будет.</sub>"
)
PY
