# outputs.tf

output "connector_ids" {
  description = "ARM resource IDs of the AppInsights connectors created on the agent, keyed by connector name."
  value       = { for name, c in azapi_resource.connector : name => c.id }
}

output "connected_app_insights_count" {
  description = "Number of App Insights instances wired to the agent."
  value       = length(var.app_insights_instances)
}
