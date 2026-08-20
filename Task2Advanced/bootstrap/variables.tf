variable "cloud_id" {
  description = "ID облака Yandex Cloud."
  type        = string
}

variable "default_folder_id" {
  description = "Каталог по умолчанию для провайдера (используется только для аутентификации API)."
  type        = string
}

variable "default_zone" {
  description = "Зона по умолчанию для провайдера."
  type        = string
  default     = "ru-central1-a"
}

variable "bucket_prefix" {
  description = "Префикс имён бакетов состояния. Имя бакета: <bucket_prefix>-tfstate-<env>."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,30}[a-z0-9]$", var.bucket_prefix))
    error_message = "Префикс должен состоять из строчных латинских букв, цифр и дефисов."
  }
}

variable "environments" {
  description = <<-EOT
    Окружения, для которых создаётся инфраструктура состояния.
    Ключ карты — имя окружения (dev / stage / prod), значение:
      folder_id                  — каталог окружения (изоляция по каталогам);
      state_retention_days       — сколько хранить неактуальные версии state;
      kms_deletion_protection    — защита ключа шифрования от удаления;
      bucket_max_size_bytes      — жёсткий лимит размера бакета.
  EOT

  type = map(object({
    folder_id               = string
    state_retention_days    = optional(number, 90)
    kms_deletion_protection = optional(bool, false)
    bucket_max_size_bytes   = optional(number, 10737418240) # 10 ГиБ
  }))

  validation {
    condition     = alltrue([for env in keys(var.environments) : contains(["dev", "stage", "prod"], env)])
    error_message = "Допустимые имена окружений: dev, stage, prod."
  }

  validation {
    condition     = length(distinct([for e in values(var.environments) : e.folder_id])) == length(var.environments)
    error_message = "Каждое окружение должно жить в собственном каталоге: общий folder_id ломает изоляцию."
  }
}

variable "kms_rotation_period" {
  description = "Период ротации ключа шифрования состояния."
  type        = string
  default     = "8760h" # раз в год
}

variable "labels" {
  description = "Метки, добавляемые ко всем создаваемым ресурсам."
  type        = map(string)
  default     = {}
}
