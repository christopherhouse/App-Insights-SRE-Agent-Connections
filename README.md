# 🤖 Connect App Insights → Azure SRE Agent

> **Bulk-wire any number of Application Insights resources to an Azure SRE Agent — with proper RBAC, cross-subscription support, and idempotent redeploys.** Available as both **Bicep** and **Terraform**. 🚀

If you've stood up an [Azure SRE Agent](https://learn.microsoft.com/azure/sre-agent/) and need it to actually *see* your telemetry across a fleet of App Insights instances, this repo does the boring plumbing for you:

- ✅ Creates an **App Insights connector** on the agent for each instance
- ✅ Grants the agent's **User-Assigned Managed Identity** the right roles on each App Insights (**Reader** + **Monitoring Reader**), scoped to the resource
- ✅ Handles **cross-subscription** / **cross-RG** App Insights out of the box
- ✅ Fully **idempotent** — safe to re-run
- ✅ **Pick your IaC**: identical result whether you deploy the Bicep or the Terraform

---

## 📦 What's in the box

```
connect-app-insights-sre-agent/
├── infra/
│   ├── bicep/                                    # 🧱 Bicep flavour
│   │   ├── main.bicep                            #   entry point (RG-scoped)
│   │   ├── main.bicepparam                       #   your values live here 👈
│   │   └── modules/
│   │       ├── app-insights-connectors.bicep     #   per-instance loop
│   │       └── app-insights-role-assignments.bicep  #   nested module, scoped to each AI's RG
│   └── tf/                                       # 🌍 Terraform flavour
│       ├── providers.tf                          #   providers + remote azurerm backend
│       ├── variables.tf                          #   input variables
│       ├── role_assignments.tf                   #   Reader + Monitoring Reader (azurerm)
│       ├── connectors.tf                         #   AppInsights connectors (azapi)
│       ├── outputs.tf
│       ├── terraform.tfvars                      #   your values live here 👈
│       └── backend.hcl.example                   #   override the state backend (optional)
└── scripts/
    └── Update-AppInsightsInstances.ps1           # 🪄 auto-populate the array — Bicep *or* Terraform
```

Both flavours produce the same thing. Pick one and ignore the other, or keep them in sync — your call.

### 🧠 How it fits together

```mermaid
flowchart LR
    P["Params<br/>(main.bicepparam / terraform.tfvars)"] --> M["Bicep or Terraform"]
    M -->|"scope: each AI's RG"| R["Role assignments"]
    M --> AG[["SRE Agent<br/>Microsoft.App/agents"]]
    R --> AI[["App Insights<br/>Microsoft.Insights/components"]]
    R -->|"grants Reader + Monitoring Reader"| UAMI[UAMI Principal]
    AG -->|"child: connectors"| K[AppInsights connectors]
    K -.uses.-> UAMI
```

Under the hood, for **each** App Insights in your list:
1. Grant the agent UAMI **Reader** + **Monitoring Reader**, scoped tightly to that resource — even if it's in another subscription/RG.
2. Create an **AppInsights connector** on the agent that authenticates as that UAMI, once the role assignments are in place.

- **Bicep** does this with a per-instance loop + a nested module scoped to each App Insights' RG (role assignments can't be scoped to a cross-RG `existing` resource directly).
- **Terraform** does this with `for_each` over the instances: `azurerm_role_assignment` for the roles (scope = the App Insights resource ID, so it crosses subscriptions freely) and `azapi_resource` for the connectors (the `Microsoft.App/agents` RP is preview and not yet modelled by the azurerm provider).

---

## ✅ Prerequisites

You'll need:

| Thing | Notes |
|---|---|
| 🛠️ **Azure CLI** | `az` — [install guide](https://learn.microsoft.com/cli/azure/install-azure-cli). Used for login, and by the populate script. |
| 🧱 **Bicep** *(Bicep path)* | Bundled with recent `az`. Verify `az bicep version`; install/update with `az bicep install`. |
| 🌍 **Terraform ≥ 1.5** *(Terraform path)* | [Install](https://developer.hashicorp.com/terraform/install). Providers (`azurerm ~> 4.0`, `azapi ~> 2.0`) are pulled on `terraform init`. |
| 🤖 **An SRE Agent** already deployed | `Microsoft.App/agents` resource with a **User-Assigned Managed Identity** attached |
| 🔑 **Permissions** | On the **agent's RG**: at least `Contributor`. <br> On each **App Insights' RG (or the resource itself)**: `User Access Administrator` or `Owner` (to create role assignments). <br> *(Terraform only)* On the **state storage account**: `Storage Blob Data Contributor` (state uses your Azure AD identity, not keys). |
| 📊 **App Insights instances** | You need each one's **resource ID** and **Application ID** (GUID from *App Insights → Configuration → API Access*) |

> 💡 **Don't have an SRE Agent yet?** Create one in the Azure portal first, and make sure it has a UAMI assigned. See [SRE Agent docs](https://learn.microsoft.com/azure/sre-agent/).

---

## 🚀 Quick start

Clone, then follow **either** the Bicep or the Terraform track.

```powershell
git clone https://github.com/<your-org>/connect-app-insights-sre-agent.git
cd connect-app-insights-sre-agent
az login
```

### 🧱 Track A — Bicep

**1. Fill in [`infra/bicep/main.bicepparam`](./infra/bicep/main.bicepparam)** — replace the placeholders:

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
  // …add as many as you need (or auto-populate — see below)
]
```

**2. Point at the agent's subscription:**

```powershell
az account set --subscription <sub-id-that-owns-the-agent>
```

**3. Dry-run with `what-if` (highly recommended):**

```powershell
az deployment group what-if `
  --resource-group <agent-rg> `
  --template-file infra/bicep/main.bicep `
  --parameters infra/bicep/main.bicepparam
```

If anything is red or shows unexpected `Delete` operations, stop and investigate. 🛑

**4. Deploy:**

```powershell
az deployment group create `
  --name sre-appinsights-connectors-$(Get-Date -Format yyyyMMddHHmm) `
  --resource-group <agent-rg> `
  --template-file infra/bicep/main.bicep `
  --parameters infra/bicep/main.bicepparam
```

### 🌍 Track B — Terraform

Terraform stores state in a **remote azurerm backend**, authenticated with your `az login` identity (Azure AD — no storage keys). The backend is declared with **partial config** in [`infra/tf/providers.tf`](./infra/tf/providers.tf) (empty `backend "azurerm" {}`), so the concrete state-storage coordinates aren't committed — you supply them at init time from a local, gitignored `backend.hcl`:

```powershell
cd infra/tf
cp backend.hcl.example backend.hcl   # then edit backend.hcl with your storage account / container / key
```

| Setting | Notes |
|---|---|
| `subscription_id` | Subscription of the state storage account |
| `resource_group_name` | RG of the state storage account |
| `storage_account_name` | Storage account holding the state |
| `container_name` | Blob container (must already exist) |
| `key` | State blob name, e.g. `connect-app-insights-sre-agent.tfstate` |
| `use_azuread_auth` | `true` — auth with your `az login` identity (no keys) |

> Make sure the container exists and you have **Storage Blob Data Contributor** on the storage account. `backend.hcl` is gitignored so your values stay local.

**1. Fill in [`infra/tf/terraform.tfvars`](./infra/tf/terraform.tfvars)** — replace the placeholders:

```hcl
subscription_id     = "<sub-id-that-owns-the-agent>"
resource_group_name = "<agent-rg>"
agent_name          = "my-sre-agent"

uami_principal_id = "<uami-principal-id>"
uami_resource_id  = "/subscriptions/…/…/userAssignedIdentities/<uami-name>"

app_insights_instances = [
  {
    name        = "my-app-insights-prod"
    resource_id = "/subscriptions/…/resourceGroups/…/providers/Microsoft.Insights/components/…"
    app_id      = "00000000-0000-0000-0000-000000000000"
  },
  # …add as many as you need (or auto-populate — see below)
]
```

**2. Init, plan, apply** (from the `infra/tf` directory):

```powershell
cd infra/tf
terraform init -backend-config=backend.hcl   # backend.hcl from the step above
terraform plan      # 👀 review — this is your "what-if"
terraform apply
cd ../..
```

Either way — that's it! 🎉 The agent should be able to query telemetry from all listed App Insights instances within a minute or two.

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

**Bulk-discover across many subscriptions**: don't hand-craft this — jump to [🪄 Auto-populate the instances](#-auto-populate-the-instances) below.
</details>

---

## 🪄 Auto-populate the instances

Hand-maintaining the instances list gets old fast when you have dozens of App Insights across many subscriptions. Use [`scripts/Update-AppInsightsInstances.ps1`](./scripts/Update-AppInsightsInstances.ps1) to scan a set of subscriptions, resource groups, and/or **tag selectors** via **Azure Resource Graph** and rewrite the array for you — into **either** the Bicep param file **or** the Terraform tfvars, selected with `-Backend`.

### ✨ What it does

- Runs one Resource Graph query per scope (batched, paged), pulling `name`, `id`, and `AppId` for every `Microsoft.Insights/components` resource in range.
- **`-Backend bicep`** (default) rewrites `param appInsightsInstances = [ … ]` in `infra/bicep/main.bicepparam`. **`-Backend tf`** rewrites `app_insights_instances = [ … ]` in `infra/tf/terraform.tfvars` (HCL syntax).
- **Tag filtering** (optional): narrow results to resources whose tags — or whose parent RG's tags — match a key/value selector. Multiple tags combine as `And` (default) or `Or`.
- **Tags-only mode**: pass just `-Tags` (no subs / RGs) and every enabled subscription visible to the signed-in identity is scanned.
- **Smart de-dup**: if you pass a subscription in `-Subscriptions`, any `-ResourceGroups` entry inside that same sub is silently skipped.
- Groups the results by subscription with comment banners, matching the hand-written style of each param file.
- **Warns** (both backends) if any App Insights name would produce a connector name over the **32-character** limit, so you catch it at scan time rather than at deploy. Shorten the offending `name` before deploying.
- Splices the new block into the file; the rest of the file is left untouched. Supports `-WhatIf` to preview without writing.

> ⚠️ **Non-additive.** Each run **replaces** the entire instances array with exactly what the current scan returns — App Insights outside the scopes/tags you pass will be dropped from the file. Always run with `-WhatIf` first (or `git diff` after) if you're unsure. Because both Bicep (incremental mode) and Terraform apply reconcile forward, dropping an entry from the file does **not** by itself tear down an already-created connector or role assignment on the next run — see [Idempotency & updates](#-idempotency--updates).

### 🚀 Usage

```powershell
# Bicep (default) — full-sub scans for two subs, plus one specific RG in a third sub
./scripts/Update-AppInsightsInstances.ps1 `
  -Subscriptions '<sub-id-1>','<sub-id-2>' `
  -ResourceGroups '<sub-id-3>/<rg-name>'

# Terraform — same scan, written to infra/tf/terraform.tfvars
./scripts/Update-AppInsightsInstances.ps1 -Backend tf `
  -Subscriptions '<sub-id-1>','<sub-id-2>'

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

# Preview only — prints the new block, doesn't touch the file (works for either backend)
./scripts/Update-AppInsightsInstances.ps1 -Backend tf -Subscriptions '<sub-A>' -WhatIf
```

### 📥 Parameters

| Param | Type | Description |
|---|---|---|
| `-Backend` | `bicep` \| `tf` | Which param file to write. `bicep` (default) → `infra/bicep/main.bicepparam`; `tf` → `infra/tf/terraform.tfvars`. |
| `-Subscriptions` | `string[]` | Subscription IDs to scan in full. |
| `-ResourceGroups` | `string[]` | Entries in the form `subscriptionId/resourceGroupName`. Ignored if the sub is already in `-Subscriptions`. |
| `-Tags` | `string[]` | Tag selectors as `key=value` (exact, case-insensitive) or bare `key` (presence check — any value). Matches tags on the App Insights resource **or** its parent RG. Can be used on its own — enumerates all enabled subs when no `-Subscriptions`/`-ResourceGroups` given. |
| `-TagMatch` | `And` \| `Or` | How to combine multiple `-Tags` entries. Defaults to `And`. |
| `-ParamFile` | `string` | Override the target file. Aliased `-BicepParamFile`. Defaults per `-Backend`. |
| `-WhatIf` | `switch` | Preview the new block without writing. |

At least one of `-Subscriptions`, `-ResourceGroups`, or `-Tags` is required. Needs `az` on PATH and a completed `az login`. The signed-in principal needs at least **Reader** on the target scopes for Resource Graph to return the resources.

### 🤖 Alternative: let Copilot pick the resources for you

For **more exotic filters** the flags don't express — "the App Insights behind these specific App Services", "everything except RGs matching `*-sandbox`", arbitrary boolean combos — use GitHub Copilot Chat (with the Azure MCP tools enabled). It can query Resource Graph freely and edit `infra/bicep/main.bicepparam` or `infra/tf/terraform.tfvars` directly. Ask it to show you the proposed block first, then write it on your approval.

---

## 🧩 Parameter reference

| Bicep param | Terraform variable | Type | Description |
|---|---|---|---|
| `agentName` | `agent_name` | `string` | Name of the existing `Microsoft.App/agents` in the target RG |
| — *(implicit RG scope)* | `resource_group_name` | `string` | RG that contains the agent. Bicep infers it from the deployment's `-g`; Terraform needs it explicitly. |
| — *(implicit `az account`)* | `subscription_id` | `string` | Subscription that owns the agent. Bicep infers it from `az account set`; Terraform needs it explicitly. |
| `uamiPrincipalId` | `uami_principal_id` | `string` | Principal (object) ID of the agent's UAMI — used for the role assignments |
| `uamiResourceId` | `uami_resource_id` | `string` | Full ARM resource ID of the UAMI — used as the connector's `identity` |
| `appInsightsInstances` | `app_insights_instances` | `array` / `list(object)` | One entry per App Insights to wire up |

Each instance entry:

| Bicep field | Terraform field | Description |
|---|---|---|
| `name` | `name` | Connector's child resource name under the agent. Must be unique per agent and **≤ 32 characters** (Agent DataConnector limit — Terraform blocks longer names at `plan`; Bicep fails with a 400 mid-deploy). Kebab-case recommended. |
| `resourceId` | `resource_id` | Full ARM ID of the App Insights component. May live in *any* sub/RG you have RBAC over. |
| `appId` | `app_id` | Application ID GUID (from *Configuration → API Access*). |

---

## 🔐 Security & RBAC

For each App Insights instance the deployment creates **two** role assignments, both scoped tightly to the individual resource:

| Role | Why | Role Definition ID |
|---|---|---|
| **Reader** | Control-plane visibility of the resource | `acdd72a7-3385-48ef-bd42-f606fba81ae7` |
| **Monitoring Reader** | Query telemetry and logs — the one that actually lets the agent *see data* | `43d0d8ad-25c7-4714-9337-8ba259a9fe05` |

> 🎯 **Least privilege**: assignments are scoped to each App Insights, not to the RG or subscription.

- **Bicep** names the assignments deterministically (`guid(scope, principal, role)`), so re-running is idempotent — no duplicates, no drift.
- **Terraform** tracks each assignment in its remote state, so `terraform apply` is idempotent too. (Because state is the source of truth, avoid deploying the *same* App Insights with both Bicep and Terraform — you'd get a "role assignment already exists" conflict.)

---

## 🔁 Idempotency & updates

- **Re-run any time** — nothing gets duplicated or clobbered.
- **Add a new App Insights**: append it to the instances array and redeploy / re-apply.

### ⚠️ Removing an entry behaves differently per tool

| Action | Bicep (`az deployment group create`, incremental) | Terraform (`terraform apply`) |
|---|---|---|
| ➕ Add an App Insights | Creates connector + role assignments | Creates connector + role assignments |
| 🔄 Change `appId` / `resourceId` for an existing entry | Updates the connector in place | Updates the connector in place |
| ➖ Remove an entry from the array | **Nothing** — the old connector and role assignments stay until you clean them up out-of-band | **Destroys** the connector and role assignments for that entry (they're tracked in state) |

> 🧠 The key difference: Bicep incremental deployments never delete resources absent from the template, but Terraform reconciles state to config and **will** remove what you drop. Run `terraform plan` and read it before applying. The same applies when using [`scripts/Update-AppInsightsInstances.ps1`](./scripts/Update-AppInsightsInstances.ps1) — a narrower scan drops entries from the file, which Terraform will then tear down on the next apply (Bicep will not).

---

## 🛠️ Troubleshooting

<details>
<summary><strong>❌ <code>AuthorizationFailed</code> on one of the role assignments</strong></summary>

You don't have `Microsoft.Authorization/roleAssignments/write` on that App Insights (or its RG). Ask the resource owner for **User Access Administrator** or **Owner** on that scope.
</details>

<details>
<summary><strong>❌ <code>ResourceNotFound</code> for the agent</strong></summary>

Your RG doesn't contain an agent by that name (Bicep: `-g <agent-rg>`; Terraform: `resource_group_name`). Confirm with:
```powershell
az resource show --resource-type Microsoft.App/agents --name <agentName> -g <agent-rg>
```
</details>

<details>
<summary><strong>❌ <code>InvalidRequestParameter</code> — "Agent DataConnector name '…' exceeds 32 characters"</strong></summary>

A connector's `name` is longer than the Agent DataConnector RP's 32-character limit. The connector `name` defaults to the App Insights resource name, and some are just too long.

- **Terraform** catches this at `terraform plan` — a variable validation fails and names the offenders before anything deploys.
- **Bicep** has no pre-flight check, so it surfaces as this 400 partway through `az deployment group create` (connectors deploy one at a time, so earlier ones may already exist).

**Fix**: shorten the `name` field for the offending entry in `infra/tf/terraform.tfvars` or `infra/bicep/main.bicepparam` to ≤ 32 chars (only `name` is capped — `resourceId`/`resource_id` and `appId`/`app_id` are unaffected), then re-run. The [populate script](#-auto-populate-the-instances) also **warns** about over-long names at scan time so you can fix them before deploying.
</details>

<details>
<summary><strong>❌ Terraform: <code>Error acquiring the state lock</code> / backend auth failure</strong></summary>

- You need **Storage Blob Data Contributor** on the state storage account (state uses `use_azuread_auth`, i.e. your `az login` identity — not storage keys).
- Confirm the container named in `backend.hcl` exists in that account.
- Make sure you ran `az login`, that `terraform init -backend-config=backend.hcl` succeeded, and the active subscription can reach the storage account.
</details>

<details>
<summary><strong>⚠️ Bicep warning: <em>Resource type "Microsoft.App/agents@..." does not have types available</em></strong></summary>

The SRE Agent RP is still in preview and Bicep doesn't ship its type index yet. Terraform's `azapi` provider hits the same preview RP, which is why `schema_validation_enabled = false` is set on the connector. **Informational only** — does not block deployment.
</details>

<details>
<summary><strong>😕 Agent shows the connector but returns no data</strong></summary>

- Verify the connector's `identity` is your UAMI's **resource ID** (not `'system'`).
- Confirm both role assignments actually landed on the App Insights: <br>
  `az role assignment list --scope <ai-resource-id> --assignee <uami-principal-id> -o table`
- Wait a minute or two — RBAC propagation isn't always instant.
</details>

<details>
<summary><strong>🧨 Deployment shows unexpected <code>Delete</code>s / destroys</strong></summary>

You may have hand-edited connectors on the agent that aren't in your instances array (Bicep `what-if`), or dropped an entry that Terraform now wants to destroy (`terraform plan`). Either add them back to the array, or accept the removal. Never blindly apply a plan whose output shows deletes you didn't intend.
</details>

---

## 🧑‍💻 Contributing / customising

Want to add more connector types (Log Analytics, Monitor, custom MCP)?

- **Bicep**: copy the loop in `infra/bicep/modules/app-insights-connectors.bicep`, swap `dataConnectorType: 'AppInsights'` for the new type, and tweak `extendedProperties`.
- **Terraform**: add another `azapi_resource` in `infra/tf/connectors.tf` with the new `dataConnectorType`.

Issues and PRs welcome! 💚

---

## 📄 License

MIT — do whatever you want, just don't blame us if you rm -rf your subscription. 😉
