# Задание 2. Интеграция с CI/CD и удалённым хранением состояния

Terraform-код с backend'ом в S3-совместимом хранилище и пайплайн GitHub Actions:
`init` → `plan` → `apply` по кнопке.

Локального `terraform.tfstate` не возникает ни в одном сценарии запуска.
Единственное исключение — каталог `bootstrap/`, который создаёт сам бакет
состояния и поэтому физически не может хранить своё состояние в нём;
это оговорено в коде и проверяется гардом `scripts/check-no-local-state.sh`.

---

## Структура

```
Task2Advanced/
├── README.md
├── Makefile                        локальные команды поверх scripts/
├── .gitignore
│
├── bootstrap/                      ЧТО СОЗДАЁТ САМ BACKEND (запуск один раз)
│   ├── main.tf                     бакеты, KMS-ключи, сервисные аккаунты, роли
│   ├── variables.tf
│   ├── outputs.tf                  имена бакетов и ключи доступа (sensitive)
│   ├── providers.tf
│   ├── versions.tf                 единственный backend "local" во всём задании
│   └── bootstrap.tfvars.example
│
├── modules/vm/                     модуль из задания 1, без изменений
│
├── envs/                           РАБОЧИЕ ОКРУЖЕНИЯ
│   ├── dev/
│   │   ├── versions.tf             backend "s3" {} — partial configuration
│   │   ├── backend.hcl             бакет, ключ, эндпоинт, блокировка
│   │   ├── providers.tf
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   ├── outputs.tf
│   │   └── dev.tfvars              только форма стенда, без идентификаторов
│   ├── stage/  …
│   └── prod/   …
│
├── scripts/                        ЛОГИКА ПАЙПЛАЙНА (одна и та же локально и в CI)
│   ├── tf.sh
│   ├── check-no-local-state.sh
│   └── plan-summary.sh
│
└── local-dev/                      ПРОВЕРКА BACKEND'А БЕЗ ОБЛАКА
    ├── docker-compose.yml          MinIO + создание бакетов
    ├── backend-dev.hcl             тот же backend "s3", другой эндпоинт
    ├── backend-stage.hcl
    ├── backend-prod.hcl
    ├── backend-smoke.hcl
    └── smoke/main.tf               дымовой тест: состояние уходит в S3

Пайплайн (GitHub Actions читает workflow только из корня репозитория):
../.github/workflows/terraform.yml         основной пайплайн
../.github/workflows/terraform-apply.yml   переиспользуемый workflow apply
```

---

## Удалённое состояние

### Конфигурация backend'а

В коде объявлен только тип backend'а — это **partial configuration**:

```hcl
# envs/dev/versions.tf
terraform {
  backend "s3" {}
}
```

Всё остальное приходит из `envs/<env>/backend.hcl` при инициализации:

```bash
terraform init -backend-config=envs/dev/backend.hcl
```

Так конкретный бакет не зашит в код, а один и тот же код можно поднять
и в Yandex Object Storage, и в MinIO, и в AWS S3 — меняется только файл
конфигурации backend'а.

### Что именно настроено и зачем

| Параметр | Значение | Зачем |
|---|---|---|
| `bucket` | `future20-tfstate-<env>` | **Свой бакет на окружение.** Общий бакет означал бы общие права: сервисный аккаунт dev мог бы читать состояние prod, а в состоянии лежат все атрибуты инфраструктуры |
| `key` | `vm-stack/terraform.tfstate` | Путь внутри бакета; при росте числа стеков состояния не смешиваются |
| `endpoints.s3` | `https://storage.yandexcloud.net` | S3-совместимый эндпоинт Yandex Object Storage |
| `use_lockfile` | `true` | Блокировка состояния файлом `<key>.tflock` через conditional write S3. Отдельная таблица DynamoDB/YDB не нужна |
| `encrypt` | `true` | Шифрование объекта состояния на стороне хранилища (ключ создаётся в `bootstrap/`) |
| `skip_region_validation`, `skip_credentials_validation`, `skip_requesting_account_id`, `skip_metadata_api_check`, `skip_s3_checksum` | `true` | Object Storage — не AWS. Без этих флагов `init` падает на валидации региона и попытке достучаться до метаданных EC2 |

Учётных данных в `backend.hcl` нет: ключи приходят переменными окружения
`AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`.

### Блокировка проверена, а не заявлена

`use_lockfile` протестирован на реальном S3-совместимом хранилище (MinIO):
пока в бакете лежит чужой `.tflock`, `apply` отказывается работать
и печатает, кто держит блокировку.

```
Error: Error acquiring the state lock
StatusCode: 412 … PreconditionFailed
Lock Info:
  ID:        11111111-2222-3333-4444-555555555555
  Operation: OperationTypeApply
  Who:       other-ci-run@runner-42
```

После удаления lock-файла `apply` проходит. Воспроизводится командой
`make local-up && make local-smoke`.

---

## Bootstrap: откуда берётся бакет состояния

Курица и яйцо: backend не может хранить состояние в бакете, которого ещё нет.
Поэтому `bootstrap/` — отдельный корневой модуль с локальным состоянием,
который администратор облака запускает один раз и который в CI/CD не участвует.

Что он создаёт на каждое окружение:

| Ресурс | Настройки |
|---|---|
| `yandex_kms_symmetric_key` | AES-256, ротация раз в год, `deletion_protection` для prod |
| `yandex_storage_bucket` | версионирование, SSE-KMS, анонимный доступ запрещён по всем трём флагам, lifecycle на неактуальные версии, `force_destroy = false`, лимит размера |
| `yandex_iam_service_account` **tf-apply-\<env\>** | `editor` на каталоге, `kms.keys.encrypterDecrypter`, `storage.editor` **точечно на бакете состояния** |
| `yandex_iam_service_account` **tf-plan-\<env\>** | `viewer` на каталоге — план не может ничего изменить, даже если в PR принесли вредоносный `.tf` |
| `yandex_iam_service_account_static_access_key` | по паре ключей на каждый аккаунт, в выводе помечены `sensitive` |

Запуск:

```bash
cd bootstrap
cp bootstrap.tfvars.example bootstrap.tfvars   # заполнить folder_id окружений
export YC_TOKEN=$(yc iam create-token)
terraform init
terraform apply -var-file=bootstrap.tfvars

# забрать ключи и разложить по GitHub Environments
terraform output -json apply_access_keys
terraform output -json plan_access_keys
terraform output github_secrets_checklist
```

Переменная `environments` валидируется так, что два окружения не могут
указывать на один каталог: общий каталог сломал бы изоляцию прав.

---

## Разделение переменных: что в git, а что нет

Переменные окружений разбиты на две группы, и это главный ответ
на вопрос «где хранятся секреты».

**Группа 1 — форма стенда.** Сколько ядер, сколько дисков, сколько узлов.
Лежит в `envs/<env>/<env>.tfvars`, коммитится, ревьюится в pull request.
Здесь нет ни одного идентификатора конкретного облака.

**Группа 2 — привязка к облаку.** `cloud_id`, `folder_id`, `subnet_ids`,
`security_group_ids`, публичный SSH-ключ. В репозитории отсутствует полностью,
приходит из переменных GitHub Environment через `TF_VAR_*`. У этих переменных
намеренно **нет `default`**: забыть их не получится — `plan` упадёт сразу
с понятным сообщением.

```hcl
variable "subnet_ids" {
  type = map(string)
  validation {
    condition     = alltrue([for node in keys(var.nodes) : contains(keys(var.subnet_ids), node)])
    error_message = "Для каждого узла из nodes должна быть подсеть в subnet_ids."
  }
}
```

Проверено: при `TF_VAR_subnet_ids` без нужного ключа `plan` останавливается
на валидации переменной, а не на середине создания ВМ.

### Что заводится в GitHub

| Где | Имя | Тип | Содержимое |
|---|---|---|---|
| Environment `<env>` | `TF_STATE_ACCESS_KEY` | secret | ключ доступа `tf-apply-<env>` |
| Environment `<env>` | `TF_STATE_SECRET_KEY` | secret | секретный ключ `tf-apply-<env>` |
| Environment `<env>` | `YC_SA_KEY_JSON` | secret | авторизованный ключ сервисного аккаунта |
| Environment `<env>-plan` | те же три | secret | но от аккаунта `tf-plan-<env>` (только чтение) |
| Environment `<env>` и `<env>-plan` | `YC_CLOUD_ID`, `YC_FOLDER_ID`, `SUBNET_IDS`, `SECURITY_GROUP_IDS`, `SSH_PUBLIC_KEY` | variable | не секреты, но и не место им в git |

`SUBNET_IDS` задаётся JSON-строкой: `{"a1":"e9b…","b1":"e2l…"}`.

---

## Скрипты

Вся логика пайплайна лежит в `scripts/`, а не в YAML. Причина простая:
падение пайплайна должно воспроизводиться на своей машине одной командой,
а не «закоммить и посмотри, что скажет CI».

### `scripts/tf.sh`

Единая точка входа для Terraform.

```
scripts/tf.sh <команда> <окружение> [дополнительные аргументы terraform]

команды:    init | validate | plan | apply | destroy | output | show | fmt
окружения:  dev | stage | prod
```

Что он делает и почему:

- **Связывает окружение с backend'ом и var-file.** Окружение выбирается один
  раз, из него выводятся и `-backend-config=envs/<env>/backend.hcl`,
  и `-var-file=<env>.tfvars`, и имя файла плана. Применить конфигурацию dev
  с состоянием prod невозможно в принципе — нет такой комбинации аргументов.
- **Отвергает неизвестное окружение** до запуска terraform.
- **Проверяет обязательные переменные окружения** и печатает список
  недостающих **имён** — значения не печатаются никогда.
  Доступ к состоянию (`AWS_*`) и доступ к API облака (`YC_*`) проверяются
  отдельно: `validate` не требует ни того, ни другого и потому выполняется
  на pull request даже из форка.
- **`plan` использует `-detailed-exitcode`** (0 — изменений нет, 2 — есть,
  1 — ошибка). Пайплайн различает «нечего применять» и «сломалось».
- **`apply` работает только с сохранённым файлом плана.** Если плана нет —
  отказ. Так `apply` выполняет ровно то, что показали ревьюеру, а не
  пересчитывает выражения заново.
- **`destroy prod` запрещён.** Удаление продуктива — ручная процедура
  с отдельным согласованием, а не флаг в пайплайне.
- **`validate` уводит `TF_DATA_DIR` во временный каталог.** Иначе terraform
  подхватил бы backend от предыдущего `init` и полез бы в хранилище состояния
  за списком workspace'ов — а валидация синтаксиса не должна требовать доступа
  к бакету.
- **`TF_BACKEND=local`** переключает на MinIO из `local-dev/` и печатает
  предупреждение, чтобы это нельзя было сделать незаметно.
- Всегда выставляет `TF_IN_AUTOMATION=1` и `TF_INPUT=0`: terraform не задаёт
  вопросов в неинтерактивной среде и не советует в логах интерактивные команды.

### `scripts/check-no-local-state.sh`

Гард, который выполняется **первым шагом пайплайна** — до того, как что-либо
будет применено. Пять проверок:

1. **В индексе git нет `*.tfstate` и `*.tfplan`.** Прямая проверка требования
   «состояние не хранится локально».
2. **`backend "local"` не встречается нигде, кроме `bootstrap/`.** Единственное
   легальное исключение зафиксировано в самом гарде, а не в устной договорённости.
3. **У каждого окружения объявлен `backend "s3"`.**
4. **У каждого окружения есть `backend.hcl`** с непустыми `bucket` и `key`,
   включённым `use_lockfile`, и **бакеты у окружений разные** — общий бакет
   означал бы, что изоляция только на бумаге.
5. **В закоммиченных файлах нет секретов**: ищутся статические ключи Object
   Storage (`YCAJ…`), ключи AWS (`AKIA…`) и любые приватные ключи.

Скрипт печатает построчный отчёт и завершается ненулевым кодом при первой же
проблеме, перечислив все найденные.

### `scripts/plan-summary.sh`

Превращает бинарный план в markdown-таблицу «что создаётся / изменяется /
удаляется / пересоздаётся» — она попадает в комментарий к pull request
и в Job Summary.

Сырой вывод `terraform plan` в комментарий не публикуется намеренно:
он длинный, его никто не читает, и в нём встречаются значения переменных,
которым не место на странице PR. Скрипт печатает только адреса ресурсов
и действия над ними.

---

## Пайплайн

Файлы: [`../.github/workflows/terraform.yml`](../.github/workflows/terraform.yml)
и [`../.github/workflows/terraform-apply.yml`](../.github/workflows/terraform-apply.yml).
Они лежат в корне репозитория, потому что GitHub Actions читает workflow только
оттуда

### Job'ы

```
guard ─┐
       ├─→ plan (matrix: dev, stage, prod) ─→ apply-dev ─→ apply-stage ─→ apply-prod
scan ──┘        ↑                                 ↑            ↑             ↑
         только чтение                       Environment: требуется Approve
```

1. **`guard`** — `check-no-local-state.sh`, `terraform fmt -check -diff`,
   `validate` всех трёх окружений. Секретов не требует.
2. **`security-scan`** — Trivy в режиме `config` по каталогу задания,
   падает на HIGH/CRITICAL.
3. **`plan`** — матрица из трёх окружений, `fail-fast: false`
   (проблема в dev не должна скрывать результат по prod).
4. **`apply-dev` / `apply-stage` / `apply-prod`** — вызовы одного
   переиспользуемого workflow с разным `environment`.

### Решения по безопасности

- **План выполняется под аккаунтом с правами только на чтение.** Job `plan`
  берёт секреты из окружения `<env>-plan`, где лежат ключи `tf-plan-<env>`
  с ролью `viewer`. Вредоносный `.tf` в pull request не сможет ничего изменить:
  у токена просто нет прав.
- **Роли на состояние выданы точечно на бакете** (`yandex_storage_bucket_iam_binding`),
  а не ролью `storage.editor` на весь каталог.
- **`permissions: contents: read`** на уровне workflow; `pull-requests: write`
  выдаётся ровно одному job'у, которому нужно оставить комментарий.
- **Action'ы закреплены по SHA коммита**, а не по тегу: тег можно переставить
  на другой коммит, SHA — нет.
- **Ключ сервисного аккаунта пишется через `umask 077`** во временный файл
  `$RUNNER_TEMP` и удаляется шагом с `if: always()`.
- **`concurrency`** на уровне окружения не даёт двум apply столкнуться;
  `cancel-in-progress: false`, потому что прерванный на середине apply опаснее
  очереди.
- **Секреты не печатаются**: скрипты сообщают только имена недостающих
  переменных, а `plan-summary.sh` выводит адреса ресурсов, а не значения.
- **Артефакт плана живёт 3 дня** и удаляется с раннера после apply. Он содержит
  значения переменных, поэтому срок хранения минимальный.
- 
---

## Локальная проверка без облака

`local-dev/` поднимает MinIO — тот же самый код Terraform, другой эндпоинт
в `backend-*.hcl`. Это позволяет проверить backend, блокировки и скрипты,
не имея доступа к Yandex Cloud.

```bash
make local-up      # MinIO + бакеты future20-tfstate-{dev,stage,prod} с версионированием
make local-smoke   # применяет local-dev/smoke и показывает, где оказалось состояние
make local-down    # остановить и стереть данные
```

Конфигурация `local-dev/smoke/` намеренно не создаёт облачных ресурсов:
её единственная задача — доказать, что состояние уходит в S3-совместимое
хранилище и что механизм блокировки работает.

---

## Как запустить

### Локально

```bash
export YC_TOKEN=$(yc iam create-token)
export AWS_ACCESS_KEY_ID=...        # ключ tf-apply-dev из bootstrap
export AWS_SECRET_ACCESS_KEY=...
export TF_VAR_cloud_id=b1g...
export TF_VAR_folder_id=b1g...
export TF_VAR_subnet_ids='{"a1":"e9b..."}'
export TF_VAR_ssh_public_key="$(cat ~/.ssh/id_ed25519.pub)"

./scripts/check-no-local-state.sh
./scripts/tf.sh validate dev
./scripts/tf.sh init dev
./scripts/tf.sh plan dev
./scripts/tf.sh apply dev
```
