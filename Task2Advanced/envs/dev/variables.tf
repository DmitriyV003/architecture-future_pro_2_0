###############################################################################
# Переменные окружения делятся на две группы.
#
# 1. Форма стенда — сколько ядер, дисков, узлов. Живёт в <env>.tfvars,
#    коммитится, ревьюится в pull request.
#
# 2. Привязка к конкретному облаку — идентификаторы каталога, подсетей,
#    групп безопасности, SSH-ключ. В репозитории не хранится вообще:
#    приходит из переменных CI (TF_VAR_*) или из окружения разработчика.
#    Поэтому у переменных этой группы нет default — забыть их не получится,
#    plan упадёт сразу.
###############################################################################

###############################################################################
# Группа 2: приходит из CI (TF_VAR_*)
###############################################################################

variable "cloud_id" {
  description = "ID облака Yandex Cloud. Источник: TF_VAR_cloud_id (переменная окружения GitHub Environment)."
  type        = string
}

variable "folder_id" {
  description = "ID каталога окружения. Источник: TF_VAR_folder_id. У каждого окружения свой каталог."
  type        = string
}

variable "subnet_ids" {
  description = <<-EOT
    Идентификаторы подсетей: "ключ узла => subnet_id". Источник: TF_VAR_subnet_ids
    (JSON-строка). Ключи обязаны покрывать все узлы из var.nodes.
  EOT

  type = map(string)

  validation {
    condition     = alltrue([for node in keys(var.nodes) : contains(keys(var.subnet_ids), node)])
    error_message = "Для каждого узла из nodes должна быть подсеть в subnet_ids. Проверьте переменную TF_VAR_subnet_ids."
  }
}

variable "security_group_ids" {
  description = "Группы безопасности для сетевых интерфейсов. Источник: TF_VAR_security_group_ids."
  type        = list(string)
  default     = []
}

variable "ssh_public_key" {
  description = "Публичный SSH-ключ одной строкой. Источник: TF_VAR_ssh_public_key. Приватный ключ нигде не используется."
  type        = string
}

###############################################################################
# Группа 1: форма стенда, задаётся в <env>.tfvars
###############################################################################

variable "environment" {
  description = "Имя окружения: dev / stage / prod."
  type        = string

  validation {
    condition     = contains(["dev", "stage", "prod"], var.environment)
    error_message = "Допустимые значения: dev, stage, prod."
  }
}

variable "default_zone" {
  description = "Зона по умолчанию для провайдера."
  type        = string
}

variable "name_prefix" {
  description = "Префикс имён ВМ. Итоговое имя: <name_prefix>-<ключ узла>."
  type        = string
}

variable "nodes" {
  description = "Узлы окружения: 'ключ => зона размещения'. Количество элементов задаёт количество ВМ."
  type = map(object({
    zone = string
  }))

  validation {
    condition     = length(var.nodes) > 0
    error_message = "Нужно описать хотя бы один узел."
  }
}

variable "platform_id" {
  description = "Платформа вычислений Yandex Cloud."
  type        = string
  default     = "standard-v3"
}

variable "cores" {
  description = "Количество ядер на ВМ."
  type        = number
}

variable "memory_gb" {
  description = "Объём RAM на ВМ, ГБ."
  type        = number
}

variable "core_fraction" {
  description = "Гарантированная доля vCPU, %."
  type        = number
  default     = 100
}

variable "preemptible" {
  description = "Создавать прерываемые ВМ."
  type        = bool
  default     = false
}

variable "boot_disk" {
  description = "Загрузочный диск. Образ задаётся ровно одним способом: image_id или image_family."
  type = object({
    image_id     = optional(string)
    image_family = optional(string)
    size_gb      = optional(number, 20)
    type         = optional(string, "network-hdd")
    auto_delete  = optional(bool, true)
  })

  validation {
    condition     = (var.boot_disk.image_id == null) != (var.boot_disk.image_family == null)
    error_message = "Задайте ровно одно из двух: boot_disk.image_id или boot_disk.image_family."
  }
}

variable "data_disks" {
  description = "Подключаемые диски, создаются для каждой ВМ окружения."
  type = list(object({
    name        = string
    size_gb     = number
    type        = optional(string, "network-hdd")
    image_id    = optional(string)
    snapshot_id = optional(string)
  }))
  default = []
}

variable "nat" {
  description = "Выдавать ли ВМ публичный IP."
  type        = bool
  default     = false
}

variable "ssh_user" {
  description = "Пользователь Linux, которому прописывается SSH-ключ."
  type        = string
  default     = "ubuntu"
}

variable "user_data" {
  description = "cloud-init скрипт для ВМ окружения."
  type        = string
  default     = null
}

variable "serial_port_enable" {
  description = "Разрешить доступ к серийной консоли."
  type        = bool
  default     = false
}

variable "allow_stopping_for_update" {
  description = "Разрешить Terraform останавливать ВМ ради изменений, требующих перезапуска."
  type        = bool
  default     = true
}

variable "allow_recreate" {
  description = "Разрешить Terraform пересоздавать ВМ при изменениях, требующих replace."
  type        = bool
  default     = true
}

variable "labels" {
  description = "Дополнительные метки окружения."
  type        = map(string)
  default     = {}
}
