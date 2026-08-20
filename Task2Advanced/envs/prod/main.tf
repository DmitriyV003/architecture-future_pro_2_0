###############################################################################
# Стек окружения. Код одинаков для dev/stage/prod: расходятся <env>.tfvars,
# backend.hcl и набор секретов CI.
###############################################################################

data "yandex_compute_image" "boot" {
  count  = var.boot_disk.image_family == null ? 0 : 1
  family = var.boot_disk.image_family
}

locals {
  boot_disk = {
    image_id    = coalesce(var.boot_disk.image_id, one(data.yandex_compute_image.boot[*].id))
    size_gb     = var.boot_disk.size_gb
    type        = var.boot_disk.type
    auto_delete = var.boot_disk.auto_delete
  }
}

module "vm" {
  source = "../../modules/vm"

  for_each = var.nodes

  environment = var.environment
  folder_id   = var.folder_id

  name        = "${var.name_prefix}-${each.key}"
  description = "ВМ окружения ${var.environment}, узел ${each.key}"
  zone        = each.value.zone

  # Идентификатор подсети приходит из переменной CI, а не из закоммиченного файла.
  subnet_id = var.subnet_ids[each.key]

  platform_id   = var.platform_id
  cores         = var.cores
  memory_gb     = var.memory_gb
  core_fraction = var.core_fraction
  preemptible   = var.preemptible

  boot_disk  = local.boot_disk
  data_disks = var.data_disks

  nat                = var.nat
  security_group_ids = var.security_group_ids

  ssh_user       = var.ssh_user
  ssh_public_key = var.ssh_public_key

  user_data                 = var.user_data
  serial_port_enable        = var.serial_port_enable
  allow_stopping_for_update = var.allow_stopping_for_update
  allow_recreate            = var.allow_recreate

  labels = var.labels
}
