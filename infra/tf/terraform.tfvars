# terraform.tfvars
#
# Concrete values for the App Insights → SRE Agent connectors (Terraform analogue of
# infra/bicep/main.bicepparam). Edit the values below for your environment.
#
# The app_insights_instances block can be auto-populated:
#   ./scripts/Update-AppInsightsInstances.ps1 -Backend tf -Subscriptions '<sub-id>'
#
# Deploy:
#   terraform init
#   terraform plan
#   terraform apply

subscription_id     = "<sub-id-that-owns-the-agent>"
resource_group_name = "<agent-rg>"
agent_name          = "<your-sre-agent-name>"

uami_principal_id = "<uami-principal-id>"
uami_resource_id  = "/subscriptions/<sub-id>/resourceGroups/<uami-rg>/providers/Microsoft.ManagedIdentity/userAssignedIdentities/<uami-name>"

app_insights_instances = [
  # ─── Subscription <sub-id-1> ───
  {
    name        = "<connector-name-1>"
    resource_id = "/subscriptions/<sub-id-1>/resourceGroups/<ai-rg-1>/providers/Microsoft.Insights/components/<ai-name-1>"
    app_id      = "<app-insights-app-id-1>"
  },
  {
    name        = "<connector-name-2>"
    resource_id = "/subscriptions/<sub-id-1>/resourceGroups/<ai-rg-2>/providers/Microsoft.Insights/components/<ai-name-2>"
    app_id      = "<app-insights-app-id-2>"
  },
  # ─── Subscription <sub-id-2> ───
  {
    name        = "<connector-name-3>"
    resource_id = "/subscriptions/<sub-id-2>/resourceGroups/<ai-rg-3>/providers/Microsoft.Insights/components/<ai-name-3>"
    app_id      = "<app-insights-app-id-3>"
  },
]
