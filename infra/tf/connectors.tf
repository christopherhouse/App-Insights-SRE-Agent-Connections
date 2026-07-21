# connectors.tf
#
# One AppInsights connector per instance, created as a child of the existing SRE Agent.
# Microsoft.App/agents is a preview RP with no azurerm resource, so we use azapi and
# disable schema validation. Each connector authenticates as the agent UAMI and depends
# on the role assignments so RBAC is in place before the connector is wired up.

locals {
  # Derive the App Insights component short name (last segment of the resource ID),
  # matching last(split(...)) in the Bicep module. Connector names are used verbatim —
  # the 32-char cap is enforced by a validation on var.app_insights_instances.
  connectors = {
    for ai in var.app_insights_instances : ai.name => {
      resource_id    = ai.resource_id
      app_id         = ai.app_id
      component_name = element(split("/", ai.resource_id), length(split("/", ai.resource_id)) - 1)
    }
  }

  agent_id = "/subscriptions/${var.subscription_id}/resourceGroups/${var.resource_group_name}/providers/Microsoft.App/agents/${var.agent_name}"
}

resource "azapi_resource" "connector" {
  for_each = local.connectors

  type      = "Microsoft.App/agents/connectors@2025-05-01-preview"
  name      = each.key
  parent_id = local.agent_id

  # Preview RP: azapi has no baked-in schema for it.
  schema_validation_enabled = false

  body = {
    properties = {
      dataConnectorType = "AppInsights"
      dataSource        = each.value.resource_id
      extendedProperties = {
        armResourceId = each.value.resource_id
        resource      = { name = each.value.component_name }
        appId         = each.value.app_id
      }
      identity = var.uami_resource_id
    }
  }

  depends_on = [
    azurerm_role_assignment.reader,
    azurerm_role_assignment.monitoring_reader,
  ]
}
