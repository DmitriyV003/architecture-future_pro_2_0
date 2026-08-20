# Учётные данные провайдера в коде отсутствуют. Источники — только окружение:
#   YC_TOKEN                    — IAM-токен (локальный запуск разработчика);
#   YC_SERVICE_ACCOUNT_KEY_FILE — авторизованный ключ сервисного аккаунта (CI/CD).
#
# Backend использует отдельную пару ключей: AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY.
# Разделение осознанное: доступ к состоянию и доступ к инфраструктуре — разные права.
provider "yandex" {
  cloud_id  = var.cloud_id
  folder_id = var.folder_id
  zone      = var.default_zone
}
