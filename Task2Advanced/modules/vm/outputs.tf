output "id" {
  description = "ID созданной виртуальной машины."
  value       = yandex_compute_instance.this.id
}

output "name" {
  description = "Имя виртуальной машины."
  value       = yandex_compute_instance.this.name
}

output "fqdn" {
  description = "Внутреннее DNS-имя виртуальной машины."
  value       = yandex_compute_instance.this.fqdn
}

output "zone" {
  description = "Зона доступности, в которой размещена ВМ."
  value       = yandex_compute_instance.this.zone
}

output "folder_id" {
  description = "Каталог, в котором создана ВМ."
  value       = yandex_compute_instance.this.folder_id
}

output "internal_ip" {
  description = "Внутренний IPv4-адрес ВМ."
  value       = yandex_compute_instance.this.network_interface[0].ip_address
}

output "external_ip" {
  description = "Публичный IPv4-адрес ВМ. null, если NAT выключен."
  value       = var.nat ? yandex_compute_instance.this.network_interface[0].nat_ip_address : null
}

output "subnet_id" {
  description = "ID подсети, к которой подключена ВМ."
  value       = yandex_compute_instance.this.network_interface[0].subnet_id
}

output "boot_disk_id" {
  description = "ID загрузочного диска."
  value       = yandex_compute_instance.this.boot_disk[0].disk_id
}

output "data_disk_ids" {
  description = "Соответствие 'имя подключаемого диска => ID диска'."
  value       = { for name, disk in yandex_compute_disk.data : name => disk.id }
}

output "data_disks" {
  description = "Подробности по подключаемым дискам: ID, размер, тип и путь к устройству внутри ВМ."
  value = {
    for name, disk in yandex_compute_disk.data : name => {
      id          = disk.id
      name        = disk.name
      size_gb     = disk.size
      type        = disk.type
      device_path = "/dev/disk/by-id/virtio-${name}"
    }
  }
}

output "resources" {
  description = "Фактическая конфигурация вычислительных ресурсов ВМ."
  value = {
    platform_id   = yandex_compute_instance.this.platform_id
    cores         = yandex_compute_instance.this.resources[0].cores
    memory_gb     = yandex_compute_instance.this.resources[0].memory
    core_fraction = yandex_compute_instance.this.resources[0].core_fraction
    preemptible   = var.preemptible
  }
}

output "labels" {
  description = "Итоговый набор меток, применённых к ВМ и дискам."
  value       = yandex_compute_instance.this.labels
}

output "ssh_command" {
  description = "Готовая команда подключения. Для ВМ без публичного IP — подключение по внутреннему адресу (через bastion/VPN)."
  value = var.nat ? (
    "ssh ${var.ssh_user}@${yandex_compute_instance.this.network_interface[0].nat_ip_address}"
    ) : (
    "ssh ${var.ssh_user}@${yandex_compute_instance.this.network_interface[0].ip_address}  # доступ только из внутренней сети"
  )
}
