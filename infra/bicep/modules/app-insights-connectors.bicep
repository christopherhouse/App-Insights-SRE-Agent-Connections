// app-insights-connectors.bicep
//
// For each App Insights instance:
//   1. Assigns the agent UAMI the Reader role on the App Insights resource.
//   2. Deploys the connector (depends on the role assignment).
//
// Each element of appInsightsInstances must have the shape:
//   {
//     name:        string   // connector resource name, e.g. 'app-insights-prod'
//     resourceId:  string   // ARM resource ID of the App Insights resource
//     appId:       string   // Application ID (GUID) from Configure > API Access
//   }

param agentName string

@description('Array of App Insights instances to connect. Each entry needs name, resourceId, and appId.')
param appInsightsInstances array = []

@description('Principal ID of the agent UAMI that will be granted Reader on each App Insights resource.')
param uamiPrincipalId string

@description('Full ARM resource ID of the agent UAMI. Used as the connector identity so the connector authenticates as this UAMI.')
param uamiResourceId string

// Reader built-in role definition ID (same across all subscriptions)
var readerRoleDefinitionId = 'acdd72a7-3385-48ef-bd42-f606fba81ae7'

// Monitoring Reader built-in role — needed to actually query App Insights telemetry/logs
var monitoringReaderRoleDefinitionId = '43d0d8ad-25c7-4714-9337-8ba259a9fe05'

// ─────────── Existing resources ───────────

resource parent 'Microsoft.App/agents@2025-05-01-preview' existing = {
  name: agentName
}

// ─────────── Role assignments ───────────
//
// Role assignments must be deployed at the scope of the target resource, so
// they're delegated to a nested module scoped to each App Insights' RG.
// resourceId format: /subscriptions/{sub}/resourceGroups/{rg}/providers/Microsoft.Insights/components/{name}

module roleAssignments 'app-insights-role-assignments.bicep' = [for (ai, i) in appInsightsInstances: {
  name: 'ra-${uniqueString(ai.resourceId)}'
  scope: resourceGroup(split(ai.resourceId, '/')[2], split(ai.resourceId, '/')[4])
  params: {
    appInsightsName: last(split(ai.resourceId, '/'))
    principalId: uamiPrincipalId
    readerRoleDefinitionId: readerRoleDefinitionId
    monitoringReaderRoleDefinitionId: monitoringReaderRoleDefinitionId
  }
}]

// ─────────── Connectors ───────────

#disable-next-line BCP081
@batchSize(1)
resource connectorRes 'Microsoft.App/agents/connectors@2025-05-01-preview' = [for (ai, i) in appInsightsInstances: {
  parent: parent
  name: ai.name
  properties: {
    dataConnectorType: 'AppInsights'
    dataSource: ai.resourceId
    extendedProperties: {
      armResourceId: ai.resourceId
      resource: { name: last(split(ai.resourceId, '/')) }
      appId: ai.appId
    }
    identity: uamiResourceId
  }
  dependsOn: [roleAssignments[i]]
}]
