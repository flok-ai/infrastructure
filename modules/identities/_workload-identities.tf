# =====================
#  Workload Identities
# =====================
# Platform services plus the approved agent and trusted step secret-read exceptions (#26, #46, #79).

resource "azurerm_user_assigned_identity" "workloads" {
  for_each            = var.workload_identities
  name                = "${each.value}-mi"
  resource_group_name = azurerm_resource_group.identities_rg.name
  location            = azurerm_resource_group.identities_rg.location
  tags                = var.tags
}
