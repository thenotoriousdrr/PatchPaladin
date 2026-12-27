function Get-PaladinProduct {
    <#
    .SYNOPSIS
    Lists the Windows servicing branches Patch Paladin knows how to query.

    .DESCRIPTION
    Products are defined in Data\Products.psd1. Add a new entry there to support a new release.

    .EXAMPLE
    Get-PaladinProduct | Format-Table
    #>
    [CmdletBinding()]
    param()

    foreach ($p in (Get-PaladinData).Products) {
        [pscustomobject]@{
            Catalog     = $p.Catalog
            UpdateOS    = $p.UpdateOS
            UpdateBuild = $p.UpdateBuild
            UpdateArch  = 'x64'
            SearchName  = $p.SearchName
        }
    }
}
