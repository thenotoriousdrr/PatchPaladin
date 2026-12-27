function Sync-PaladinUpdateStore {
    <#
    .SYNOPSIS
    Brings an offline-servicing update store up to date (replaces WIM Witch download-patches + check-superceded).

    .DESCRIPTION
    For each selected product, downloads the current updates into
        <Path>\<UpdateOS>\<UpdateBuild>\<Folder>\<Title>\<FileName>
    and (unless -KeepSuperseded) removes Title folders and files that are no longer current.

    This is the folder layout WIM Witch's Apply-Updates consumes. Folder names match WIM Witch:
        SSU, LCU, DotNet, DotNetCU, AdobeSU, Optional, Dynamic (SetupDU), SafeOS (ComponentDU SafeOS)

    Only group folders that were part of this sync are pruned.

    .PARAMETER Path
    Root of the update store, e.g. the WIM Witch 'updates' folder.

    .PARAMETER UpdateGroup
    Defaults to SSU, LCU, DotNet, DotNetCU. AdobeSU and Optional can be selected explicitly.

    .PARAMETER IncludeDynamic
    Also sync Setup Dynamic Updates (Dynamic folder).

    .PARAMETER IncludeSafeOS
    Also sync Safe OS Dynamic Updates (SafeOS folder) for WinRE servicing.

    .EXAMPLE
    Sync-PaladinUpdateStore -Path C:\WIMWitch\updates -UpdateOS 'Windows 11' -UpdateBuild 24H2 -IncludeDynamic

    .EXAMPLE
    Sync-PaladinUpdateStore -Path D:\Updates -UpdateOS 'Windows Server' -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [ValidateSet('Windows 10', 'Windows 11', 'Windows Server')]
        [string[]]$UpdateOS,

        [string[]]$UpdateBuild,

        [ValidateSet('SSU', 'LCU', 'DotNetCU', 'DotNet', 'AdobeSU', 'Optional', 'SetupDU', 'ComponentDU SafeOS')]
        [string[]]$UpdateGroup = @('SSU', 'LCU', 'DotNet', 'DotNetCU'),

        [switch]$IncludeDynamic,
        [switch]$IncludeSafeOS,
        [switch]$IncludePreview,
        [switch]$KeepSuperseded,
        [switch]$Refresh,
        [switch]$NoBits
    )

    $groups = @($UpdateGroup)
    if ($IncludeDynamic) { $groups += 'SetupDU' }
    if ($IncludeSafeOS) { $groups += 'ComponentDU SafeOS' }
    $groups = @($groups | Sort-Object -Unique)

    $products = @((Get-PaladinData).Products | Where-Object {
            (-not $UpdateOS -or $UpdateOS -contains $_.UpdateOS) -and
            (-not $UpdateBuild -or $UpdateBuild -contains $_.UpdateBuild)
        })
    if (-not $products) {
        Write-Warning "No supported product matches UpdateOS '$UpdateOS' / UpdateBuild '$UpdateBuild'."
        return
    }

    foreach ($product in $products) {
        Write-Host "Patch Paladin: $($product.Catalog)" -ForegroundColor Green
        $current = @(Get-PaladinUpdate -UpdateOS $product.UpdateOS -UpdateBuild $product.UpdateBuild -UpdateGroup $groups `
                -IncludePreview:$IncludePreview -Refresh:$Refresh)

        foreach ($group in $groups) {
            $groupRoot = Join-Path $Path (Join-Path $product.UpdateOS (Join-Path $product.UpdateBuild (Get-PaladinStoreFolderName -UpdateGroup $group)))
            $groupUpdates = @($current | Where-Object { $_.UpdateGroup -eq $group })

            if ($groupUpdates) {
                $groupUpdates | Save-PaladinUpdate -DownloadPath $groupRoot -NoBits:$NoBits -ErrorAction Stop
                if (-not $KeepSuperseded) {
                    Remove-PaladinStaleContent -GroupRoot $groupRoot -Current $groupUpdates
                }
            }
            else {
                Write-Verbose "No current $group updates for $($product.Catalog)"
            }
        }
    }
}

function Get-PaladinStoreFolderName {
    param([Parameter(Mandatory)][string]$UpdateGroup)
    switch ($UpdateGroup) {
        'SetupDU'            { 'Dynamic' }
        'ComponentDU SafeOS' { 'SafeOS' }
        default              { $UpdateGroup }
    }
}

function Remove-PaladinStaleContent {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$GroupRoot, [object[]]$Current)

    if (-not (Test-Path -LiteralPath $GroupRoot)) { return }

    $currentFolders = @{}
    foreach ($u in $Current) {
        $name = ConvertTo-PaladinSafePathName -Name $u.Title
        if (-not $currentFolders.ContainsKey($name)) { $currentFolders[$name] = @() }
        $currentFolders[$name] += $u.FileName
        if ($u.UpdateGroup -eq 'LCU' -and $u.KBNumber -match '^\d+$') {
            $currentFolders[$name] += "KB$($u.KBNumber).json"
        }
    }

    foreach ($folder in Get-ChildItem -LiteralPath $GroupRoot -Directory) {
        if (-not $currentFolders.ContainsKey($folder.Name)) {
            if ($PSCmdlet.ShouldProcess($folder.FullName, 'Remove superseded update')) {
                Write-Host "Removing superseded: $($folder.Name)" -ForegroundColor Yellow
                Remove-Item -LiteralPath $folder.FullName -Recurse -Force
            }
            continue
        }
        foreach ($file in Get-ChildItem -LiteralPath $folder.FullName -File) {
            if ($currentFolders[$folder.Name] -notcontains $file.Name) {
                if ($PSCmdlet.ShouldProcess($file.FullName, 'Remove stale file')) {
                    Remove-Item -LiteralPath $file.FullName -Force
                }
            }
        }
    }
}
