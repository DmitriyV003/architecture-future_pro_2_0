###############################################################################
# Окружение DEV — форма стенда.
#
# Здесь нет ни одного идентификатора конкретного облака и ни одного секрета:
# cloud_id, folder_id, subnet_ids, security_group_ids и SSH-ключ приходят
# из переменных CI (TF_VAR_*). Этот файл безопасно ревьюить в pull request.
###############################################################################

environment  = "dev"
default_zone = "ru-central1-a"
name_prefix  = "future-dev-app"

# Один узел: отказоустойчивость на dev не требуется.
nodes = {
  "a1" = { zone = "ru-central1-a" }
}

# --- Вычислительные ресурсы -------------------------------------------------
platform_id   = "standard-v3"
cores         = 2
memory_gb     = 4
core_fraction = 20
preemptible   = true

# --- Диски ------------------------------------------------------------------
boot_disk = {
  image_family = "ubuntu-2204-lts"
  size_gb      = 20
  type         = "network-hdd"
  auto_delete  = true
}

data_disks = [
  {
    name    = "data"
    size_gb = 50
    type    = "network-hdd"
  }
]

# --- Сеть и доступ ----------------------------------------------------------
nat      = true
ssh_user = "ubuntu"

serial_port_enable        = true
allow_stopping_for_update = true
allow_recreate            = true

# --- Метки ------------------------------------------------------------------
labels = {
  owner       = "platform-team"
  cost-center = "rnd"
  tier        = "sandbox"
}
