# Notes for contributors and coding agents

## Rules

- **Support Windows PowerShell 5.1.** WIM Witch loads this module there. Don't use syntax that needs PowerShell 7.
- **x64 only.** ARM64 and x86 packages are left out on purpose.
- **Never accept a cumulative update file without a catalog hash.** Every file in the set is verified before the JSON is published.
- **Use the live Microsoft Update Catalog.** Don't ship a saved catalog. That is what went stale in OSDSUS.
- **Never commit** updates, logs or test results.

## What WIM Witch depends on

Changing any of these can break [WIM Witch](https://github.com/thenotoriousdrr/WIM-Witch):

- The property names on the objects `Get-PaladinUpdate` returns, listed under **Output object** in the README
- The `<Title>\<FileName>` folder layout. WIM Witch rebuilds the folder name from the title when it removes superseded updates
- The `KB<number>.json` file name and format
- `Get-PaladinLcuTarget` returning one file, and throwing when the set is incomplete
- Errors being thrown when `-ErrorAction Stop` is used. WIM Witch stops the build when its update check fails
- Warnings and `Write-Host` messages, which WIM Witch copies into its log

## Common changes

- **A new Windows release:** add a row to `PatchPaladin\Data\Products.psd1`, then add a test for it. WIM Witch also needs its own check box and version mapping.
- **A new public command:** add it to `FunctionsToExport` in `PatchPaladin.psd1` and to the table in the README.

## Testing

Tests need Pester 5 or later:

```powershell
Invoke-Pester -Path .\Tests -Output Detailed
```

They fake the catalog and downloads. After changing how the catalog is searched or read, also
run a real lookup, such as `Get-PaladinUpdate -UpdateOS 'Windows 11' -UpdateBuild 26H2 -Refresh`.

## Releasing

1. Update `ModuleVersion` in `PatchPaladin\PatchPaladin.psd1`, and `CHANGELOG.md`.
2. Run the tests and a real lookup.
3. Merge to `main`, tag the commit, and publish the `PatchPaladin` folder to the PowerShell Gallery.
4. If WIM Witch needs this version, publish it before WIM Witch.