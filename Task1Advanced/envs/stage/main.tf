###############################################################################
# Окружение вызывает один и тот же модуль modules/vm.
# Код корневых модулей dev/stage/prod идентичен — расходятся только .tfvars.
###############################################################################

# Если образ задан семейством, актуальный ID берём из публичного каталога
# standard-images. Если задан image_id — data-источник не создаётся вовсе.
data "yandex_compute_image" "boot" {
  count  = var.boot_disk.image_family == null ? 0 : 1
  family = var.boot_disk.image_family
}

locals {
  # Собираем объект явно, чтобы в модуль ушла ровно та структура,
  # которую он объявил в своей переменной boot_disk.
  boot_disk = {
    image_id    = coalesce(var.boot_disk.image_id, one(data.yandex_compute_image.boot[*].id))
    size_gb     = var.boot_disk.size_gb
    type        = var.boot_disk.type
    auto_delete = var.boot_disk.auto_delete
  }
}

module "vm" {
  source = "../../modules/vm"

  # Количество ВМ и их размещение целиком определяется картой nodes из .tfvars.
  for_each = var.nodes

  environment = var.environment
  folder_id   = var.folder_id

  name        = "${var.name_prefix}-${each.key}"
  description = "ВМ окружения ${var.environment}, узел ${each.key}"
  zone        = each.value.zone
  subnet_id   = each.value.subnet_id

  platform_id   = var.platform_id
  cores         = var.cores
  memory_gb     = var.memory_gb
  core_fraction = var.core_fraction
  preemptible   = var.preemptible

  boot_disk  = local.boot_disk
  data_disks = var.data_disks

  nat                = var.nat
  security_group_ids = var.security_group_ids

  ssh_user = var.ssh_user
  # Ключ читается с диска: в репозитории и в state лежит только публичная часть.
  ssh_public_key = file(pathexpand(var.ssh_public_key_path))

  user_data                 = var.user_data
  serial_port_enable        = var.serial_port_enable
  allow_stopping_for_update = var.allow_stopping_for_update
  allow_recreate            = var.allow_recreate

  labels = var.labels
}
