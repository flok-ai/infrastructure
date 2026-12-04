# ==================
#  Persistent Grants
# ==================
#

# ==================
#  GitHub Workflows
# ==================

resource "azurerm_role_assignment" "github_agent_images_acr_push" {
  role_definition_name = "AcrPush"
  scope                = var.container_registry_id
  principal_id         = azurerm_user_assigned_identity.github_agent_images_mi.principal_id
}

resource "azurerm_role_assignment" "github_platform_services_acr_push" {
  role_definition_name = "AcrPush"
  scope                = var.container_registry_id
  principal_id         = azurerm_user_assigned_identity.github_platform_services_mi.principal_id
}

# =============
# Control Plane
# =============
# Exported identity outputs wait for these grants before cluster creation.

# Required to assign the user-assigned kubelet identity to nodes
resource "azurerm_role_assignment" "control_plane_on_kubelet_mi" {
  role_definition_name = "Managed Identity Operator"
  scope                = azurerm_user_assigned_identity.kubelet_mi.id
  principal_id         = azurerm_user_assigned_identity.control_plane_mi.principal_id
}

# Bring-your-own subnet: join nodes to it
resource "azurerm_role_assignment" "control_plane_on_nodes_subnet" {
  role_definition_name = "Network Contributor"
  scope                = var.aks_nodes_subnet_id
  principal_id         = azurerm_user_assigned_identity.control_plane_mi.principal_id
}

# Egress IP lives in the networking resource group, outside the node resource group
resource "azurerm_role_assignment" "control_plane_on_egress_ip" {
  role_definition_name = "Network Contributor"
  scope                = var.egress_ip_id
  principal_id         = azurerm_user_assigned_identity.control_plane_mi.principal_id
}

# =======
# Kubelet
# =======

resource "azurerm_role_assignment" "kubelet_acr_pull" {
  role_definition_name = "AcrPull"
  scope                = var.container_registry_id
  principal_id         = azurerm_user_assigned_identity.kubelet_mi.principal_id
}

# ===================
# Workload Identities
# ===================
# Postgres access (platform-services, argo) is not Azure RBAC - database roles via SQL, see docs/deployment.md.

# Platform services - read/write blobs in the artifacts container only
resource "azurerm_role_assignment" "platform_service_contributor_on_artifacts" {
  role_definition_name = "Storage Blob Data Contributor"
  scope                = var.artifacts_container_id
  principal_id         = azurerm_user_assigned_identity.workloads["platform-services"].principal_id
}

# Platform services - sign user delegation SAS URLs handed to agents.
# Delegation key is requested at account level; the SAS can never exceed the
# container-scoped Data Contributor grant above.
resource "azurerm_role_assignment" "platform_services_delegator_on_artifacts" {
  role_definition_name = "Storage Blob Delegator"
  scope                = var.artifacts_storage_account_id
  principal_id         = azurerm_user_assigned_identity.workloads["platform-services"].principal_id
}

# Argo artifact repository. Workflow step pods (Argo executor) are NOT granted access -
# agent pods get no cloud identity (ADR-003).

# Controller - writes and garbage-collects
resource "azurerm_role_assignment" "argo_controller_on_blob" {
  role_definition_name = "Storage Blob Data Contributor"
  scope                = var.argo_container_id
  principal_id         = azurerm_user_assigned_identity.workloads["argo-workflow-controller"].principal_id
}

# Server - reads for the UI
resource "azurerm_role_assignment" "argo_server_on_blob" {
  role_definition_name = "Storage Blob Data Reader"
  scope                = var.argo_container_id
  principal_id         = azurerm_user_assigned_identity.workloads["argo-server"].principal_id
}

# Token broker - read the GitHub App private key
resource "azurerm_role_assignment" "token_broker_on_kv" {
  role_definition_name = "Key Vault Secrets User"
  scope                = "${var.key_vault_id}/secrets/${var.key_vault_secret_names.token_broker_gh_app_private_key}"
  principal_id         = azurerm_user_assigned_identity.workloads["gh-token-broker"].principal_id
}

# Platform services - viewer OAuth secrets.
resource "azurerm_role_assignment" "platform_services_on_viewer_oauth_client_id" {
  role_definition_name = "Key Vault Secrets User"
  scope                = "${var.key_vault_id}/secrets/${var.key_vault_secret_names.viewer_github_oauth_client_id}"
  principal_id         = azurerm_user_assigned_identity.workloads["platform-services"].principal_id
}

resource "azurerm_role_assignment" "platform_services_on_viewer_oauth_client_secret" {
  role_definition_name = "Key Vault Secrets User"
  scope                = "${var.key_vault_id}/secrets/${var.key_vault_secret_names.viewer_github_oauth_client_secret}"
  principal_id         = azurerm_user_assigned_identity.workloads["platform-services"].principal_id
}

resource "azurerm_role_assignment" "platform_services_on_viewer_session_password" {
  role_definition_name = "Key Vault Secrets User"
  scope                = "${var.key_vault_id}/secrets/${var.key_vault_secret_names.viewer_session_password}"
  principal_id         = azurerm_user_assigned_identity.workloads["platform-services"].principal_id
}

# #26 retains the existing coder-only signing-key grant.
resource "azurerm_role_assignment" "coder_on_gpg_key" {
  role_definition_name = "Key Vault Secrets User"
  scope                = "${var.key_vault_id}/secrets/${var.key_vault_secret_names.agent_gpg_private_key}"
  principal_id         = azurerm_user_assigned_identity.workloads["coder"].principal_id
}

# Grants stay per secret (#26). The shared GitHub PAT was retired in #38: agents get
# short-lived GitHub tokens from the broker. Map keys keep existing resource addresses.
resource "azurerm_role_assignment" "coder_on_agent_secrets" {
  for_each = {
    ai_gateway = var.key_vault_secret_names.vercel_ai_gateway_api_key
  }
  role_definition_name = "Key Vault Secrets User"
  scope                = "${var.key_vault_id}/secrets/${each.value}"
  principal_id         = azurerm_user_assigned_identity.workloads["coder"].principal_id
}

resource "azurerm_role_assignment" "planner_on_agent_secrets" {
  for_each = {
    ai_gateway = var.key_vault_secret_names.vercel_ai_gateway_api_key
  }
  role_definition_name = "Key Vault Secrets User"
  scope                = "${var.key_vault_id}/secrets/${each.value}"
  principal_id         = azurerm_user_assigned_identity.workloads["planner"].principal_id
}

# Reviewer needs only the gateway key (#46).
resource "azurerm_role_assignment" "reviewer_on_ai_gateway_key" {
  role_definition_name = "Key Vault Secrets User"
  scope                = "${var.key_vault_id}/secrets/${var.key_vault_secret_names.vercel_ai_gateway_api_key}"
  principal_id         = azurerm_user_assigned_identity.workloads["reviewer"].principal_id
}

resource "azurerm_role_assignment" "github_broker_acr_push" {
  role_definition_name = "AcrPush"
  scope                = var.container_registry_id
  principal_id         = azurerm_user_assigned_identity.github_broker_mi.principal_id
}

# Release tagging uses server-side import, which AcrPush does not authorize.
resource "azurerm_role_assignment" "github_broker_acr_import" {
  role_definition_name = "Container Registry Data Importer and Data Reader"
  scope                = var.container_registry_id
  principal_id         = azurerm_user_assigned_identity.github_broker_mi.principal_id
}
