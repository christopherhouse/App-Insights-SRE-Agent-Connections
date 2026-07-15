// app-insights-role-assignments.bicep
//
// Nested module invoked once per App Insights instance, scoped to the RG that
// contains the target App Insights resource. This is required because role
// assignments must be deployed at the same scope as the resource they target,
// and App Insights instances may live in a different RG/subscription than the
// SRE Agent.

@description('Name of the target App Insights (Microsoft.Insights/components) in this RG.')
param appInsightsName string

@description('Principal ID (UAMI) to grant roles to.')
param principalId string

@description('Reader built-in role definition ID.')
param readerRoleDefinitionId string

@description('Monitoring Reader built-in role definition ID.')
param monitoringReaderRoleDefinitionId string

resource ai 'Microsoft.Insights/components@2020-02-02' existing = {
  name: appInsightsName
}

resource readerAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: ai
  name: guid(ai.id, principalId, readerRoleDefinitionId)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', readerRoleDefinitionId)
    principalId: principalId
    principalType: 'ServicePrincipal'
  }
}

resource monitoringReaderAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: ai
  name: guid(ai.id, principalId, monitoringReaderRoleDefinitionId)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', monitoringReaderRoleDefinitionId)
    principalId: principalId
    principalType: 'ServicePrincipal'
  }
}
