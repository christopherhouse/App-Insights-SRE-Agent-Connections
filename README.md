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
├── modules/
│   ├── app-insights-connectors.bicep         # per-instance loop
│   └── app-insights-role-assignments.bicep   # nested module, scoped to each AI's RG
└── scripts/
    └── Update-AppInsightsInstances.ps1       # 🪄 auto-populate the array from sub/RG scopes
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

**Bulk-discover across many subscriptions**: don't hand-craft this — jump to [🪄 Auto-populate `main.bicepparam`](#-auto-populate-mainbicepparam) below.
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

## � Auto-populate `main.bicepparam`

Hand-maintaining `appInsightsInstances` gets old fast when you have dozens of App Insights across many subscriptions. Use [`scripts/Update-AppInsightsInstances.ps1`](./scripts/Update-AppInsightsInstances.ps1) to scan a set of subscriptions, resource groups, and/or **tag selectors** via **Azure Resource Graph** and rewrite the array for you.

### ✨ What it does

- Runs one Resource Graph query per scope (batched, paged), pulling `name`, `id`, and `AppId` for every `Microsoft.Insights/components` resource in range.
- **Tag filtering** (optional): narrow results to resources whose tags — or whose parent RG's tags — match a key/value selector. Multiple tags combine as `And` (default) or `Or`.
- **Tags-only mode**: pass just `-Tags` (no subs / RGs) and every enabled subscription visible to the signed-in identity is scanned.
- **Smart de-dup**: if you pass a subscription in `-Subscriptions`, any `-ResourceGroups` entry inside that same sub is silently skipped (no wasted scans).
- Groups the results by subscription with comment banners — matches the existing hand-written style of [`main.bicepparam`](./main.bicepparam).
- Splices the new `param appInsightsInstances = [ … ]` block into the file; the rest of the file is left untouched.
- Supports `-WhatIf` to preview without writing.

> ⚠️ **Non-additive.** Each run **replaces** the entire `appInsightsInstances` array with exactly what the current scan returns — App Insights outside the scopes/tags you pass will be dropped from the file. Always run with `-WhatIf` first (or `git diff` after) if you're unsure. Because Bicep deploys in incremental mode, dropping an entry does **not** delete the already-created connector or role assignments; clean those up manually if needed.

### 🚀 Usage

```powershell
# Full-sub scans for two subs, plus one specific RG in a third sub
./scripts/Update-AppInsightsInstances.ps1 `
  -Subscriptions '<sub-id-1>','<sub-id-2>' `
  -ResourceGroups '<sub-id-3>/<rg-name>'

# De-dup in action — '<sub-A>/rg-ignored' is skipped because sub A is already scanned in full
./scripts/Update-AppInsightsInstances.ps1 `
  -Subscriptions '<sub-A>' `
  -ResourceGroups '<sub-A>/rg-ignored','<sub-B>/rg-scanned'

# Tags-only: scan every enabled subscription for App Insights tagged env=prod AND team=sre
# (matches tags on the resource OR its parent RG)
./scripts/Update-AppInsightsInstances.ps1 -Tags 'env=prod','team=sre'

# Tag filter narrows an existing sub scan; 'owner' is a presence check (any value), Or-combined
./scripts/Update-AppInsightsInstances.ps1 `
  -Subscriptions '<sub-A>' `
  -Tags 'env=prod','owner' `
  -TagMatch Or

# Preview only — prints the new block, doesn't touch the file
./scripts/Update-AppInsightsInstances.ps1 -Subscriptions '<sub-A>' -WhatIf
```

### 📥 Parameters

| Param | Type | Description |
|---|---|---|
| `-Subscriptions` | `string[]` | Subscription IDs to scan in full. |
| `-ResourceGroups` | `string[]` | Entries in the form `subscriptionId/resourceGroupName`. Ignored if the sub is already in `-Subscriptions`. |
| `-Tags` | `string[]` | Tag selectors as `key=value` (exact, case-insensitive) or bare `key` (presence check — any value). Matches tags on the App Insights resource **or** its parent RG. Can be used on its own — enumerates all enabled subs when no `-Subscriptions`/`-ResourceGroups` given. |
| `-TagMatch` | `And` \| `Or` | How to combine multiple `-Tags` entries. Defaults to `And`. |
| `-BicepParamFile` | `string` | Target `.bicepparam` file. Defaults to `../main.bicepparam` relative to the script. |
| `-WhatIf` | `switch` | Preview the new block without writing. |

At least one of `-Subscriptions`, `-ResourceGroups`, or `-Tags` is required. Needs `az` on PATH and a completed `az login`. The signed-in principal needs at least **Reader** on the target scopes for Resource Graph to return the resources.

### 🤖 Alternative: let Copilot pick the resources for you

The script above covers whole-sub, whole-RG, and tag-based selection. For **more exotic filters** — e.g. "the App Insights behind these specific App Services", "everything except RGs matching `*-sandbox`", or arbitrary boolean combos the flags don't express — use GitHub Copilot Chat (with the Azure MCP tools enabled). It can query Resource Graph freely and edit [`main.bicepparam`](./main.bicepparam) directly — no script needed.

Drop something like this into Copilot Chat inside the repo:

> Update the `appInsightsInstances` array in `main.bicepparam` with App Insights resources matching **all** of the following:
>
> - Live in subscription `<sub-id-1>` **or** `<sub-id-2>`
> - Have tag `env=prod` **or** live in an RG whose name starts with `rg-app-`
> - Exclude anything in RGs matching `*-sandbox` or `*-dev`
>
> For each match, use Azure Resource Graph to get `name`, `id`, and `properties.AppId`. Group the entries by subscription with the existing `// ─── Subscription … ───` comment banner style. Show me the proposed block first, then write it into `main.bicepparam` on my approval.

Copilot will build the KQL, run it, and hand you the diff — useful for one-off selections where wiring up script flags would be overkill.

---

## �🧩 Parameter reference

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

### ⚠️ Deployments are additive only

`az deployment group create` defaults to **incremental mode**, which reconciles *what's in the template* against *what exists* but never deletes resources that are simply absent from the current template. That has an important consequence:

> **Deleting an entry from `appInsightsInstances` and redeploying does _not_ remove the previously-created connector on the agent, and does _not_ revoke the Reader / Monitoring Reader role assignments on that App Insights.**

| Action | What the deployment does |
|---|---|
| ➕ Add an App Insights | Creates connector + role assignments |
| 🔄 Change `appId` / `resourceId` for an existing entry | Updates the connector in place |
| ➖ Remove an App Insights from the array | **Nothing** — the old connector and role assignments stay until you clean them up out-of-band |

The same rule applies when using [`scripts/Update-AppInsightsInstances.ps1`](./scripts/Update-AppInsightsInstances.ps1) — running it with a narrower scope than last time will drop entries from the file, but the corresponding cloud resources are unaffected until you remove them yourself.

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
