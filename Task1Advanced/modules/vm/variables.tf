###############################################################################
# Идентификация и размещение
###############################################################################

variable "name" {
  description = "Имя ВМ. Используется как префикс для имён дисков и как hostname по умолчанию."
  type        = string

  validation {
    condition     = can(regex("^[a-z]([-a-z0-9]{0,61}[a-z0-9])?$", var.name))
    error_message = "Имя должно соответствовать требованиям Yandex Cloud: строчные латинские буквы, цифры и дефис, 2-63 символа, начинается с буквы."
  }
}

variable "description" {
  description = "Человекочитаемое описание ВМ."
  type        = string
  default     = null
}

variable "hostname" {
  description = "Hostname внутри ВМ. Если не задан — используется var.name."
  type        = string
  default     = null
}

variable "environment" {
  description = "Окружение, в котором создаётся ВМ (dev / stage / prod). Проставляется в метку environment."
  type        = string

  validation {
    condition     = contains(["dev", "stage", "prod"], var.environment)
    error_message = "Допустимые значения: dev, stage, prod."
  }
}

variable "folder_id" {
  description = "ID каталога Yandex Cloud, в котором создаются ресурсы. Если null — берётся из настроек провайдера."
  type        = string
  default     = null
}

variable "zone" {
  description = "Зона доступности. Должна совпадать с зоной подсети var.subnet_id."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.zone))
    error_message = "Зона задаётся строкой вида ru-central1-a."
  }
}

###############################################################################
# Вычислительные ресурсы (параметры задания: количество ядер, объём RAM)
###############################################################################

variable "platform_id" {
  description = "Платформа вычислений Yandex Cloud (standard-v1 / standard-v2 / standard-v3)."
  type        = string
  default     = "standard-v3"
}

variable "cores" {
  description = "Количество vCPU."
  type        = number

  validation {
    condition     = var.cores >= 2 && var.cores <= 96 && var.cores % 2 == 0
    error_message = "Количество ядер должно быть чётным числом в диапазоне 2-96."
  }
}

variable "memory_gb" {
  description = "Объём оперативной памяти в гигабайтах."
  type        = number

  validation {
    condition     = var.memory_gb >= 1 && var.memory_gb <= 640
    error_message = "Объём RAM должен быть в диапазоне 1-640 ГБ."
  }
}

variable "core_fraction" {
  description = "Гарантированная доля vCPU в процентах. 20 — прерываемые/тестовые нагрузки, 100 — продуктив."
  type        = number
  default     = 100

  validation {
    condition     = contains([5, 20, 50, 100], var.core_fraction)
    error_message = "Допустимые значения core_fraction: 5, 20, 50, 100."
  }
}

variable "preemptible" {
  description = "Создавать прерываемую ВМ (дешевле, но останавливается через 24 часа). Уместно только для dev."
  type        = bool
  default     = false
}

###############################################################################
# Диски: загрузочный + подключаемые (параметр задания: подключаемый диск)
###############################################################################

variable "boot_disk" {
  description = <<-EOT
    Параметры загрузочного диска:
      image_id    — ID образа ОС (обязателен);
      size_gb     — размер диска в ГБ;
      type        — тип диска (network-hdd / network-ssd / ...);
      auto_delete — удалять ли диск вместе с ВМ.
  EOT

  type = object({
    image_id    = string
    size_gb     = optional(number, 20)
    type        = optional(string, "network-hdd")
    auto_delete = optional(bool, true)
  })

  validation {
    condition     = contains(["network-hdd", "network-ssd", "network-ssd-nonreplicated", "network-ssd-io-m3"], var.boot_disk.type)
    error_message = "Недопустимый тип загрузочного диска."
  }

  validation {
    condition     = var.boot_disk.size_gb >= 8 && var.boot_disk.size_gb <= 8192
    error_message = "Размер загрузочного диска должен быть в диапазоне 8-8192 ГБ."
  }
}

variable "data_disks" {
  description = <<-EOT
    Список подключаемых (secondary) дисков. Пустой список — ВМ только с загрузочным диском.
      name        — короткое имя диска, оно же device_name внутри ВМ (/dev/disk/by-id/virtio-<name>);
      size_gb     — размер в ГБ;
      type        — тип диска;
      image_id    — создать диск из образа (опционально);
      snapshot_id — создать диск из снапшота (опционально).
    Диски создаются с auto_delete = false: удаление ВМ не уничтожает данные.
  EOT

  type = list(object({
    name        = string
    size_gb     = number
    type        = optional(string, "network-hdd")
    image_id    = optional(string)
    snapshot_id = optional(string)
  }))

  default = []

  validation {
    condition     = length(distinct([for d in var.data_disks : d.name])) == length(var.data_disks)
    error_message = "Имена подключаемых дисков должны быть уникальными в пределах одной ВМ."
  }

  validation {
    condition     = alltrue([for d in var.data_disks : can(regex("^[a-z][a-z0-9-]{0,18}$", d.name))])
    error_message = "Имя подключаемого диска: строчные латинские буквы, цифры и дефис, до 19 символов, начинается с буквы."
  }

  validation {
    condition     = alltrue([for d in var.data_disks : d.size_gb >= 4 && d.size_gb <= 8192])
    error_message = "Размер подключаемого диска должен быть в диапазоне 4-8192 ГБ."
  }

  validation {
    condition     = alltrue([for d in var.data_disks : contains(["network-hdd", "network-ssd", "network-ssd-nonreplicated", "network-ssd-io-m3"], d.type)])
    error_message = "Недопустимый тип подключаемого диска."
  }

  validation {
    condition     = alltrue([for d in var.data_disks : d.image_id == null || d.snapshot_id == null])
    error_message = "Для одного диска нельзя одновременно задать image_id и snapshot_id."
  }
}

###############################################################################
# Сеть (параметр задания: Subnet ID)
###############################################################################

variable "subnet_id" {
  description = "ID подсети, к которой подключается сетевой интерфейс ВМ."
  type        = string

  validation {
    condition     = length(trimspace(var.subnet_id)) > 0
    error_message = "subnet_id не может быть пустым."
  }
}

variable "nat" {
  description = "Выдать ВМ публичный IP через NAT. Для продуктивных контуров держим false и ходим через bastion/VPN."
  type        = bool
  default     = false
}

variable "security_group_ids" {
  description = "Список ID групп безопасности, применяемых к сетевому интерфейсу."
  type        = list(string)
  default     = []
}

###############################################################################
# Доступ (параметр задания: SSH-ключ)
###############################################################################

variable "ssh_user" {
  description = "Логин пользователя, которому прописывается SSH-ключ."
  type        = string
  default     = "ubuntu"

  validation {
    condition     = can(regex("^[a-z_][a-z0-9_-]{0,31}$", var.ssh_user))
    error_message = "Некорректное имя пользователя Linux."
  }
}

variable "ssh_public_key" {
  description = "Содержимое публичного SSH-ключа (одна строка вида 'ssh-ed25519 AAAA... comment')."
  type        = string

  validation {
    condition     = can(regex("^(ssh-rsa|ssh-ed25519|ecdsa-sha2-nistp(256|384|521)) ", trimspace(var.ssh_public_key)))
    error_message = "Ожидается публичный SSH-ключ в формате OpenSSH. Похоже, передан приватный ключ или путь к файлу."
  }
}

###############################################################################
# Прочее
###############################################################################

variable "user_data" {
  description = "cloud-init скрипт, передаваемый в метаданные ВМ. null — не передавать."
  type        = string
  default     = null
}

variable "metadata" {
  description = "Дополнительные ключи метаданных. Сливаются с ssh-keys / serial-port-enable / user-data."
  type        = map(string)
  default     = {}
}

variable "serial_port_enable" {
  description = "Разрешить доступ к серийной консоли."
  type        = bool
  default     = false
}

variable "allow_stopping_for_update" {
  description = "Разрешить Terraform останавливать ВМ для применения изменений, требующих перезапуска."
  type        = bool
  default     = true
}

variable "allow_recreate" {
  description = <<-EOT
    Разрешить Terraform пересоздавать ВМ, когда изменение параметра требует
    replace. Для prod ставим false: план с пересозданием упадёт с ошибкой,
    и изменение придётся провести осознанно, через окно обслуживания.

    Примечание: провайдер yandex-cloud/yandex не поддерживает у
    yandex_compute_instance атрибут deletion_protection, а lifecycle.prevent_destroy
    не принимает переменные. Поэтому защита продуктива строится из трёх слоёв:
    allow_recreate = false, auto_delete = false на дисках данных и ограничение
    прав на destroy в CI/CD (см. Task2Advanced).
  EOT

  type    = bool
  default = true
}

variable "labels" {
  description = "Дополнительные метки. Сливаются с обязательными метками модуля (environment, managed-by, module)."
  type        = map(string)
  default     = {}
}
