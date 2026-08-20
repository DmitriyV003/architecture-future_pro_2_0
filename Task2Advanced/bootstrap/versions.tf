terraform {
  required_version = ">= 1.10.0"

  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "~> 0.140"
    }
  }

  # Здесь backend осознанно локальный: bootstrap создаёт сам бакет состояния,
  # положить его состояние в ещё не существующий бакет невозможно.
  # Это единственное место во всём задании с локальным state, запускается
  # один раз администратором облака и не участвует в CI/CD.
  # После первого apply состояние можно перенести в созданный бакет
  # (см. README, раздел «Bootstrap»).
  backend "local" {
    path = "terraform.tfstate"
  }
}
