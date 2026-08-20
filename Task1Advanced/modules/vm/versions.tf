terraform {
  required_version = ">= 1.5.0"

  required_providers {
    yandex = {
      source = "yandex-cloud/yandex"
      # Модуль-библиотека намеренно задаёт мягкое ограничение:
      # точную версию фиксирует корневой модуль окружения через .terraform.lock.hcl.
      version = ">= 0.100.0"
    }
  }
}
