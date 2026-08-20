###############################################################################
# Корневой модуль окружения. Значения приходят из <env>.tfvars,
# defaults здесь заданы только там, где параметр действительно опционален.
###############################################################################

variable "cloud_id" {
  description = "ID облака Yandex Cloud."
  type        = string
}

variable "folder_id" {
  description = "ID каталога, в котором разворачивается окружение."
  type        = string
}

variable "default_zone" {
  description = "Зона по умолчанию для провайдера."
  type        = string
}

variable "environment" {
  description = "Имя окружения: dev / stage / prod."
  type        = string
}

variable "name_prefix" {
  description = "Префикс имён ВМ. Итоговое имя: <name_prefix>-<ключ узла в nodes>."
  type        = string
}

variable "nodes" {
  description = <<-EOT
    Узлы окружения: "ключ => размещение". Количество элементов задаёт количество ВМ,
    ключ попадает в имя ВМ, zone/subnet_id определяют размещение.
    Именно здесь окружения расходятся по отказоустойчивости: dev — один узел,
    prod — три узла в трёх зонах доступности.
  EOT

  type = map(object({
    zone      = string
    subnet_id = string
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
  description = <<-EOT
    Параметры загрузочного диска. Образ задаётся ровно одним способом:
      image_id     — жёстко зафиксированный ID образа (воспроизводимо, нужно для prod);
      image_family — семейство образов, актуальный ID резолвится data-источником.
  EOT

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

variable "security_group_ids" {
  description = "Группы безопасности, применяемые к сетевым интерфейсам ВМ."
  type        = list(string)
  default     = []
}

variable "ssh_user" {
  description = "Пользователь Linux, которому прописывается SSH-ключ."
  type        = string
  default     = "ubuntu"
}

variable "ssh_public_key_path" {
  description = "Путь к файлу публичного SSH-ключа. Сам ключ в репозиторий не коммитится."
  type        = string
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
  description = "Дополнительные метки окружения (владелец, стенд, центр затрат)."
  type        = map(string)
  default     = {}
}
