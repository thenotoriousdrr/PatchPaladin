@{
    RootModule        = 'PatchPaladin.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '3d6f0c7e-6a51-4b8e-9a7f-2f1c5b8e9d42'
    Author            = 'Donna Ryan'
    CompanyName       = '@TheNotoriousDRR'
    Copyright         = '(c) 2026 thenotoriousdrr. MIT License.'
    Description       = 'Finds and downloads x64 Windows 10, Windows 11 and Windows Server updates for offline image servicing, using the Microsoft Update Catalog and Microsoft CDN as the source of truth. Replaces OSDSUS / OSDUpdate.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @(
        'Get-PaladinUpdate'
        'Save-PaladinUpdate'
        'Sync-PaladinUpdateStore'
        'Get-PaladinProduct'
        'Find-PaladinCatalogUpdate'
        'Get-PaladinLcuTarget'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
    PrivateData       = @{
        PSData = @{
            LicenseUri   = 'https://github.com/thenotoriousdrr/PatchPaladin/blob/main/LICENSE'
            ProjectUri   = 'https://github.com/thenotoriousdrr/PatchPaladin'
            ReleaseNotes = 'https://github.com/thenotoriousdrr/PatchPaladin/blob/main/CHANGELOG.md'
            Tags         = @('WIM', 'OfflineServicing', 'WindowsUpdate', 'UpdateCatalog', 'DISM', 'WIMWitch', 'Windows', 'PSEdition_Desktop')
        }
    }
}
