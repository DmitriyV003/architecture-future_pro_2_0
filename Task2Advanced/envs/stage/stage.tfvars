###############################################################################
# Окружение STAGE — форма стенда.
# Идентификаторы облака и секреты приходят из переменных CI (TF_VAR_*).
###############################################################################

environment  = "stage"
default_zone = "ru-central1-a"
name_prefix  = "future-stg-app"

# Два узла в двух зонах: проверяем переживание потери зоны.
nodes = {
  "a1" = { zone = "ru-central1-a" }
  "b1" = { zone = "ru-central1-b" }
}

# --- Вычислительные ресурсы -------------------------------------------------
platform_id   = "standard-v3"
cores         = 4
memory_gb     = 8
core_fraction = 100
preemptible   = false

# --- Диски ------------------------------------------------------------------
boot_disk = {
  image_family = "ubuntu-2204-lts"
  size_gb      = 40
  type         = "network-ssd"
  auto_delete  = true
}

data_disks = [
  {
    name    = "data"
    size_gb = 200
    type    = "network-ssd"
  },
  {
    name    = "logs"
    size_gb = 100
    type    = "network-hdd"
  }
]

# --- Сеть и доступ ----------------------------------------------------------
nat      = true
ssh_user = "ubuntu"

serial_port_enable        = false
allow_stopping_for_update = true
allow_recreate            = true

# --- Метки ------------------------------------------------------------------
labels = {
  owner       = "platform-team"
  cost-center = "qa"
  tier        = "preprod"
}
