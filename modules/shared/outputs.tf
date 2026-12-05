output "resource_group" {
  value = {
    name = azurerm_resource_group.shared_rg.name
    id   = azurerm_resource_group.shared_rg.id
  }
}

output "postgres" {
  value = {
    name      = azurerm_postgresql_flexible_server.postgres.name
    id        = azurerm_postgresql_flexible_server.postgres.id
    fqdn      = azurerm_postgresql_flexible_server.postgres.fqdn
    databases = [for db in azurerm_postgresql_flexible_server_database.databases : db.name]
  }
}

output "storage" {
  value = {
    artifacts = {
      name                  = azurerm_storage_account.artifacts.name
      id                    = azurerm_storage_account.artifacts.id
      primary_blob_endpoint = azurerm_storage_account.artifacts.primary_blob_endpoint
      container_name        = azurerm_storage_container.artifacts.name
      container_id          = azurerm_storage_container.artifacts.id
    }
  }
}

output "key_vault" {
  value = {
    name      = azurerm_key_vault.kv.name
    id        = azurerm_key_vault.kv.id
    vault_uri = azurerm_key_vault.kv.vault_uri
    tenant_id = azurerm_key_vault.kv.tenant_id
  }
}

output "container_registry" {
  value = {
    name         = azurerm_container_registry.acr.name
    id           = azurerm_container_registry.acr.id
    login_server = azurerm_container_registry.acr.login_server
  }
}

output "log_analytics" {
  value = {
    name = azurerm_log_analytics_workspace.logs.name
    id   = azurerm_log_analytics_workspace.logs.id
  }
}

output "local_dev" {
  description = "Identifiers for the local-dev service principal; no credentials."
  value = {
    client_id      = azuread_application.local_dev.client_id
    object_id      = azuread_service_principal.local_dev.object_id
    container_name = azurerm_storage_container.local_dev.name
  }
}
