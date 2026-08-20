###############################################################################
# Окружение STAGE — предпрод, повторяет prod по типу ресурсов, но меньше по объёму.
# Приоритет: достоверность нагрузочных и приёмочных тестов при умеренной цене.
###############################################################################

cloud_id     = "b1gxxxxxxxxxxxxxxxxx"
folder_id    = "b1gstgxxxxxxxxxxxxxx" # отдельный каталог под stage
default_zone = "ru-central1-a"

environment = "stage"
name_prefix = "future-stg-app"

# Два узла в двух зонах: проверяем, что приложение переживает потерю зоны.
nodes = {
  "a1" = {
    zone      = "ru-central1-a"
    subnet_id = "e9bstgsubnetaxxxxxxx"
  }
  "b1" = {
    zone      = "ru-central1-b"
    subnet_id = "e2lstgsubnetbxxxxxxx"
  }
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
nat                = true # публичный IP нужен QA и внешним тест-раннерам
security_group_ids = ["enpstgsgxxxxxxxxxxxx"]

ssh_user            = "ubuntu"
ssh_public_key_path = "~/.ssh/id_ed25519.pub"

serial_port_enable        = false
allow_stopping_for_update = true
allow_recreate            = true

# --- Метки ------------------------------------------------------------------
labels = {
  owner       = "platform-team"
  cost-center = "qa"
  tier        = "preprod"
}
