# Patch Paladin

Patch Paladin finds and downloads **x64 Windows 10, Windows 11 and Windows Server** updates for
**offline image servicing**. It queries the **Microsoft Update Catalog** live and downloads from the
**Microsoft CDN**, so it replaces the frozen OSDSUS catalog and the OSDUpdate download functions.

Office is out of scope (MSP-based Office updates cannot be applied offline to a WIM).

## Install

Patch Paladin needs Windows PowerShell 5.1. Install it from the
[PowerShell Gallery](https://www.powershellgallery.com/packages/PatchPaladin):

```powershell
Install-Module PatchPaladin
```

Without administrator rights, add `-Scope CurrentUser`. For WIM Witch, install it from PowerShell
running as administrator, so that it is available to the account that runs WIM Witch.

## Why

OSDSUS is not a service. It is a set of WSUS exports (`Catalogs\*.xml`) shipped inside the module,
and it is only as current as the last published version (24.9.13.1, September 2024). OSDUpdate's
`Get-OSDUpdate` simply calls `Get-OSDSUS`, and `Get-DownOSDUpdate` BITS-downloads each record's
`OriginUri` without verifying it. Patch Paladin keeps the same record shape and folder layout but
sources everything from the catalog at run time, and verifies every download.

## Commands

| Command | Replaces | Purpose |
|---|---|---|
| `Get-PaladinUpdate` | `Get-OSDSUS`, `Get-OSDUpdate` | Current updates, one object per file, OSDSUS-compatible properties |
| `Save-PaladinUpdate` | `Get-DownOSDUpdate` | Download to `<DownloadPath>\<Title>\<FileName>` with SHA256 verification |
| `Sync-PaladinUpdateStore` | WIM Witch `download-patches` + `check-superceded` | Maintain `<Root>\<OS>\<Build>\<Group>\<Title>\<File>` and prune superseded content |
| `Get-PaladinLcuTarget` | – | Validate a local LCU set and return only its target MSU for DISM |
| `Get-PaladinProduct` | – | List supported servicing branches |
| `Find-PaladinCatalogUpdate` | – | Raw catalog search (optionally with download files) |

```powershell
Get-PaladinProduct

# What is current for Windows 11 24H2?
Get-PaladinUpdate -UpdateOS 'Windows 11' -UpdateBuild 24H2

# OSDUpdate-style pipeline
Get-PaladinUpdate -UpdateOS 'Windows Server' -UpdateBuild 21H2 -UpdateGroup LCU, DotNetCU |
    Save-PaladinUpdate -DownloadPath D:\Updates

# WIM Witch-style update store
Sync-PaladinUpdateStore -Path C:\WIMWitch\updates -UpdateOS 'Windows 11' -UpdateBuild 24H2 -IncludeDynamic
Sync-PaladinUpdateStore -Path C:\WIMWitch\updates -UpdateOS 'Windows Server' -WhatIf
```

## Supported products

Defined in [PatchPaladin/Data/Products.psd1](PatchPaladin/Data/Products.psd1). Add a row to support a new release.

| UpdateOS | UpdateBuild | Catalog |
|---|---|---|
| Windows 11 | 26H2, 26H1, 25H2, 24H2, 23H2, 22H2 | Windows 11 &lt;build&gt; |
| Windows 10 | 22H2, 21H2, 1809, 1607 | Windows 10 &lt;build&gt; |
| Windows Server | 24H2 | Windows Server 2025 |
| Windows Server | 21H2 | Windows Server 2022 |
| Windows Server | 1809 | Windows Server 2019 |
| Windows Server | 1607 | Windows Server 2016 |

Windows 11 26H1 targets specific new devices, not an in-place feature upgrade for existing
24H2/25H2 devices. Patch Paladin remains x64-only: a configured branch returns updates only
when matching x64 packages are available in the catalog; ARM64 packages are not returned.

## Update groups

| UpdateGroup | Catalog titles | Store folder |
|---|---|---|
| `SSU` | Servicing Stack Update | `SSU` |
| `LCU` | Cumulative Update for Windows / Microsoft server operating system | `LCU` |
| `DotNetCU` | Cumulative Update for .NET Framework | `DotNetCU` |
| `DotNet` | Microsoft .NET Framework 4.x installer (highest version only) | `DotNet` |
| `AdobeSU` | Legacy Windows-integrated Adobe Flash Player updates, including Flash removal | `AdobeSU` |
| `Optional` | Standalone Windows updates/security fixes (e.g. microcode, DBX, RSAT) and legacy Microsoft Edge packages | `Optional` |
| `SetupDU` | Setup Dynamic Update | `Dynamic` |
| `ComponentDU SafeOS` | Safe OS Dynamic Update (WinRE) | `SafeOS` |

Always excluded: arm64/x86, hotpatch, Dynamic Cumulative Updates, language packs, UUP-only dynamic
updates, Azure Edition, and Semi-Annual Channel titles such as `Windows Server 2016 (1803)`.

`Get-PaladinUpdate` searches all groups by default. `Sync-PaladinUpdateStore` still defaults to
`SSU, LCU, DotNet, DotNetCU`; select `AdobeSU` and/or `Optional` explicitly when needed:

```powershell
Sync-PaladinUpdateStore -Path D:\Updates -UpdateOS 'Windows 10' -UpdateBuild 1809 -UpdateGroup SSU, LCU, DotNet, DotNetCU, AdobeSU, Optional
```

`Optional` follows the legacy OSDSUS category, not optional preview cumulative releases (use
`-IncludePreview` for those). Independent Optional KBs are kept separately; only revisions of the
same KB/update line are collapsed because generic titles do not establish supersedence between KBs.
These groups only return packages available for the selected supported product/build.
`AdobeSU` does not include Acrobat/Reader or imply that Flash is still supported; it exists for
legacy image servicing, including Flash removal.

## How it works

1. **Search** – `Search.aspx?q=<phrase query>&p=<pageIndex>` per product and group
   (e.g. `"Cumulative Update for Windows 11 Version 24H2" x64`). Results are parsed from the HTML table.
2. **Filter and classify** – the title must match the product `TitlePattern`; `Get-PaladinUpdateGroup` maps it to a group.
3. **Supersedence** – titles are normalized into a `SupersedenceKey` (date, KB, OS build, "Preview",
   punctuation and historical wording drift removed). The newest release per key wins.
   Preview releases are excluded unless `-IncludePreview`; `-AllRevisions` disables supersedence.
   Optional update keys also retain the KB number to avoid discarding unrelated standalone fixes.
4. **Files** – `DownloadDialog.aspx` returns every CDN file with its SHA1 and SHA256. Windows 11 24H2+
   and Server 2025 cumulative updates return **multiple MSUs** (checkpoint + target), emitted as separate
   objects with the same `Title`. Identical payloads shared by combined .NET updates are emitted once.
5. **Download** – BITS (falls back to `HttpWebRequest`) to `<file>.partial`, SHA256 verified, then renamed.
   File names have the CDN `_<sha1>` suffix stripped so they match OSDSUS (`windows11.0-kb5043080-x64.msu`).

Searches are cached for 12 hours in `%LOCALAPPDATA%\PatchPaladin\Cache` (`-Refresh` to bypass,
`-CacheMaxAgeHours`/`-CachePath` to tune). Resolved file lists are cached per update ID.

## Output object

`PatchPaladin.Update` keeps the OSDSUS properties WIM Witch relies on – `Catalog`, `UpdateOS`,
`UpdateBuild`, `UpdateArch`, `UpdateGroup`, `CreationDate`, `KBNumber`, `FileKBNumber`, `Title`,
`FileName`, `OriginUri`, `FileUri`, `UpdateId`, `Size` – and adds `Sha256`, `Sha1`, `CdnFileName`,
`OSBuild`, `IsPreview`, `UpdateClassificationTitle`, `SupersedenceKey` and `CatalogUri`.
LCU records also carry `RequiredFiles`, the full Catalog download-dialog file list with expected hashes.
Shared checkpoints are retained in each LCU set, not deduplicated across different target folders.

## Checkpoint cumulative updates

Windows 11 and Server 2025 LCUs are saved as complete sets: the target MSU and **all** checkpoint
MSUs returned for that Catalog update. Multiple preceding checkpoints are supported. Pipe the
complete LCU result to `Save-PaladinUpdate`; filtering it down to the target file is rejected.
`-Flat` is supported only when the LCU destination contains a single update set, not mixed groups.

The target is identified by the Catalog target KB appearing in exactly one MSU filename, not by
sorting filenames, KBs or dates. Every file must have a valid expected Catalog hash. Downloads are
staged and verified, including existing files, before publishing `KB<target-KB>.json` beside the MSUs.
A failed download leaves the previous ready set untouched. When committing a replacement in the
same folder, old metadata is invalidated first, obsolete MSUs are removed, and new metadata is
published last. An interrupted commit therefore cannot leave a valid-looking readiness marker.
Store pruning runs only after successful downloads and preserves the current JSON and checkpoints.

The JSON schema is:

| Field | Content |
|---|---|
| `SchemaVersion` | `1` |
| `TargetKB`, `TargetMSU` | Target KB digits and its MSU filename |
| `CheckpointMSUs` | Array of every preceding checkpoint MSU filename |
| `Files` | Array of `{ FileName, Sha256, Sha1 }` with expected Catalog hashes |
| `UpdateId`, `UpdateOS`, `UpdateBuild`, `Title` | Catalog identity and diagnostic context |
| `CompletedUtc` | ISO 8601 completion timestamp |

Before servicing, validate the saved set locally and pass **only the returned target MSU** to DISM:

```powershell
$target = Get-PaladinLcuTarget -Path 'D:\Updates\LCU\<Title>' -ErrorAction Stop
Add-WindowsPackage -Path C:\Mount -PackagePath $target.FullName -ErrorAction Stop
```

Keep all recorded checkpoint MSUs beside the target, even if those checkpoints are already installed
in the image, particularly when adding languages or Features on Demand. Missing/ambiguous metadata,
missing/corrupt files and unrelated/nested MSUs stop validation. No live Catalog query is made during
application. Previously downloaded MSU folders must be saved again through Patch Paladin to produce
verified JSON metadata.

Completeness is relative to Microsoft's Catalog download dialog, as documented in
[Checkpoint cumulative updates](https://learn.microsoft.com/en-us/windows/deployment/update/catalog-checkpoint-cumulative-updates).
Patch Paladin does not independently reconstruct or prove the prerequisite chain.

## Use with WIM Witch

[WIM Witch](https://github.com/thenotoriousdrr/WIM-Witch) 3.8.0 and later uses Patch Paladin to find
and download updates.

* WIM Witch loads the module when it starts: a copy that is already loaded, then the newest installed
  one, then `C:\PatchPaladin\PatchPaladin\PatchPaladin.psd1`.
* It saves each update group into its own folder, and removes superseded updates only after every
  download succeeds. `Sync-PaladinUpdateStore` does the same job without WIM Witch
  (`-KeepSuperseded` turns off the cleanup).
* It uses `Get-PaladinLcuTarget` to check each Windows 11 cumulative update folder, and passes only the
  target MSU to DISM.
* Warnings and download messages from this module go into the WIM Witch log.
* Title folders are long (about 110 characters). Keep the store root short to stay under `MAX_PATH`.

## Acknowledgments

Patch Paladin follows the record format and folder layout of OSDSUS and OSDUpdate by David Segura,
which WIM Witch relied on for years.
## Tests

```powershell
Invoke-Pester -Path .\Tests     # Pester 5+, offline (catalog calls are mocked)
```

## License

[MIT](LICENSE)
