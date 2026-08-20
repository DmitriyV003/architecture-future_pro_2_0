###############################################################################
# Дымовой тест backend'а.
#
# Конфигурация намеренно не создаёт облачных ресурсов: её единственная задача —
# доказать, что состояние уходит в S3-совместимое хранилище и что механизм
# блокировки работает. Запускается против локального MinIO, но той же
# командой и с тем же набором опций backend'а, что и облачные окружения.
#
#   terraform -chdir=local-dev/smoke init -backend-config=../backend-smoke.hcl
#   terraform -chdir=local-dev/smoke apply -auto-approve
#
###############################################################################

terraform {
  required_version = ">= 1.10.0"

  backend "s3" {}
}

variable "marker" {
  description = "Произвольная метка, чтобы состояние менялось между запусками."
  type        = string
  default     = "smoke"
}

resource "terraform_data" "state_probe" {
  input = var.marker
}

output "state_probe" {
  description = "Значение, записанное в удалённое состояние."
  value       = terraform_data.state_probe.output
}
