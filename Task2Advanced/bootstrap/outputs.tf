output "state_buckets" {
  description = "Бакеты состояния по окружениям — подставляются в envs/<env>/backend.hcl."
  value       = { for env, b in yandex_storage_bucket.tfstate : env => b.bucket }
}

output "kms_key_ids" {
  description = "ID ключей шифрования состояния по окружениям."
  value       = { for env, k in yandex_kms_symmetric_key.tfstate : env => k.id }
}

output "apply_service_account_ids" {
  description = "ID сервисных аккаунтов для terraform apply."
  value       = { for env, sa in yandex_iam_service_account.apply : env => sa.id }
}

output "plan_service_account_ids" {
  description = "ID сервисных аккаунтов для terraform plan (только чтение)."
  value       = { for env, sa in yandex_iam_service_account.plan : env => sa.id }
}

# Ключи доступа помечены sensitive: в логах и в выводе plan/apply они не появятся.
# Забирать их нужно точечно:
#   terraform output -json apply_access_keys | jq -r '.dev.secret_key'
# и сразу класть в секреты GitHub Environments, после чего удалять локальное
# состояние bootstrap либо переносить его в зашифрованный бакет.
output "apply_access_keys" {
  description = "Статические ключи доступа сервисных аккаунтов apply (для backend'а)."
  sensitive   = true
  value = {
    for env, key in yandex_iam_service_account_static_access_key.apply : env => {
      access_key = key.access_key
      secret_key = key.secret_key
    }
  }
}

output "plan_access_keys" {
  description = "Статические ключи доступа сервисных аккаунтов plan."
  sensitive   = true
  value = {
    for env, key in yandex_iam_service_account_static_access_key.plan : env => {
      access_key = key.access_key
      secret_key = key.secret_key
    }
  }
}

output "github_secrets_checklist" {
  description = "Какие секреты и в каком GitHub Environment должны быть заведены."
  value = {
    for env in keys(var.environments) : env => {
      environment = env
      secrets = [
        "YC_CLOUD_ID",
        "YC_FOLDER_ID",
        "TF_STATE_ACCESS_KEY  (из apply_access_keys / plan_access_keys)",
        "TF_STATE_SECRET_KEY  (из apply_access_keys / plan_access_keys)",
        "YC_SA_KEY_JSON       (авторизованный ключ SA для провайдера)",
      ]
    }
  }
}
