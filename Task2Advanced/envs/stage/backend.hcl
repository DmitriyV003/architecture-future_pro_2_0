# Backend окружения STAGE — Yandex Object Storage (S3-совместимое хранилище).
# Файл не содержит секретов: ключи доступа передаются переменными окружения
# AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY.
#
# Применение: terraform init -backend-config=backend.hcl

# Отдельный бакет на окружение — изоляция по хранилищу и по правам доступа.
bucket = "future20-tfstate-stage"
key    = "vm-stack/terraform.tfstate"
region = "ru-central1"

endpoints = {
  s3 = "https://storage.yandexcloud.net"
}

# Блокировка состояния файлом <key>.tflock рядом с состоянием.
# Нативный механизм S3 (conditional write), отдельная таблица DynamoDB/YDB не нужна.
use_lockfile = true

# Шифрование объекта состояния на стороне хранилища.
encrypt = true

# Yandex Object Storage — не AWS: отключаем специфичные для AWS проверки,
# иначе init падает на валидации региона и попытке сходить в IMDS.
skip_region_validation      = true
skip_credentials_validation = true
skip_requesting_account_id  = true
skip_metadata_api_check     = true
skip_s3_checksum            = true
