# =======================================
# Platform Services Caller Authentication
# =======================================
# TokenReview is cluster-scoped; auth-delegator would also grant SubjectAccessReview.
resource "kubernetes_cluster_role_v1" "platform_services" {
  metadata {
    name = "platform-services"
  }
  rule {
    api_groups = ["authentication.k8s.io"]
    resources  = ["tokenreviews"]
    verbs      = ["create"]
  }
}

resource "kubernetes_cluster_role_binding_v1" "platform_services" {
  metadata {
    name = "platform-services"
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = kubernetes_cluster_role_v1.platform_services.metadata[0].name
  }
  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account_v1.platform["${var.platform_namespace}/platform-services"].metadata[0].name
    namespace = kubernetes_namespace_v1.ns[var.platform_namespace].metadata[0].name
  }
}

# Platform services look up the bound pod to verify the caller identity.
resource "kubernetes_role_v1" "platform_services" {
  metadata {
    name      = "platform-services"
    namespace = kubernetes_namespace_v1.ns[var.agents_namespace].metadata[0].name
  }
  rule {
    api_groups = [""]
    resources  = ["pods"]
    verbs      = ["get"]
  }
}

resource "kubernetes_role_binding_v1" "platform_services" {
  metadata {
    name      = "platform-services"
    namespace = kubernetes_namespace_v1.ns[var.agents_namespace].metadata[0].name
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = kubernetes_role_v1.platform_services.metadata[0].name
  }
  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account_v1.platform["${var.platform_namespace}/platform-services"].metadata[0].name
    namespace = kubernetes_namespace_v1.ns[var.platform_namespace].metadata[0].name
  }
}

# ==============================
# Platform Services Secret Mount
# ==============================
# CSI reads the value at pod mount time; Terraform manages references only.
resource "kubernetes_manifest" "platform_services_secrets" {
  manifest = {
    apiVersion = "secrets-store.csi.x-k8s.io/v1"
    kind       = "SecretProviderClass"
    metadata = {
      name      = var.platform_services_secret_provider_class_name
      namespace = kubernetes_namespace_v1.ns[var.platform_namespace].metadata[0].name
    }
    spec = {
      provider = "azure"
      parameters = {
        usePodIdentity = "false"
        clientID       = var.workload_client_ids["platform-services"]
        keyvaultName   = var.key_vault_name
        tenantId       = var.key_vault_tenant_id
        objects = yamlencode({
          array = [
            yamlencode({
              objectName    = var.key_vault_secret_names.viewer_github_oauth_client_id
              objectType    = "secret"
              objectVersion = ""
            }),
            yamlencode({
              objectName    = var.key_vault_secret_names.viewer_github_oauth_client_secret
              objectType    = "secret"
              objectVersion = ""
            }),
            yamlencode({
              objectName    = var.key_vault_secret_names.viewer_session_password
              objectType    = "secret"
              objectVersion = ""
            }),
          ]
        })
      }
    }
  }
}
