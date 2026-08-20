###############################################################################
# Окружение DEV — стенд разработки.
# Приоритет: минимальная стоимость. Прерываемые ВМ, 20% vCPU, HDD-диски,
# один узел, публичный IP для быстрого доступа разработчиков.
###############################################################################

cloud_id     = "b1gxxxxxxxxxxxxxxxxx" # заменить на ID своего облака
folder_id    = "b1gdevxxxxxxxxxxxxxx" # отдельный каталог под dev
default_zone = "ru-central1-a"

environment = "dev"
name_prefix = "future-dev-app"

# Один узел: отказоустойчивость на dev не требуется.
nodes = {
  "a1" = {
    zone      = "ru-central1-a"
    subnet_id = "e9bdevsubnetaxxxxxxx" # заменить на ID своей подсети в ru-central1-a
  }
}

# --- Вычислительные ресурсы -------------------------------------------------
platform_id   = "standard-v3"
cores         = 2
memory_gb     = 4
core_fraction = 20   # прерываемая, гарантировано 20% vCPU — самый дешёвый вариант
preemptible   = true # ВМ останавливается через 24 часа, для dev допустимо

# --- Диски ------------------------------------------------------------------
boot_disk = {
  image_family = "ubuntu-2204-lts" # на dev допустим плавающий образ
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
nat                = true # публичный IP: разработчики ходят напрямую
security_group_ids = ["enpdevsgxxxxxxxxxxxx"]

ssh_user            = "ubuntu"
ssh_public_key_path = "~/.ssh/id_ed25519.pub"

serial_port_enable        = true # удобно при отладке cloud-init
allow_stopping_for_update = true
allow_recreate            = true # dev-стенд должен пересоздаваться без препятствий

# --- Метки ------------------------------------------------------------------
labels = {
  owner       = "platform-team"
  cost-center = "rnd"
  tier        = "sandbox"
}
