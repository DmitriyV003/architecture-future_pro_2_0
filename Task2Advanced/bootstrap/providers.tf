# Bootstrap запускается человеком-администратором с личным IAM-токеном:
#   export YC_TOKEN=$(yc iam create-token)
# Ключей сервисных аккаунтов на этом шаге ещё не существует.
provider "yandex" {
  cloud_id  = var.cloud_id
  folder_id = var.default_folder_id
  zone      = var.default_zone
}
