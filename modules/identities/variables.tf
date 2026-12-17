variable "name" {
  type        = string
  description = "Base name for all resources."
}

variable "location" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}

# From networking module
# ----------------------

variable "aks_nodes_subnet_id" {
  type = string
}

variable "egress_ip_id" {
  type = string
}

# From shared module
# ------------------

variable "container_registry_id" {
  type = string
}

variable "key_vault_id" {
  type = string
}

variable "artifacts_container_id" {
  type = string
}

variable "artifacts_storage_account_id" {
  type        = string
  description = "Scope for Storage Blob Delegator - user delegation keys are account-level."
}

# Workload identities
# -------------------

variable "workload_identities" {
  type        = set(string)
  description = "Workload identity names, including the approved agent and trusted step secret-read identities (#26, #46, #79)."

  validation {
    condition     = alltrue([for k in ["platform-services", "gh-token-broker", "coder", "planner", "reviewer"] : contains(var.workload_identities, k)])
    error_message = "Must include platform-services, gh-token-broker, coder, planner and reviewer because grants reference them."
  }
}

variable "trusted_step_identities" {
  type        = set(string)
  description = "Trusted step identities that read only the AI gateway key (#79)."

  validation {
    condition     = alltrue([for k in var.trusted_step_identities : contains(var.workload_identities, k)])
    error_message = "Every trusted step identity must be in workload_identities."
  }
}

variable "key_vault_secret_names" {
  type = object({
    token_broker_gh_app_private_key = string
    agent_gpg_private_key           = string
    vercel_ai_gateway_api_key       = string
    github_oauth_client_id          = string
    github_oauth_client_secret      = string
    session_password                = string
  })
  description = "Existing Key Vault secret names for secret-scoped grants and CSI mounts. Values are populated outside Terraform."
}
