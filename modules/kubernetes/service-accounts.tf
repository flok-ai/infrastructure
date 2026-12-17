# ==================
#  Service Accounts
# ==================

# Platform services - workload identity
# -------------------------------------
# Pods also need the label `azure.workload.identity/use: "true"` - set in their own manifests.

locals {
  federated_service_accounts = merge([
    for key, wi in var.workload_identities : {
      for sa in wi.service_accounts : "${wi.namespace}/${sa}" => {
        identity  = key
        namespace = wi.namespace
        name      = sa
      }
    }
  ]...)

  # Preserve Kubernetes access at the existing addresses. Foreman is defined here, not in
  # var.workload_identities, so its gateway-key identity (#79) annotates the same resource.
  platform_service_accounts = merge(
    local.federated_service_accounts,
    {
      "${var.agents_namespace}/foreman" = {
        identity  = contains(keys(var.trusted_step_secret_provider_class_names), "foreman") ? "foreman" : null
        namespace = var.agents_namespace
        name      = "foreman"
      }
    },
    {
      for name in ["argo-workflow-controller", "argo-server"] : "${var.argo_namespace}/${name}" => {
        identity  = null
        namespace = var.argo_namespace
        name      = name
      }
    },
  )
}

resource "kubernetes_service_account_v1" "platform" {
  for_each = local.platform_service_accounts

  metadata {
    name      = each.value.name
    namespace = kubernetes_namespace_v1.ns[each.value.namespace].metadata[0].name
    annotations = each.value.identity == null ? {} : {
      "azure.workload.identity/client-id" = var.workload_client_ids[each.value.identity]
    }
  }
}

# run-reporter: identity of Argo's onExit hook (the exit handler that runs
# after every Workflow, including failed and timed-out ones). Trusted step
# like foreman, written by the human developer, not an agent.
# Platform-services allows it only to report a run's final status, once
# (POST /api/runs/report). No Kubernetes API access. Its only Azure identity
# reads the AI gateway key (#79).
resource "kubernetes_service_account_v1" "run_reporter" {
  metadata {
    name      = "run-reporter"
    namespace = kubernetes_namespace_v1.ns[var.agents_namespace].metadata[0].name
    annotations = contains(keys(var.trusted_step_secret_provider_class_names), "run-reporter") ? {
      "azure.workload.identity/client-id" = var.workload_client_ids["run-reporter"]
    } : {}
  }

  automount_service_account_token = false
}

# Agents - approved secret-read identities (#26, #46)
# --------------------------
# ServiceAccount = role, pod = run (ADR-003).
# No automounted API token. Broker auth uses a projected token with audience `token-broker`.
# Pods mounting CSI secrets opt into Azure workload identity in their manifests.

resource "kubernetes_service_account_v1" "agents" {
  for_each = toset(var.agent_roles)

  metadata {
    name      = each.value
    namespace = kubernetes_namespace_v1.ns[var.agents_namespace].metadata[0].name
    annotations = contains(keys(var.agent_secret_provider_class_names), each.value) ? {
      "azure.workload.identity/client-id" = var.workload_client_ids[each.value]
    } : {}
  }

  automount_service_account_token = false
}
