output "environment" {
  description = "Окружение, к которому относится состояние."
  value       = var.environment
}

output "instances" {
  description = "Сводка по созданным ВМ: идентификаторы, адреса, диски."
  value = {
    for key, vm in module.vm : key => {
      id            = vm.id
      name          = vm.name
      fqdn          = vm.fqdn
      zone          = vm.zone
      internal_ip   = vm.internal_ip
      external_ip   = vm.external_ip
      boot_disk_id  = vm.boot_disk_id
      data_disk_ids = vm.data_disk_ids
      resources     = vm.resources
    }
  }
}

output "instance_ids" {
  description = "Плоский список ID виртуальных машин."
  value       = [for vm in module.vm : vm.id]
}

output "internal_ips" {
  description = "Внутренние IP-адреса ВМ: 'ключ узла => адрес'."
  value       = { for key, vm in module.vm : key => vm.internal_ip }
}

output "external_ips" {
  description = "Публичные IP-адреса ВМ. Пусто, если NAT выключен."
  value       = { for key, vm in module.vm : key => vm.external_ip if vm.external_ip != null }
}

output "ssh_commands" {
  description = "Команды подключения к каждой ВМ."
  value       = { for key, vm in module.vm : key => vm.ssh_command }
}
