// main.bicep
//
// Wires the app-insights-connectors module into an existing SRE Agent.
// Deploy at resource-group scope (the RG that contains the agent).
//
// Example:
//   az deployment group create \
//     -g <agent-rg> \
//     -f main.bicep \
//     -p main.bicepparam

targetScope = 'resourceGroup'

@description('Name of the existing SRE Agent (Microsoft.App/agents) in this resource group.')
param agentName string

@description('Principal ID of the agent UAMI that will be granted Reader + Monitoring Reader on each App Insights resource.')
param uamiPrincipalId string

@description('Full ARM resource ID of the agent UAMI. Used as the connector identity.')
param uamiResourceId string

@description('App Insights instances to connect. Each entry: { name, resourceId, appId }.')
param appInsightsInstances array

module connectors 'modules/app-insights-connectors.bicep' = {
  name: 'appInsightsConnectors'
  params: {
    agentName: agentName
    uamiPrincipalId: uamiPrincipalId
    uamiResourceId: uamiResourceId
    appInsightsInstances: appInsightsInstances
  }
}
