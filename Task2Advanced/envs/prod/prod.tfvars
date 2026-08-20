###############################################################################
# Окружение PROD — форма стенда.
# Идентификаторы облака и секреты приходят из переменных CI (TF_VAR_*).
###############################################################################

environment  = "prod"
default_zone = "ru-central1-a"
name_prefix  = "future-prd-app"

# Три узла в трёх зонах доступности.
nodes = {
  "a1" = { zone = "ru-central1-a" }
  "b1" = { zone = "ru-central1-b" }
  "d1" = { zone = "ru-central1-d" }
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
  # изменение, а не побочный эффект очередного apply.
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
nat      = false # публичных IP в продуктиве нет: доступ через bastion / VPN
ssh_user = "ubuntu"

serial_port_enable        = false
allow_stopping_for_update = false
allow_recreate            = false

# --- Метки ------------------------------------------------------------------
labels = {
  owner       = "platform-team"
  cost-center = "production"
  tier        = "critical"
  compliance  = "pci-dss"
}
