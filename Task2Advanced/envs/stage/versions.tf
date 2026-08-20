terraform {
  required_version = ">= 1.10.0"

  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "~> 0.140"
    }
  }

  # Partial configuration: в коде объявлен только тип backend'а.
  # Бакет, ключ и эндпоинт приходят из envs/stage/backend.hcl:
  #   terraform init -backend-config=backend.hcl
  # Учётные данные (AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY) — только
  # из окружения, в репозитории их нет.
  #
  # Локального состояния нет ни при каком сценарии запуска.
  backend "s3" {}
}
