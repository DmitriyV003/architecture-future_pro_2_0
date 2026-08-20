# Тот же backend "s3", что и в облаке, но с эндпоинтом локального MinIO.
# Отличий от envs/stage/backend.hcl ровно два: адрес эндпоинта и path-style
# адресация (MinIO не умеет virtual-hosted-style без DNS-обвязки).
bucket = "future20-tfstate-stage"
key    = "vm-stack/terraform.tfstate"
region = "ru-central1"

endpoints = {
  s3 = "http://127.0.0.1:9000"
}

use_path_style = true
use_lockfile   = true

skip_region_validation      = true
skip_credentials_validation = true
skip_requesting_account_id  = true
skip_metadata_api_check     = true
skip_s3_checksum            = true
