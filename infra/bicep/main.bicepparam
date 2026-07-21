// main.bicepparam
//
// Parameter file for main.bicep. Edit the values below for your environment.
//
// Deploy:
//   az deployment group create -g <agent-rg> -f main.bicep -p main.bicepparam

using './main.bicep'

param agentName = '<your-sre-agent-name>'

param uamiPrincipalId = '<uami-principal-id>'

param uamiResourceId = '/subscriptions/<sub-id>/resourceGroups/<uami-rg>/providers/Microsoft.ManagedIdentity/userAssignedIdentities/<uami-name>'

param appInsightsInstances = [
  // ─── Subscription <sub-id-1> ───
  {
    name: '<connector-name-1>'
    resourceId: '/subscriptions/<sub-id-1>/resourceGroups/<ai-rg-1>/providers/Microsoft.Insights/components/<ai-name-1>'
    appId: '<app-insights-app-id-1>'
  }
  {
    name: '<connector-name-2>'
    resourceId: '/subscriptions/<sub-id-1>/resourceGroups/<ai-rg-2>/providers/Microsoft.Insights/components/<ai-name-2>'
    appId: '<app-insights-app-id-2>'
  }
  // ─── Subscription <sub-id-2> ───
  {
    name: '<connector-name-3>'
    resourceId: '/subscriptions/<sub-id-2>/resourceGroups/<ai-rg-3>/providers/Microsoft.Insights/components/<ai-name-3>'
    appId: '<app-insights-app-id-3>'
  }
]
