# =====================
#  Workload Identities
# =====================
# Platform services plus the approved agent and trusted step secret-read exceptions (#26, #46, #79).
# one federated credential per Kubernetes ServiceAccount it runs as.

locals {
  federated_credentials = merge([
    for key, wi in var.workload_identities : {
      for sa in wi.service_accounts : "${key}/${sa}" => {
        identity        = key
        namespace       = wi.namespace
        service_account = sa
      }
    }
  ]...)
}

resource "azurerm_federated_identity_credential" "workloads" {
  for_each                  = local.federated_credentials
  name                      = "${each.value.namespace}-${each.value.service_account}"
  user_assigned_identity_id = var.workload_identity_ids[each.value.identity]
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = azurerm_kubernetes_cluster.aks.oidc_issuer_url
  subject                   = "system:serviceaccount:${each.value.namespace}:${each.value.service_account}"
}
