function Find-PaladinCatalogUpdate {
    <#
    .SYNOPSIS
    Runs a raw Microsoft Update Catalog search.

    .DESCRIPTION
    Returns catalog rows (UpdateId, Title, Products, Classification, LastUpdated, Size) for any
    query, without product filtering, classification or caching. Use -ResolveFiles to also return
    the CDN download URLs and hashes.

    .EXAMPLE
    Find-PaladinCatalogUpdate -Query 'KB5043080'

    .EXAMPLE
    Find-PaladinCatalogUpdate -Query '"Safe OS Dynamic Update" "Windows 11 Version 24H2" x64' -ResolveFiles
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Query,

        [ValidateRange(1, 40)]
        [int]$MaxPages = 5,

        [switch]$ResolveFiles
    )

    $rows = @(Search-PaladinCatalog -Query $Query -MaxPages $MaxPages)
    if (-not $ResolveFiles) { return $rows }

    $files = @{}
    if ($rows) {
        foreach ($g in (Get-PaladinCatalogFile -UpdateId @($rows.UpdateId) | Group-Object UpdateId)) { $files[$g.Name] = @($g.Group) }
    }
    foreach ($r in $rows) {
        $r | Add-Member -NotePropertyName Files -NotePropertyValue @($files[$r.UpdateId]) -PassThru
    }
}

