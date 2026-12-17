# ======
#  Core
# ======

variable "name" {
  type        = string
  description = "Base name for all resources, e.g. `ai-sdlc`."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,8}[a-z0-9]$", var.name))
    error_message = "Use 2-10 lowercase letters, digits or dashes; start with a letter and end with a letter or digit."
  }
}

variable "suffix" {
  type        = string
  description = "Fixed suffix for globally unique names. Empty = random 4-character suffix, kept in state."
  default     = ""
}

variable "location" {
  type        = string
  description = "Azure region for all resources."
}

variable "default_tags" {
  type = map(string)
}

# ==============
#  Admin Access
# ==============

variable "admin_ip_ranges" {
  type        = list(string)
  description = "CIDRs allowed through Key Vault, Storage and Postgres firewalls, e.g. the admin's home IP as x.x.x.x/32. Empty = only the cluster."
  default     = []
}

variable "temporary_public_access" {
  type        = bool
  description = "Temporarily allow any public IPv4 source to reach Key Vault, Storage and PostgreSQL. Restore false and apply to reinstate network restrictions."
  default     = false
}

# ============
#  Networking
# ============

variable "vnet_address_space" {
  type = list(string)
}

variable "aks_nodes_address_prefixes" {
  type = list(string)
}

variable "firewall_address_prefixes" {
  type        = list(string)
  description = "Reserved for Azure Firewall. Subnet is created empty, no firewall deployed."
}

variable "pod_cidr" {
  type        = string
  description = "CNI Overlay pod range. Must not overlap the VNet or service CIDR."
}

variable "service_cidr" {
  type        = string
  description = "Kubernetes service range. Must not overlap the VNet or pod CIDR."
}

variable "dns_service_ip" {
  type        = string
  description = "Inside service_cidr, not the first address."
}

# =====
#  AKS
# =====

variable "kubernetes_version" {
  type        = string
  description = "null = AKS default version for the region."
  default     = null
}

variable "system_vm_size" {
  type = string
}

variable "system_nodes_min_count" {
  type = number
}

variable "system_nodes_max_count" {
  type = number
}

variable "platform_vm_size" {
  type = string
}

variable "platform_nodes_min_count" {
  type = number
}

variable "platform_nodes_max_count" {
  type = number
}

variable "agents_vm_size" {
  type = string
}

variable "agents_nodes_min_count" {
  type = number
}

variable "agents_nodes_max_count" {
  type = number
}

variable "agent_roles" {
  type        = list(string)
  description = "One ServiceAccount per agent role in the agents namespace (ADR-003)."
}

# ============
#  Kubernetes
# ============

variable "platform_namespace" {
  type        = string
  description = "Namespace for platform services: workflow-service, artifact-service (ADR-003). Changing it recreates the namespace and everything in it, and replaces their workload identities' federated credentials, whose subject and name include the namespace."

  validation {
    condition     = can(regex("^[a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?$", var.platform_namespace))
    error_message = "Must be a Kubernetes DNS label: 1-63 lowercase letters, digits or dashes, starting and ending with a letter or digit."
  }
}

variable "argo_namespace" {
  type        = string
  description = "Namespace for the Argo Workflows controller and server. Changing it recreates the namespace and everything in it, and replaces their workload identities' federated credentials, whose subject and name include the namespace."

  validation {
    condition     = can(regex("^[a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?$", var.argo_namespace))
    error_message = "Must be a Kubernetes DNS label: 1-63 lowercase letters, digits or dashes, starting and ending with a letter or digit."
  }
}

variable "github_broker_namespace" {
  type        = string
  description = "Namespace for the GitHub token broker. Changing it recreates the namespace and everything in it, and replaces its workload identity's federated credential, whose subject and name include the namespace."

  validation {
    condition     = can(regex("^[a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?$", var.github_broker_namespace))
    error_message = "Must be a Kubernetes DNS label: 1-63 lowercase letters, digits or dashes, starting and ending with a letter or digit."
  }
}

variable "agents_namespace" {
  type        = string
  description = "Namespace for agent pods, which run LLM-driven code (ADR-003). Pod Security baseline and the IMDS NetworkPolicy apply here. Changing it recreates the namespace and everything in it."

  validation {
    condition     = can(regex("^[a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?$", var.agents_namespace))
    error_message = "Must be a Kubernetes DNS label: 1-63 lowercase letters, digits or dashes, starting and ending with a letter or digit."
  }
}

# ================
#  Azure Platform
# ================
# Owned by Azure, not this repo. Variables only so they're visible, not because they vary.

variable "azure_imds_endpoint" {
  type        = string
  description = "Azure Instance Metadata Service IP. Fixed, non-routable and the same on every Azure VM; blocked for agent pods (issue #4)."

  validation {
    condition     = can(cidrhost("${var.azure_imds_endpoint}/32", 0))
    error_message = "Must be a single IPv4 address, without a prefix length."
  }
}

# ==========
#  Postgres
# ==========

variable "postgres_version" {
  type = string
}

variable "postgres_sku_name" {
  type = string
}

variable "postgres_databases" {
  type        = list(string)
  description = "One server, separate databases (ADR-005)."
}

# =================
#  Platform Stop
# =================

variable "platform_stop" {
  type = object({
    identity_name = string
    issuer        = string
    audience      = string
    subject       = string
    aks_role      = string
    postgres_role = string
  })
  description = "Platform stop workflow identity, trusted GitHub subject and resource-scoped built-in roles. Issuer and audience are GitHub/Azure-owned OIDC values."
}

# =====================
# Key Vault References
# =====================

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

# =====================
# Agent Secret Mounts
# =====================

variable "agent_secret_provider_class_names" {
  type        = map(string)
  description = "Agent role to CSI class name. Each role gets its own identity and same-named ServiceAccount; #26 approves planner and coder, and #46 approves reviewer."

  validation {
    condition     = alltrue([for role in keys(var.agent_secret_provider_class_names) : contains(var.agent_roles, role)])
    error_message = "CSI roles must exist in agent_roles."
  }
}

variable "trusted_step_secret_provider_class_names" {
  type        = map(string)
  description = "Trusted step ServiceAccount in the agents namespace to CSI class name. Each step gets its own identity that reads only the AI gateway key (#79)."

  validation {
    condition     = alltrue([for step in keys(var.trusted_step_secret_provider_class_names) : contains(["foreman", "run-reporter"], step)])
    error_message = "Only foreman and run-reporter are approved for the gateway key (#79)."
  }
}

variable "platform_services_secret_provider_class_name" {
  type        = string
  description = "SecretProviderClass name referenced by the platform-services Deployment in the platform namespace. Mounts GitHub OAuth and session secrets (#47)."
}

variable "github_broker_secret_provider_class_name" {
  type        = string
  description = "SecretProviderClass name referenced by the token-broker Deployment in the github-broker namespace."
}
