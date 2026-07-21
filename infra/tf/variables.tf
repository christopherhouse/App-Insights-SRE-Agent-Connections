# variables.tf
#
# 1:1 with the params in infra/bicep/main.bicep. Concrete values live in
# terraform.tfvars (the analogue of main.bicepparam) and can be auto-populated
# with scripts/Update-AppInsightsInstances.ps1 -Backend tf.

variable "subscription_id" {
  type        = string
  description = "Subscription ID that owns the SRE Agent. Also the default subscription for the providers."
}

variable "resource_group_name" {
  type        = string
  description = "Name of the resource group that contains the existing SRE Agent."
}

variable "agent_name" {
  type        = string
  description = "Name of the existing SRE Agent (Microsoft.App/agents) in the resource group."
}

variable "uami_principal_id" {
  type        = string
  description = "Principal ID of the agent UAMI that will be granted Reader + Monitoring Reader on each App Insights resource."
}

variable "uami_resource_id" {
  type        = string
  description = "Full ARM resource ID of the agent UAMI. Used as the connector identity so the connector authenticates as this UAMI."
}

variable "app_insights_instances" {
  type = list(object({
    name        = string
    resource_id = string
    app_id      = string
  }))
  description = <<-EOT
    App Insights instances to connect. Each entry:
      name        = connector resource name under the agent (unique per agent, 1-32 chars, kebab-case recommended)
      resource_id = full ARM resource ID of the Microsoft.Insights/components resource (any sub/RG you have RBAC over)
      app_id      = Application ID GUID from App Insights > Configuration > API Access
  EOT
  default     = []

  # The Agent DataConnector RP rejects connector names longer than 32 characters,
  # so fail the plan early with a clear message instead of a 400 mid-apply.
  validation {
    condition = alltrue([
      for ai in var.app_insights_instances : length(ai.name) >= 1 && length(ai.name) <= 32
    ])
    error_message = format(
      "Each connector 'name' must be 1-32 characters (Agent DataConnector limit). Shorten these in terraform.tfvars: %s.",
      join(", ", [
        for ai in var.app_insights_instances :
        "\"${ai.name}\" (${length(ai.name)} chars)" if length(ai.name) > 32
      ])
    )
  }

  # Connector names are the agent-child resource names and must be unique per agent;
  # duplicates would otherwise collide in for_each with a cryptic error.
  validation {
    condition = length(var.app_insights_instances) == length(distinct([
      for ai in var.app_insights_instances : ai.name
    ]))
    error_message = format(
      "Connector 'name' values must be unique. Duplicate(s): %s.",
      join(", ", [
        for n in distinct([for ai in var.app_insights_instances : ai.name]) :
        "\"${n}\"" if length([for ai in var.app_insights_instances : ai.name if ai.name == n]) > 1
      ])
    )
  }
}
