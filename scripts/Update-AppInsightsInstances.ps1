#Requires -Version 5.1
<#
.SYNOPSIS
    Scans Azure subscriptions, resource groups, and/or tag selectors for Application
    Insights resources and writes them into the `appInsightsInstances` array of
    main.bicepparam.

.DESCRIPTION
    Uses Azure Resource Graph (via `az graph query`) to find all
    Microsoft.Insights/components resources in the specified scopes, then rewrites the
    `param appInsightsInstances = [ ... ]` block of the target .bicepparam file.

    Scopes: any combination of -Subscriptions, -ResourceGroups, and -Tags. Tags may be
    supplied on their own — in which case every enabled subscription visible to the
    caller is scanned and filtered by the tag selector. Tag matches consider tags on the
    App Insights resource OR on its parent resource group.

    Behavior is NON-ADDITIVE / DESTRUCTIVE: the entire existing `appInsightsInstances`
    array is replaced with exactly what the current scan returns. Any App Insights not
    covered by the scopes/tags you pass will be dropped from the file. Nothing else in
    the .bicepparam is modified. Use -WhatIf to preview before writing.

    De-duplication rules:
      - If a subscription is passed in -Subscriptions, ANY -ResourceGroups entry inside
        that subscription is skipped (the whole sub is already being scanned).
      - Resources are deduped by ARM id in case scopes overlap.

.PARAMETER Subscriptions
    Array of subscription IDs to scan in full.

.PARAMETER ResourceGroups
    Array of "subscriptionId/resourceGroupName" strings to scan.
    If the subscriptionId is already in -Subscriptions, this entry is ignored.

.PARAMETER Tags
    Array of tag filters. Each entry is either "key=value" (exact, case-insensitive match)
    or bare "key" (presence check — any value).

    A resource matches a tag entry if the tag is present on the App Insights resource
    itself OR on its parent resource group.

    When -Tags is provided WITHOUT -Subscriptions/-ResourceGroups, the script discovers
    all enabled subscriptions the signed-in identity can see and scans them.

    When -Tags is combined with -Subscriptions/-ResourceGroups, tags act as an additional
    filter inside those scopes.

.PARAMETER TagMatch
    How to combine multiple -Tags entries. 'And' (default) requires every tag to match;
    'Or' requires at least one.

.PARAMETER BicepParamFile
    Path to the .bicepparam file to update. Defaults to ../main.bicepparam relative to
    this script.

.PARAMETER WhatIf
    Show the proposed new block without writing to disk.

.EXAMPLE
    ./Update-AppInsightsInstances.ps1 `
        -Subscriptions '<sub-id-1>','<sub-id-2>' `
        -ResourceGroups '<sub-id-3>/<rg-name>'

.EXAMPLE
    # Sub A is scanned fully; the RG entry for sub A is ignored automatically.
    ./Update-AppInsightsInstances.ps1 `
        -Subscriptions '<sub-A>' `
        -ResourceGroups '<sub-A>/rg-ignored','<sub-B>/rg-scanned'

.EXAMPLE
    # Tags-only: scan every enabled subscription for App Insights tagged env=prod AND team=sre
    # (matches tags on the resource OR its parent RG).
    ./Update-AppInsightsInstances.ps1 -Tags 'env=prod','team=sre'

.EXAMPLE
    # Tag filter narrows a subscription scan; presence check on 'owner', OR-combined.
    ./Update-AppInsightsInstances.ps1 `
        -Subscriptions '<sub-A>' `
        -Tags 'env=prod','owner' `
        -TagMatch Or
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string[]] $Subscriptions = @(),

    [string[]] $ResourceGroups = @(),

    [string[]] $Tags = @(),

    [ValidateSet('And', 'Or')]
    [string] $TagMatch = 'And',

    [string] $BicepParamFile = (Join-Path $PSScriptRoot '..\main.bicepparam')
)

$ErrorActionPreference = 'Stop'

# ─────────────────────────── Pre-flight ───────────────────────────

if ($Subscriptions.Count -eq 0 -and $ResourceGroups.Count -eq 0 -and $Tags.Count -eq 0) {
    throw "Provide at least one value in -Subscriptions, -ResourceGroups, or -Tags."
}

if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
    throw "Azure CLI ('az') is required but was not found on PATH."
}

# Verify login
try {
    az account show --only-show-errors 1>$null 2>$null
    if ($LASTEXITCODE -ne 0) { throw "not logged in" }
} catch {
    throw "You are not logged in to Azure CLI. Run 'az login' first."
}

$BicepParamFile = (Resolve-Path $BicepParamFile).Path
Write-Host "Target file: $BicepParamFile"

# ─────────────────────── Normalize / dedupe scopes ───────────────────────

$subSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
foreach ($s in $Subscriptions) {
    if ([string]::IsNullOrWhiteSpace($s)) { continue }
    [void] $subSet.Add($s.Trim())
}

$rgScopes = New-Object System.Collections.Generic.List[object]
foreach ($spec in $ResourceGroups) {
    if ([string]::IsNullOrWhiteSpace($spec)) { continue }
    $parts = $spec.Trim().Split('/', 2)
    if ($parts.Count -ne 2 -or [string]::IsNullOrWhiteSpace($parts[0]) -or [string]::IsNullOrWhiteSpace($parts[1])) {
        Write-Warning "Skipping malformed -ResourceGroups entry '$spec' (expected 'subscriptionId/resourceGroupName')."
        continue
    }
    $sub = $parts[0]; $rg = $parts[1]

    if ($subSet.Contains($sub)) {
        Write-Host "  ⏭  Skipping RG '$rg' — subscription '$sub' is already being scanned in full."
        continue
    }
    $rgScopes.Add([pscustomobject]@{ Subscription = $sub; ResourceGroup = $rg })
}

# ─────────────────────── Parse tag filters ───────────────────────

$parsedTags = New-Object System.Collections.Generic.List[object]
foreach ($t in $Tags) {
    if ([string]::IsNullOrWhiteSpace($t)) { continue }
    $idx = $t.IndexOf('=')
    if ($idx -lt 0) {
        $parsedTags.Add([pscustomobject]@{ Key = $t.Trim(); Value = $null })
    } else {
        $k = $t.Substring(0, $idx).Trim()
        $v = $t.Substring($idx + 1)
        if ([string]::IsNullOrWhiteSpace($k)) {
            Write-Warning "Skipping malformed -Tags entry '$t' (empty key)."
            continue
        }
        $parsedTags.Add([pscustomobject]@{ Key = $k; Value = $v })
    }
}

# ── Tags-only: discover all enabled subscriptions the caller can see ──

if ($subSet.Count -eq 0 -and $rgScopes.Count -eq 0 -and $parsedTags.Count -gt 0) {
    Write-Host "No -Subscriptions/-ResourceGroups given; enumerating enabled subscriptions..."
    $rawSubs = az account list --query "[?state=='Enabled'].id" -o tsv --only-show-errors
    if ($LASTEXITCODE -ne 0) { throw "Failed to enumerate subscriptions via 'az account list'." }
    foreach ($line in ($rawSubs -split "`r?`n")) {
        $id = $line.Trim()
        if ($id) { [void] $subSet.Add($id) }
    }
    if ($subSet.Count -eq 0) {
        throw "'az account list' returned no enabled subscriptions."
    }
    Write-Host "   -> discovered $($subSet.Count) enabled subscription(s)."
}

Write-Host ""
Write-Host "Scopes to scan:"
foreach ($s in $subSet) { Write-Host "  • Subscription $s (full)" }
foreach ($r in $rgScopes) { Write-Host "  • $($r.Subscription) / $($r.ResourceGroup)" }
if ($parsedTags.Count -gt 0) {
    Write-Host ""
    Write-Host "Tag filter (match=$TagMatch, resource OR resource-group tags):"
    foreach ($p in $parsedTags) {
        if ($null -eq $p.Value) { Write-Host "  • $($p.Key) (any value)" }
        else                    { Write-Host "  • $($p.Key) = $($p.Value)" }
    }
}
Write-Host ""

# ─────────────────────── Build tag KQL clause ───────────────────────

function Get-TagKqlFragments {
    param(
        [Parameter(Mandatory)] [System.Collections.IEnumerable] $ParsedTags,
        [Parameter(Mandatory)] [ValidateSet('And', 'Or')] [string] $Match
    )

    $tagList = @($ParsedTags)
    if ($tagList.Count -eq 0) {
        return [pscustomobject]@{ JoinClause = ''; WhereClause = '' }
    }

    # Join to ResourceContainers so we can see the parent RG's tags alongside the resource's own.
    $joinClause = "| extend _rgId = tolower(strcat(subscriptionId, '/', resourceGroup)) | join kind=leftouter (ResourceContainers | where type =~ 'microsoft.resources/subscriptions/resourcegroups' | project _rgId = tolower(strcat(subscriptionId, '/', name)), rgTags = tags) on _rgId"

    $clauses = foreach ($t in $tagList) {
        $k = $t.Key.Replace("'", "''")
        if ($null -eq $t.Value) {
            "(isnotempty(tostring(tags['$k'])) or isnotempty(tostring(rgTags['$k'])))"
        } else {
            $v = $t.Value.Replace("'", "''")
            "(tostring(tags['$k']) =~ '$v' or tostring(rgTags['$k']) =~ '$v')"
        }
    }
    $joiner = if ($Match -eq 'And') { ' and ' } else { ' or ' }
    $whereClause = '| where ' + ($clauses -join $joiner)

    return [pscustomobject]@{ JoinClause = $joinClause; WhereClause = $whereClause }
}

$tagKql = Get-TagKqlFragments -ParsedTags $parsedTags -Match $TagMatch

# ─────────────────────────── Resource Graph ───────────────────────────

function Invoke-Graph {
    param(
        [Parameter(Mandatory)] [string]   $Query,
        [Parameter(Mandatory)] [string[]] $SubscriptionIds
    )

    # Collapse to a single line. On Windows, `az` is a .cmd shim that routes args
    # through cmd.exe — multi-line strings passed to -q get truncated at the first
    # newline, which silently drops every KQL filter after `Resources`. Single-line
    # queries dodge that entirely.
    $singleLine = (
        $Query -split "`r?`n" |
            ForEach-Object { $_.Trim() } |
            Where-Object   { $_ }
    ) -join ' '

    $pageSize = 1000   # Resource Graph hard cap per page
    $all      = New-Object System.Collections.Generic.List[object]
    $skip     = 0

    while ($true) {
        $cliArgs = @(
            'graph', 'query',
            '--first', $pageSize,
            '--skip',  $skip,
            '-o',      'json',
            '--only-show-errors',
            '-q',      $singleLine,
            # NOTE: `--subscriptions` on `az graph query` is nargs='+', so all IDs
            # must follow a SINGLE flag. Repeating the flag causes argparse to
            # overwrite prior values, silently limiting the query to the last ID.
            '--subscriptions'
        )
        $cliArgs += $SubscriptionIds

        $raw = & az @cliArgs
        if ($LASTEXITCODE -ne 0) {
            throw "az graph query failed for subscriptions: $($SubscriptionIds -join ', ')"
        }

        $resp = $raw | ConvertFrom-Json
        # `az graph query` normally wraps results as { data: [...] }, but be tolerant.
        $page = if ($null -ne $resp -and $resp.PSObject.Properties.Name -contains 'data') {
            @($resp.data)
        } else {
            @($resp)
        }

        $pageCount = $page.Count
        if ($pageCount -eq 0) { break }

        foreach ($item in $page) { [void] $all.Add($item) }

        # Stop when the last page is short. Also warn if we're about to bust
        # the Resource Graph skip-based paging ceiling (~10k rows).
        if ($pageCount -lt $pageSize) { break }
        $skip += $pageCount
        if ($skip -ge 10000) {
            Write-Warning "Hit Resource Graph paging ceiling of 10,000 rows — results may be incomplete. Narrow your scopes."
            break
        }
    }

    return , $all.ToArray()
}

# Single-line KQL — see note in Invoke-Graph about `az` on Windows.
$baseFilter     = "| where type =~ 'microsoft.insights/components'"
$baseProjection = "| project name, id, subscriptionId, resourceGroup, appId = tostring(properties.AppId) | order by subscriptionId asc, name asc"

# Optional tag-filter fragments (empty strings when -Tags not provided → zero query overhead).
$tagJoin  = $tagKql.JoinClause
$tagWhere = $tagKql.WhereClause

$results = New-Object System.Collections.Generic.List[object]

# Full-subscription scans (batched — Resource Graph accepts multiple --subscriptions)
if ($subSet.Count -gt 0) {
    $subArr = @($subSet)
    Write-Host "🔍 Scanning $($subArr.Count) subscription(s) in full..."
    $q = "Resources $baseFilter $tagJoin $tagWhere $baseProjection"
    $rows = Invoke-Graph -Query $q -SubscriptionIds $subArr
    Write-Host "   → found $($rows.Count) App Insights resource(s)."
    foreach ($r in $rows) { [void] $results.Add($r) }
}

# Per-RG scans
foreach ($scope in $rgScopes) {
    Write-Host "🔍 Scanning $($scope.Subscription) / $($scope.ResourceGroup)..."
    # KQL string escape: single quotes doubled
    $rgEscaped = $scope.ResourceGroup.Replace("'", "''")
    $q = "Resources $baseFilter | where resourceGroup =~ '$rgEscaped' $tagJoin $tagWhere $baseProjection"
    $rows = Invoke-Graph -Query $q -SubscriptionIds @($scope.Subscription)
    Write-Host "   → found $($rows.Count) App Insights resource(s)."
    foreach ($r in $rows) { [void] $results.Add($r) }
}

# Dedupe by ARM id (case-insensitive)
$deduped = $results |
    Group-Object { $_.id.ToLowerInvariant() } |
    ForEach-Object { $_.Group[0] }

Write-Host ""
Write-Host "Total unique App Insights resources: $($deduped.Count)"

if ($deduped.Count -eq 0) {
    Write-Warning "No App Insights resources found. main.bicepparam will not be modified."
    return
}

# ─────────────────────────── Build the new block ───────────────────────────

$sb = [System.Text.StringBuilder]::new()
[void] $sb.AppendLine('param appInsightsInstances = [')

$grouped = $deduped | Group-Object subscriptionId | Sort-Object Name
foreach ($g in $grouped) {
    [void] $sb.AppendLine("  // ─── Subscription $($g.Name) ───")
    foreach ($ai in ($g.Group | Sort-Object name)) {
        if ([string]::IsNullOrWhiteSpace($ai.appId)) {
            Write-Warning "  ⚠  '$($ai.name)' has no AppId — skipping."
            continue
        }
        [void] $sb.AppendLine('  {')
        [void] $sb.AppendLine("    name: '$($ai.name)'")
        [void] $sb.AppendLine("    resourceId: '$($ai.id)'")
        [void] $sb.AppendLine("    appId: '$($ai.appId)'")
        [void] $sb.AppendLine('  }')
    }
}
[void] $sb.Append(']')
$newBlock = $sb.ToString()

# ─────────────────────────── Splice into the file ───────────────────────────

$content = Get-Content -LiteralPath $BicepParamFile -Raw

# Match the whole `param appInsightsInstances = [ ... ]` block (multi-line, non-greedy).
# The trailing `\]` anchor is not required to be at start of line, which is more robust.
$pattern = '(?ms)^param\s+appInsightsInstances\s*=\s*\[.*?^\]'
if ($content -notmatch $pattern) {
    throw "Could not locate 'param appInsightsInstances = [ ... ]' block in $BicepParamFile."
}

$newContent = [regex]::Replace(
    $content,
    $pattern,
    [System.Text.RegularExpressions.MatchEvaluator] { param($m) $newBlock },
    [System.Text.RegularExpressions.RegexOptions]::Multiline -bor [System.Text.RegularExpressions.RegexOptions]::Singleline
)

if ($PSCmdlet.ShouldProcess($BicepParamFile, 'Update appInsightsInstances block')) {
    # Preserve original line endings if possible
    $encoding = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($BicepParamFile, $newContent, $encoding)
    Write-Host ""
    Write-Host "✅ Updated $BicepParamFile"
} else {
    Write-Host ""
    Write-Host "─── Proposed new block (WhatIf) ───"
    Write-Host $newBlock
}
