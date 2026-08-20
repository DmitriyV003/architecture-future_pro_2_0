###############################################################################
# vm_module — виртуальная машина Yandex Cloud с подключаемыми дисками.
#
# Модуль не содержит значений, специфичных для окружения: всё приходит
# через переменные, конкретика живёт в envs/<env>/<env>.tfvars.
###############################################################################

locals {
  # Диски данных приводим к map, чтобы for_each работал по стабильному ключу
  # (имени диска), а не по индексу списка: перестановка элементов в tfvars
  # не должна приводить к пересозданию дисков.
  data_disks = { for disk in var.data_disks : disk.name => disk }

  # Обязательные метки модуля + пользовательские. Пользовательские не могут
  # перетереть environment/managed-by: они идут первым аргументом merge.
  labels = merge(
    var.labels,
    {
      environment = var.environment
      managed-by  = "terraform"
      module      = "vm"
    },
  )

  metadata = merge(
    var.metadata,
    {
      "ssh-keys"           = "${var.ssh_user}:${trimspace(var.ssh_public_key)}"
      "serial-port-enable" = var.serial_port_enable ? "1" : "0"
    },
    var.user_data == null ? {} : { "user-data" = var.user_data },
  )
}

###############################################################################
# Подключаемые диски
###############################################################################

resource "yandex_compute_disk" "data" {
  for_each = local.data_disks

  name        = "${var.name}-${each.key}"
  description = "Подключаемый диск '${each.key}' виртуальной машины ${var.name}"
  folder_id   = var.folder_id
  zone        = var.zone

  type        = each.value.type
  size        = each.value.size_gb
  image_id    = each.value.image_id
  snapshot_id = each.value.snapshot_id

  labels = local.labels
}

###############################################################################
# Виртуальная машина
###############################################################################

resource "yandex_compute_instance" "this" {
  name        = var.name
  description = var.description
  hostname    = coalesce(var.hostname, var.name)
  folder_id   = var.folder_id
  zone        = var.zone
  platform_id = var.platform_id

  allow_stopping_for_update = var.allow_stopping_for_update

  # Пересоздание ВМ (смена платформы, образа и т. п.) в продуктиве не должно
  # происходить незаметно: allow_recreate = false превращает такой план в ошибку,
  # и изменение приходится проводить осознанно.
  allow_recreate = var.allow_recreate

  resources {
    cores         = var.cores
    memory        = var.memory_gb
    core_fraction = var.core_fraction
  }

  scheduling_policy {
    preemptible = var.preemptible
  }

  boot_disk {
    auto_delete = var.boot_disk.auto_delete

    initialize_params {
      name     = "${var.name}-boot"
      image_id = var.boot_disk.image_id
      size     = var.boot_disk.size_gb
      type     = var.boot_disk.type
    }
  }

  # По одному блоку secondary_disk на каждый созданный выше диск.
  dynamic "secondary_disk" {
    for_each = yandex_compute_disk.data

    content {
      disk_id     = secondary_disk.value.id
      device_name = secondary_disk.key
      mode        = "READ_WRITE"
      # Диск данных переживает пересоздание ВМ.
      auto_delete = false
    }
  }

  network_interface {
    subnet_id          = var.subnet_id
    nat                = var.nat
    security_group_ids = var.security_group_ids
    ipv4               = true
  }

  metadata = local.metadata
  labels   = local.labels

  lifecycle {
    precondition {
      condition     = var.preemptible == false || var.environment != "prod"
      error_message = "Прерываемые ВМ (preemptible = true) запрещены в окружении prod."
    }

    precondition {
      condition     = var.environment != "prod" || var.core_fraction == 100
      error_message = "В окружении prod допускается только core_fraction = 100."
    }
  }
}
