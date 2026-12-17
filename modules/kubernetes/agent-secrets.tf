# =====================
# Agent Secret Mounts
# =====================
# CSI reads the value at pod mount time; Terraform manages references only.
locals {
  agent_secret_names = {
    coder = [
      var.key_vault_secret_names.agent_gpg_private_key,
      var.key_vault_secret_names.vercel_ai_gateway_api_key,
    ]
    planner = [
      var.key_vault_secret_names.vercel_ai_gateway_api_key,
    ]
    reviewer = [
      var.key_vault_secret_names.vercel_ai_gateway_api_key,
    ]
  }
}

resource "kubernetes_manifest" "agent_secrets" {
  for_each = var.agent_secret_provider_class_names

  manifest = {
    apiVersion = "secrets-store.csi.x-k8s.io/v1"
    kind       = "SecretProviderClass"
    metadata = {
      name      = each.value
      namespace = kubernetes_namespace_v1.ns[var.agents_namespace].metadata[0].name
    }
    spec = {
      provider = "azure"
      parameters = {
        usePodIdentity = "false"
        clientID       = var.workload_client_ids[each.key]
        keyvaultName   = var.key_vault_name
        tenantId       = var.key_vault_tenant_id
        objects = yamlencode({
          array = [for secret_name in local.agent_secret_names[each.key] : yamlencode({
            objectName    = secret_name
            objectType    = "secret"
            objectVersion = ""
          })]
        })
      }
    }
  }
}

# ==========================
# Trusted Step Secret Mounts
# ==========================
# Foreman and run-reporter call the gateway once per run for a TL;DR (#79). The call
# has no tools and a length cap, so these classes hold the gateway key and nothing else.

resource "kubernetes_manifest" "trusted_step_secrets" {
  for_each = var.trusted_step_secret_provider_class_names

  manifest = {
    apiVersion = "secrets-store.csi.x-k8s.io/v1"
    kind       = "SecretProviderClass"
    metadata = {
      name      = each.value
      namespace = kubernetes_namespace_v1.ns[var.agents_namespace].metadata[0].name
    }
    spec = {
      provider = "azure"
      parameters = {
        usePodIdentity = "false"
        clientID       = var.workload_client_ids[each.key]
        keyvaultName   = var.key_vault_name
        tenantId       = var.key_vault_tenant_id
        objects = yamlencode({
          array = [yamlencode({
            objectName    = var.key_vault_secret_names.vercel_ai_gateway_api_key
            objectType    = "secret"
            objectVersion = ""
          })]
        })
      }
    }
  }
}
