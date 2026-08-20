terraform {
  required_version = ">= 1.5.0"

  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "~> 0.140"
    }
  }

  # Task1Advanced демонстрирует переиспользуемость модуля, состояние хранится
  # локально. Удалённый S3-совместимый backend вынесен в Task2Advanced.
  backend "local" {
    path = "terraform.tfstate"
  }
}
