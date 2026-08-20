# Аутентификация в Yandex Cloud намеренно НЕ описана в коде и не хранится в
# .tfvars. Провайдер забирает учётные данные из переменных окружения:
#   YC_TOKEN                      — OAuth/IAM-токен, либо
#   YC_SERVICE_ACCOUNT_KEY_FILE   — путь к JSON-ключу сервисного аккаунта.
provider "yandex" {
  cloud_id  = var.cloud_id
  folder_id = var.folder_id
  zone      = var.default_zone
}
