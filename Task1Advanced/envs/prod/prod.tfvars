###############################################################################
# Окружение PROD — продуктив.
# Приоритеты: отказоустойчивость (три зоны), воспроизводимость (фиксированный
# образ), безопасность (без публичных IP), защита данных от случайного удаления.
###############################################################################

cloud_id     = "b1gxxxxxxxxxxxxxxxxx"
folder_id    = "b1gprdxxxxxxxxxxxxxx" # отдельный каталог под prod
default_zone = "ru-central1-a"

environment = "prod"
name_prefix = "future-prd-app"

# Три узла в трёх зонах доступности: потеря зоны не выводит сервис из строя.
nodes = {
  "a1" = {
    zone      = "ru-central1-a"
    subnet_id = "e9bprdsubnetaxxxxxxx"
  }
  "b1" = {
    zone      = "ru-central1-b"
    subnet_id = "e2lprdsubnetbxxxxxxx"
  }
  "d1" = {
    zone      = "ru-central1-d"
    subnet_id = "fl8prdsubnetdxxxxxxx"
  }
}

# --- Вычислительные ресурсы -------------------------------------------------
platform_id   = "standard-v3"
cores         = 8
memory_gb     = 32
core_fraction = 100
preemptible   = false

# --- Диски ------------------------------------------------------------------
boot_disk = {
  # В prod образ зафиксирован по ID: обновление ОС — отдельное осознанное
  # изменение, а не побочный эффект очередного terraform apply.
  image_id    = "fd8produbuntu2204xxx"
  size_gb     = 60
  type        = "network-ssd"
  auto_delete = true
}

data_disks = [
  {
    name    = "data"
    size_gb = 1024
    type    = "network-ssd"
  },
  {
    name    = "logs"
    size_gb = 256
    type    = "network-ssd"
  }
]

# --- Сеть и доступ ----------------------------------------------------------
nat                = false # публичных IP в продуктиве нет: доступ через bastion / VPN
security_group_ids = ["enpprdsgxxxxxxxxxxxx"]

ssh_user            = "ubuntu"
ssh_public_key_path = "~/.ssh/id_ed25519_prod.pub"

serial_port_enable        = false # серийная консоль закрыта: требование ИБ
allow_stopping_for_update = false # перезапуск ВМ — только через окно обслуживания
allow_recreate            = false # план с пересозданием ВМ падает с ошибкой

# --- Метки ------------------------------------------------------------------
labels = {
  owner       = "platform-team"
  cost-center = "production"
  tier        = "critical"
  compliance  = "pci-dss"
}
