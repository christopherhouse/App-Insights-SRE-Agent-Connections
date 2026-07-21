# role_assignments.tf
#
# For each App Insights instance, grant the agent UAMI two built-in roles, scoped
# tightly to that individual resource (least privilege):
#
#   Reader             (acdd72a7-3385-48ef-bd42-f606fba81ae7) — control-plane visibility
#   Monitoring Reader  (43d0d8ad-25c7-4714-9337-8ba259a9fe05) — query telemetry / logs
#
# azurerm resolves these built-in roles by name at the assignment scope, so the same
# definitions work no matter which subscription the App Insights lives in. Scope is the
# full App Insights resource ID, so assignments can cross subscriptions/RGs freely.

locals {
  # Keyed by the connector name (unique per agent) so plans are stable on reorder.
  app_insights_by_name = { for ai in var.app_insights_instances : ai.name => ai }
}

resource "azurerm_role_assignment" "reader" {
  for_each = local.app_insights_by_name

  scope                = each.value.resource_id
  role_definition_name = "Reader"
  principal_id         = var.uami_principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "monitoring_reader" {
  for_each = local.app_insights_by_name

  scope                = each.value.resource_id
  role_definition_name = "Monitoring Reader"
  principal_id         = var.uami_principal_id
  principal_type       = "ServicePrincipal"
}
