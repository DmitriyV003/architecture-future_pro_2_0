###############################################################################
# Bootstrap инфраструктуры состояния Terraform.
#
# Создаёт на каждое окружение:
#   * KMS-ключ шифрования состояния;
#   * бакет Object Storage под состояние (версионирование, SSE-KMS,
#     запрет анонимного доступа, lifecycle для старых версий);
#   * два сервисных аккаунта — apply (пишет инфраструктуру) и plan (только чтение);
#   * привязки ролей: широкие — на каталоге, точечные — на самом бакете.
#
# Запускается один раз администратором облака. В CI/CD не участвует.
###############################################################################

locals {
  labels = merge(var.labels, {
    managed-by = "terraform"
    component  = "tfstate"
  })
}

###############################################################################
# Ключ шифрования состояния (SSE-KMS)
###############################################################################

resource "yandex_kms_symmetric_key" "tfstate" {
  for_each = var.environments

  name              = "tfstate-${each.key}"
  description       = "Ключ шифрования Terraform state окружения ${each.key}"
  folder_id         = each.value.folder_id
  default_algorithm = "AES_256"
  rotation_period   = var.kms_rotation_period

  # Потеря ключа = потеря доступа к состоянию. В prod удалить его случайно нельзя.
  deletion_protection = each.value.kms_deletion_protection

  labels = merge(local.labels, { environment = each.key })
}

###############################################################################
# Бакет состояния
###############################################################################

resource "yandex_storage_bucket" "tfstate" {
  for_each = var.environments

  bucket    = "${var.bucket_prefix}-tfstate-${each.key}"
  folder_id = each.value.folder_id

  # Бакет создаётся от имени администратора по IAM-токену, статические ключи
  # для управления самим бакетом не нужны.
  disabled_statickey_auth = true

  # Состояние не должно быть доступно никому анонимно — ни на чтение,
  # ни на листинг, ни на чтение настроек бакета.
  anonymous_access_flags {
    read        = false
    list        = false
    config_read = false
  }

  # Версионирование — главный механизм восстановления после повреждённого apply.
  versioning {
    enabled = true
  }

  server_side_encryption_configuration {
    rule {
      apply_server_side_encryption_by_default {
        kms_master_key_id = yandex_kms_symmetric_key.tfstate[each.key].id
        sse_algorithm     = "aws:kms"
      }
    }
  }

  lifecycle_rule {
    id      = "expire-noncurrent-state-versions"
    enabled = true

    noncurrent_version_expiration {
      days = each.value.state_retention_days
    }

    # Оборванные загрузки не должны копиться и занимать место.
    abort_incomplete_multipart_upload_days = 7
  }

  # Бакет с состоянием не удаляется одной командой вместе с содержимым.
  force_destroy = false

  # Состояние весит мегабайты; лимит ловит аномалии вроде утечки логов в бакет.
  max_size = each.value.bucket_max_size_bytes

  tags = merge(local.labels, { environment = each.key })
}

###############################################################################
# Сервисный аккаунт CI/CD для apply
###############################################################################

resource "yandex_iam_service_account" "apply" {
  for_each = var.environments

  name        = "tf-apply-${each.key}"
  description = "Сервисный аккаунт CI/CD для terraform apply в окружении ${each.key}"
  folder_id   = each.value.folder_id
}

resource "yandex_resourcemanager_folder_iam_member" "apply_editor" {
  for_each = var.environments

  folder_id = each.value.folder_id
  role      = "editor"
  member    = "serviceAccount:${yandex_iam_service_account.apply[each.key].id}"
}

resource "yandex_resourcemanager_folder_iam_member" "apply_kms" {
  for_each = var.environments

  folder_id = each.value.folder_id
  role      = "kms.keys.encrypterDecrypter"
  member    = "serviceAccount:${yandex_iam_service_account.apply[each.key].id}"
}

# Права на состояние выданы точечно на бакете, а не на всём каталоге.
resource "yandex_storage_bucket_iam_binding" "apply_state" {
  for_each = var.environments

  bucket  = yandex_storage_bucket.tfstate[each.key].bucket
  role    = "storage.editor"
  members = ["serviceAccount:${yandex_iam_service_account.apply[each.key].id}"]
}

resource "yandex_iam_service_account_static_access_key" "apply" {
  for_each = var.environments

  service_account_id = yandex_iam_service_account.apply[each.key].id
  description        = "S3-ключ доступа к бакету состояния ${each.key} (backend)"
}

###############################################################################
# Сервисный аккаунт CI/CD для plan — отдельный, с правами только на чтение
###############################################################################

resource "yandex_iam_service_account" "plan" {
  for_each = var.environments

  name        = "tf-plan-${each.key}"
  description = "Сервисный аккаунт CI/CD для terraform plan в окружении ${each.key}"
  folder_id   = each.value.folder_id
}

# viewer вместо editor: план на pull request не может изменить инфраструктуру,
# даже если в PR принесли вредоносный .tf-файл.
resource "yandex_resourcemanager_folder_iam_member" "plan_viewer" {
  for_each = var.environments

  folder_id = each.value.folder_id
  role      = "viewer"
  member    = "serviceAccount:${yandex_iam_service_account.plan[each.key].id}"
}

# Плану нужно читать состояние и уметь ставить/снимать файл блокировки,
# поэтому на бакете — storage.editor, но строго на этом одном бакете.
resource "yandex_storage_bucket_iam_binding" "plan_state" {
  for_each = var.environments

  bucket  = yandex_storage_bucket.tfstate[each.key].bucket
  role    = "storage.editor"
  members = ["serviceAccount:${yandex_iam_service_account.plan[each.key].id}"]
}

resource "yandex_resourcemanager_folder_iam_member" "plan_kms" {
  for_each = var.environments

  folder_id = each.value.folder_id
  role      = "kms.keys.encrypterDecrypter"
  member    = "serviceAccount:${yandex_iam_service_account.plan[each.key].id}"
}

resource "yandex_iam_service_account_static_access_key" "plan" {
  for_each = var.environments

  service_account_id = yandex_iam_service_account.plan[each.key].id
  description        = "S3-ключ доступа к бакету состояния ${each.key} (plan, только чтение инфраструктуры)"
}
