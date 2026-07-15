// main.bicepparam
//
// Parameter file for main.bicep. Edit the values below for your environment.
//
// Deploy:
//   az deployment group create -g <agent-rg> -f main.bicep -p main.bicepparam

using './main.bicep'

param agentName = 'sre-pdp'

param uamiPrincipalId = 'cba2c6a1-4eab-482d-9959-99c25dafa15e'

param uamiResourceId = '/subscriptions/8bd05b2f-62c5-4def-9869-f0617ebb3970/resourcegroups/RG-PDP-SRE/providers/Microsoft.ManagedIdentity/userAssignedIdentities/sre-pdp-42tgjuum737am'

param appInsightsInstances = [
  // ─── Subscription 8bd05b2f-62c5-4def-9869-f0617ebb3970 ───
  {
    name: 'azure-mcp-obo-server-insights'
    resourceId: '/subscriptions/8bd05b2f-62c5-4def-9869-f0617ebb3970/resourceGroups/rg-azmcp/providers/Microsoft.Insights/components/azure-mcp-obo-server-insights'
    appId: '0632f0ae-85d7-45fb-82d0-3ea32eb1b9ef'
  }
  {
    name: 'appi-clarios-ais'
    resourceId: '/subscriptions/8bd05b2f-62c5-4def-9869-f0617ebb3970/resourceGroups/RG-CLARIOS-AIS/providers/microsoft.insights/components/appi-clarios-ais'
    appId: '04af9393-9a5b-47ce-b0d2-a419c00b6ad4'
  }
  {
    name: 'appi-foundry-s02-dev-wus3-001'
    resourceId: '/subscriptions/8bd05b2f-62c5-4def-9869-f0617ebb3970/resourceGroups/rg-foundry-s02-dev-wus3-001/providers/Microsoft.Insights/components/appi-foundry-s02-dev-wus3-001'
    appId: '1bbef0de-cd58-4ac5-8489-e10eb57d16da'
  }
  {
    name: 'appi-foundry-s04-dev-wus3-001'
    resourceId: '/subscriptions/8bd05b2f-62c5-4def-9869-f0617ebb3970/resourceGroups/rg-obs-foundry-s04-dev-wus3-001/providers/Microsoft.Insights/components/appi-foundry-s04-dev-wus3-001'
    appId: '4c9e30c7-420a-4bf8-a714-51a530732fc7'
  }
  {
    name: 'merry-cobalt-9938-insights'
    resourceId: '/subscriptions/8bd05b2f-62c5-4def-9869-f0617ebb3970/resourceGroups/ai-gateway-merry-cobalt-9938/providers/Microsoft.Insights/components/merry-cobalt-9938-insights'
    appId: 'd1ae1e32-a061-464a-bffd-37c07e2ffc74'
  }
  {
    name: 'appi-apimllm-s02-dev-wus3-001'
    resourceId: '/subscriptions/8bd05b2f-62c5-4def-9869-f0617ebb3970/resourceGroups/RG-APIM-LLM-LATENCY/providers/Microsoft.Insights/components/appi-apimllm-s02-dev-wus3-001'
    appId: '191a41a7-3eb5-4ae6-a2a8-95766b6363de'
  }
  {
    name: 'appi-pdp-westus3-platform'
    resourceId: '/subscriptions/8bd05b2f-62c5-4def-9869-f0617ebb3970/resourceGroups/rg-pdp-westus3-observability/providers/Microsoft.Insights/components/appi-pdp-westus3-platform'
    appId: 'e2457241-2465-4d40-a90c-8cf9c334a54e'
  }
  // ─── Subscription f8b910d5-ed06-4f0f-bf36-c8167bba60eb ───
  {
    name: 'func-eh-logs-cmhv2'
    resourceId: '/subscriptions/f8b910d5-ed06-4f0f-bf36-c8167bba60eb/resourceGroups/RG-EH-LOGS/providers/Microsoft.Insights/components/func-eh-logs-cmhv2'
    appId: '7b1a2eb6-4030-4f19-b448-84c79064c5cf'
  }
  {
    name: 'nimble-quartz-3309-insights'
    resourceId: '/subscriptions/f8b910d5-ed06-4f0f-bf36-c8167bba60eb/resourceGroups/ai-gateway-nimble-quartz-3309/providers/Microsoft.Insights/components/nimble-quartz-3309-insights'
    appId: 'aaf5c265-b120-4eb8-9eef-631473530cad'
  }
  // ─── Subscription c5d4a6e8-69bf-4148-be25-cb362f83c370 ───
  {
    name: 'app-insights-hvejseaekzumk'
    resourceId: '/subscriptions/c5d4a6e8-69bf-4148-be25-cb362f83c370/resourceGroups/azureapp-auto-alerts-bb187f-chris_MngEnvMCAP064264_onmicrosoft_com/providers/Microsoft.Insights/components/app-insights-hvejseaekzumk'
    appId: '11865c30-cd9c-49b6-94a7-39de12f0b9ce'
  }
  {
    name: 'appi-flex-apigw'
    resourceId: '/subscriptions/c5d4a6e8-69bf-4148-be25-cb362f83c370/resourceGroups/RG-FLEX-APIGW/providers/microsoft.insights/components/appi-flex-apigw'
    appId: '67913a13-20c3-48cb-beeb-1f18ead2a857'
  }
  {
    name: 'appi-scj-ext-esb'
    resourceId: '/subscriptions/c5d4a6e8-69bf-4148-be25-cb362f83c370/resourceGroups/RG-SCJ-EXT-ESB/providers/microsoft.insights/components/appi-scj-ext-esb'
    appId: 'd17a9c8c-ee24-4e60-bcd7-58c931aaf08e'
  }
  {
    name: 'myfcfuncappcmh'
    resourceId: '/subscriptions/c5d4a6e8-69bf-4148-be25-cb362f83c370/resourceGroups/RG-SCJ-EXT-ESB/providers/microsoft.insights/components/myfcfuncappcmh'
    appId: '3908a7c3-d739-4e2c-a5ad-23405b913e88'
  }
  {
    name: 'appi-foundry-s03-dev-wus3-001'
    resourceId: '/subscriptions/c5d4a6e8-69bf-4148-be25-cb362f83c370/resourceGroups/rg-foundry-s03-dev-wus3-001/providers/Microsoft.Insights/components/appi-foundry-s03-dev-wus3-001'
    appId: '74542998-acb8-415d-84cb-29bc4b29029c'
  }
  // ─── Subscription 47046546-29e0-4be5-bdda-78a53f62b992 ───
  {
    name: 'appi-aicm-dev-365qne'
    resourceId: '/subscriptions/47046546-29e0-4be5-bdda-78a53f62b992/resourceGroups/rg-pzlocaldev/providers/Microsoft.Insights/components/appi-aicm-dev-365qne'
    appId: '8eba47e6-1206-4b25-b7d0-7bdad983ca7d'
  }
]
