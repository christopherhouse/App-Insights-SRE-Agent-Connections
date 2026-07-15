# 🤖 Connect App Insights → Azure SRE Agent

> **Bulk-wire any number of Application Insights resources to an Azure SRE Agent — with proper RBAC, cross-subscription support, and idempotent redeploys.** All in one small Bicep template. 🚀

If you've stood up an [Azure SRE Agent](https://learn.microsoft.com/azure/sre-agent/) and need it to actually *see* your telemetry across a fleet of App Insights instances, this repo does the boring plumbing for you:

- ✅ Creates an **App Insights connector** on the agent for each instance
- ✅ Grants the agent's **User-Assigned Managed Identity** the right roles on each App Insights (**Reader** + **Monitoring Reader**), scoped to the resource
- ✅ Handles **cross-subscription** / **cross-RG** App Insights out of the box
- ✅ Fully **idempotent** — safe to re-run

---

## 📦 What's in the box

```
connect-app-insights-sre-agent/
├── main.bicep                                # entry point (RG-scoped)
├── main.bicepparam                           # your values live here 👈
└── modules/
    ├── app-insights-connectors.bicep         # per-instance loop
    └── app-insights-role-assignments.bicep   # nested module, scoped to each AI's RG
```

### 🧠 How it fits together

```mermaid
flowchart LR
    P[main.bicepparam] --> M[main.bicep]
    M --> C[modules/app-insights-connectors.bicep]
    C -->|"scope: resourceGroup(sub, rg) — one per AI"| R[modules/app-insights-role-assignments.bicep]
    C --> AG[["SRE Agent<br/>Microsoft.App/agents"]]
    R --> AI[["App Insights<br/>Microsoft.Insights/components"]]
    R -->|"grants Reader + Monitoring Reader"| UAMI[UAMI Principal]
    AG -->|"child: connectors"| K[AppInsights connectors]
    K -.uses.-> UAMI
```

Under the hood:
1. **`main.bicep`** is your RG-scoped entry point. It just forwards params to the connectors module.
2. **`app-insights-connectors.bicep`** loops over your list. For each App Insights it invokes a nested module scoped to *that* App Insights' RG, then creates the connector once the role assignments are in.
3. **`app-insights-role-assignments.bicep`** is the nested per-App-Insights module — it lives in the target RG so role assignments are actually deployable there. This is required because you can't scope a role assignment to a cross-RG `existing` resource directly.

---

## ✅ Prerequisites

You'll need:

| Thing | Notes |
|---|---|
| 🛠️ **Azure CLI** | `az` — [install guide](https://learn.microsoft.com/cli/azure/install-azure-cli) |
| 🧱 **Bicep** | Bundled with recent `az` versions. Verify with `az bicep version`; install/update with `az bicep install` |
| 🤖 **An SRE Agent** already deployed | `Microsoft.App/agents` resource with a **User-Assigned Managed Identity** attached |
| 🔑 **Permissions** | On the **agent's RG**: at least `Contributor` <br> On each **App Insights' RG (or the resource itself)**: `User Access Administrator` or `Owner` (needed to create role assignments) |
| 📊 **App Insights instances** | You need each one's **resource ID** and **Application ID** (GUID from *App Insights → Configuration → API Access*) |

> 💡 **Don't have an SRE Agent yet?** Create one in the Azure portal first, and make sure it has a UAMI assigned. See [SRE Agent docs](https://learn.microsoft.com/azure/sre-agent/).

---

## 🚀 Quick start

### 1️⃣ Clone

```powershell
git clone https://github.com/<your-org>/connect-app-insights-sre-agent.git
cd connect-app-insights-sre-agent
```

### 2️⃣ Fill in `main.bicepparam`

Open [`main.bicepparam`](./main.bicepparam) and replace the placeholders:

```bicep
using './main.bicep'

param agentName        = 'my-sre-agent'                    // 👈 your agent's name
param uamiPrincipalId  = '<uami-principal-id>'             // 👈 principalId of the UAMI (a GUID)
param uamiResourceId   = '/subscriptions/…/…/userAssignedIdentities/<uami-name>'  // 👈 full ARM ID of the UAMI

param appInsightsInstances = [
  {
    name:       'my-app-insights-prod'   // used as the connector's child resource name
    resourceId: '/subscriptions/…/resourceGroups/…/providers/Microsoft.Insights/components/…'
    appId:      '00000000-0000-0000-0000-000000000000'
  }
  // …add as many as you need
]
```

#### 🔎 How to find each value

<details>
<summary><strong>Agent name</strong></summary>

The `name` of your existing `Microsoft.App/agents` resource.
```powershell
az resource list --resource-type Microsoft.App/agents -o table
```
</details>

<details>
<summary><strong>UAMI principalId & resourceId</strong></summary>

```powershell
az identity show `
  --resource-group <uami-rg> `
  --name <uami-name> `
  --query "{principalId:principalId, id:id}" -o json
```
</details>

<details>
<summary><strong>App Insights resourceId + appId</strong></summary>

```powershell
az monitor app-insights component show `
  --resource-group <ai-rg> `
  --app <ai-name> `
  --query "{resourceId:id, appId:appId}" -o json
```

**Bulk-discover across many subscriptions** (adjust the sub IDs):
```powershell
$subs = @('<sub1>','<sub2>')
$all = @()
foreach ($s in $subs) {
  az account set --subscription $s | Out-Null
  $items = az resource list --resource-type Microsoft.Insights/components `
    --query "[].{name:name, id:id, rg:resourceGroup}" -o json | ConvertFrom-Json
  foreach ($it in $items) {
    $show = az monitor app-insights component show --app $it.name -g $it.rg `
      --query "appId" -o tsv 2>$null
    $all += [PSCustomObject]@{ name = $it.name; resourceId = $it.id; appId = $show }
  }
}
$all | ConvertTo-Json -Depth 5
```
</details>

### 3️⃣ Sign in and pick the agent's subscription

```powershell
az login
az account set --subscription <sub-id-that-owns-the-agent>
```

### 4️⃣ Dry-run with `what-if` (highly recommended)

```powershell
az deployment group what-if `
  --resource-group <agent-rg> `
  --template-file main.bicep `
  --parameters main.bicepparam
```

This will preview **every resource change** including the cross-scope role assignments. If anything is red or shows unexpected `Delete` operations, stop and investigate before deploying. 🛑

### 5️⃣ Deploy

```powershell
az deployment group create `
  --name sre-appinsights-connectors-$(Get-Date -Format yyyyMMddHHmm) `
  --resource-group <agent-rg> `
  --template-file main.bicep `
  --parameters main.bicepparam
```

That's it! 🎉 The agent should be able to query telemetry from all listed App Insights instances within a minute or two.

---

## 🧩 Parameter reference

| Param | Type | Required | Description |
|---|---|---|---|
| `agentName` | `string` | ✅ | Name of the existing `Microsoft.App/agents` in the target RG |
| `uamiPrincipalId` | `string` | ✅ | Principal (object) ID of the agent's UAMI — used for the role assignments |
| `uamiResourceId` | `string` | ✅ | Full ARM resource ID of the UAMI — used as the connector's `identity` |
| `appInsightsInstances` | `array` | ✅ | List of `{ name, resourceId, appId }` — one entry per App Insights to wire up |

Each element of `appInsightsInstances`:

| Field | Description |
|---|---|
| `name` | Connector's child resource name under the agent. Must be unique per agent. Kebab-case recommended. |
| `resourceId` | Full ARM ID of the App Insights component. May live in *any* sub/RG you have RBAC over. |
| `appId` | Application ID GUID (from *Configuration → API Access*). |

---

## 🔐 Security & RBAC

For each App Insights instance the deployment creates **two** role assignments, both scoped tightly to the individual resource:

| Role | Why | Role Definition ID |
|---|---|---|
| **Reader** | Control-plane visibility of the resource | `acdd72a7-3385-48ef-bd42-f606fba81ae7` |
| **Monitoring Reader** | Query telemetry and logs — the one that actually lets the agent *see data* | `43d0d8ad-25c7-4714-9337-8ba259a9fe05` |

The role assignment names are deterministic (`guid(scope, principal, role)`), so re-running the deployment is idempotent — no duplicates, no drift.

> 🎯 **Least privilege**: assignments are scoped to each App Insights, not to the RG or subscription.

---

## 🔁 Idempotency & updates

- **Re-run any time** — nothing gets duplicated or clobbered.
- **Add a new App Insights**: append it to the `appInsightsInstances` array and redeploy.
- **Remove an App Insights**: delete the entry and redeploy. ⚠️ Note: this **does not** currently delete the existing connector or role assignments (ARM incremental mode). Clean those up manually or extend the template.

---

## 🛠️ Troubleshooting

<details>
<summary><strong>❌ <code>AuthorizationFailed</code> on one of the role assignments</strong></summary>

You don't have `Microsoft.Authorization/roleAssignments/write` on that App Insights (or its RG). Ask the resource owner for **User Access Administrator** or **Owner** on that scope.
</details>

<details>
<summary><strong>❌ <code>ResourceNotFound</code> for the agent</strong></summary>

Your `-g <agent-rg>` doesn't contain an agent named `agentName`. Confirm with:
```powershell
az resource show --resource-type Microsoft.App/agents --name <agentName> -g <agent-rg>
```
</details>

<details>
<summary><strong>⚠️ Bicep warning: <em>Resource type "Microsoft.App/agents@..." does not have types available</em></strong></summary>

The SRE Agent RP is still in preview and Bicep doesn't ship its type index yet. This is **informational only** and does not block deployment. Safe to ignore.
</details>

<details>
<summary><strong>😕 Agent shows the connector but returns no data</strong></summary>

- Verify the connector's `identity` is your UAMI's **resource ID** (not `'system'`).
- Confirm both role assignments actually landed on the App Insights: <br>
  `az role assignment list --scope <ai-resource-id> --assignee <uami-principal-id> -o table`
- Wait a minute or two — RBAC propagation isn't always instant.
</details>

<details>
<summary><strong>🧨 Deployment shows unexpected <code>Delete</code>s in <code>what-if</code></strong></summary>

You may have hand-edited connectors on the agent that aren't in `appInsightsInstances`. Either add them to the array, or accept the deletion. Never blindly run a deployment whose `what-if` shows deletes you didn't intend.
</details>

---

## 🧑‍💻 Contributing / customising

Want to fork this and add more connector types (Log Analytics, Monitor, custom MCP)? The pattern in `app-insights-connectors.bicep` is easy to extend — copy the loop, swap `dataConnectorType: 'AppInsights'` for the new type, and tweak `extendedProperties`.

Issues and PRs welcome! 💚

---

## 📄 License

MIT — do whatever you want, just don't blame us if you rm -rf your subscription. 😉
