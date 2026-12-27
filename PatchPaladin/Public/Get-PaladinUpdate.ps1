function Get-PaladinUpdate {
    <#
    .SYNOPSIS
    Returns current Windows updates from the Microsoft Update Catalog (replacement for Get-OSDSUS / Get-OSDUpdate).

    .DESCRIPTION
    Queries the Microsoft Update Catalog live for the supported x64 Windows 10, Windows 11 and
    Windows Server servicing branches, classifies each update into an OSDSUS-compatible
    UpdateGroup, keeps only the newest release of each update line (unless -AllRevisions),
    and resolves the CDN download files with their SHA256 hashes.

    One object is emitted per downloadable file. Multi-file updates (for example Windows 11
    checkpoint cumulative updates) therefore produce several objects sharing the same Title.

    Search results are cached (default 12 hours) under %LOCALAPPDATA%\PatchPaladin\Cache.

    .PARAMETER UpdateOS
    Windows 10, Windows 11 or Windows Server.

    .PARAMETER UpdateBuild
    Servicing branch, e.g. 22H2, 24H2, 1809. See Get-PaladinProduct.

    .PARAMETER UpdateGroup
    SSU, LCU, DotNetCU, DotNet, AdobeSU, Optional, SetupDU, 'ComponentDU SafeOS'. Defaults to all.
    AdobeSU covers legacy Windows Flash updates/removal. Optional covers standalone Windows
    fixes and legacy Edge packages, not preview cumulative updates.

    .PARAMETER IncludePreview
    Include optional non-security preview releases. A newer preview then supersedes the last security release.

    .PARAMETER AllRevisions
    Return every matching release instead of only the newest of each update line.

    .PARAMETER MetadataOnly
    Skip resolving download files (faster; FileName/OriginUri/Sha256 will be empty).

    .PARAMETER Refresh
    Ignore the cache and query the catalog again.

    .EXAMPLE
    Get-PaladinUpdate -UpdateOS 'Windows 11' -UpdateBuild 24H2 -UpdateGroup LCU

    .EXAMPLE
    Get-PaladinUpdate -UpdateOS 'Windows Server' -UpdateBuild 21H2 | Save-PaladinUpdate -DownloadPath D:\Updates
    #>
    [CmdletBinding()]
    [OutputType('PatchPaladin.Update')]
    param(
        [ValidateSet('Windows 10', 'Windows 11', 'Windows Server')]
        [string[]]$UpdateOS,

        [string[]]$UpdateBuild,

        [ValidateSet('SSU', 'LCU', 'DotNetCU', 'DotNet', 'AdobeSU', 'Optional', 'SetupDU', 'ComponentDU SafeOS')]
        [string[]]$UpdateGroup,

        [switch]$IncludePreview,
        [switch]$AllRevisions,
        [switch]$MetadataOnly,
        [switch]$Refresh,

        [double]$CacheMaxAgeHours = 12,
        [string]$CachePath,

        [ValidateRange(1, 40)]
        [int]$MaxPages = 10
    )

    $data = Get-PaladinData
    $cacheRoot = Get-PaladinCachePath -CachePath $CachePath
    $maxAge = $(if ($Refresh) { -1 } else { $CacheMaxAgeHours })

    $products = @($data.Products | Where-Object {
            (-not $UpdateOS -or $UpdateOS -contains $_.UpdateOS) -and
            (-not $UpdateBuild -or $UpdateBuild -contains $_.UpdateBuild)
        })
    if (-not $products) {
        Write-Warning "No supported product matches UpdateOS '$UpdateOS' / UpdateBuild '$UpdateBuild'. Run Get-PaladinProduct to list supported products."
        return
    }
    $groups = @($data.Groups | Where-Object { -not $UpdateGroup -or $UpdateGroup -contains $_.UpdateGroup })

    $selected = New-Object System.Collections.Generic.List[object]
    foreach ($product in $products) {
        foreach ($group in $groups) {
            $searchNames = @($product.SearchName)
            # Some standalone fixes use "Windows 11 22H2", without "Version".
            if ($group.UpdateGroup -eq 'Optional' -and $product.UpdateOS -eq 'Windows 11') {
                $searchNames += $product.SearchName -replace ' Version ', ' '
            }
            $sets = @(@{ Name = 'release'; Queries = $group.Queries })
            if ($IncludePreview -and $group.PreviewQueries) { $sets += @{ Name = 'preview'; Queries = $group.PreviewQueries } }

            $rows = @()
            foreach ($set in $sets) {
                $cacheFile = Join-Path $cacheRoot ('{0}.{1}.{2}.json' -f $product.Catalog, $group.UpdateGroup, $set.Name)
                $cached = $(if ($maxAge -lt 0) { $null } else { Read-PaladinCache -Path $cacheFile -MaxAgeHours $maxAge })
                if ($cached) {
                    Write-Verbose "Using cached results for $($product.Catalog) $($group.UpdateGroup) ($($set.Name))"
                    $rows += @($cached.Items)
                }
                else {
                    $found = @(foreach ($template in $set.Queries) {
                            foreach ($searchName in $searchNames) {
                                Search-PaladinCatalog -Query ($template -f $searchName) -MaxPages $MaxPages
                            }
                        })
                    Write-PaladinCache -Path $cacheFile -Items $found
                    $rows += $found
                }
            }

            $candidates = @($rows |
                    Where-Object { $_.Title -match ('(?i)' + $product.TitlePattern) } |
                    Where-Object { $t = $_.Title; -not ($data.ExcludeTitlePatterns | Where-Object { $t -match $_ }) } |
                    Where-Object { (Get-PaladinUpdateGroup -Title $_.Title) -eq $group.UpdateGroup } |
                    Where-Object { $IncludePreview -or $_.Title -notmatch '\bPreview\b' } |
                    Sort-Object UpdateId -Unique)

            if (-not $AllRevisions) {
                $candidates = @($candidates |
                        Group-Object { Get-PaladinSupersedenceKey -Title $_.Title } |
                        ForEach-Object {
                            $_.Group | Sort-Object @{ Expression = { [datetime]$_.LastUpdated }; Descending = $true },
                            @{ Expression = { if ($_.Title -match '\(KB(\d+)\)') { [int]$Matches[1] } else { 0 } }; Descending = $true } |
                            Select-Object -First 1
                        })

                # DotNet holds full .NET Framework installers; only the highest version is useful.
                if ($group.UpdateGroup -eq 'DotNet' -and $candidates.Count -gt 1) {
                    $candidates = @($candidates | Sort-Object @{ Expression = {
                                if ($_.Title -match '\.NET Framework (\d+(\.\d+)+)') { [version]$Matches[1] } else { [version]'0.0' }
                            }; Descending = $true
                        }, @{ Expression = { [datetime]$_.LastUpdated }; Descending = $true } | Select-Object -First 1)
                }
            }

            foreach ($c in $candidates) {
                $selected.Add([pscustomobject]@{ Product = $product; Group = $group.UpdateGroup; Row = $c })
            }
        }
    }

    $filesById = @{}
    if (-not $MetadataOnly -and $selected.Count) {
        $filesById = Get-PaladinFileMap -UpdateId @($selected | ForEach-Object { $_.Row.UpdateId } | Sort-Object -Unique) -CacheRoot $cacheRoot
    }

    # Combined updates (e.g. ".NET 3.5, 4.8 and 4.8.1") ship the same payloads as the individual
    # updates. Emit each payload once per product/group, preferring the newest, most specific update.
    $ordered = $selected | Sort-Object { $_.Product.UpdateOS }, { $_.Product.UpdateBuild }, { $_.Group },
    @{ Expression = { [datetime]$_.Row.LastUpdated }; Descending = $true },
    @{ Expression = { @($filesById[$_.Row.UpdateId]).Count } }
    $seen = @{}
    foreach ($s in $ordered) {
        $files = @($filesById[$s.Row.UpdateId])
        if (-not $files -or $null -eq $files[0]) { $files = @($null) }
        foreach ($file in $files) {
            if ($file -and -not $AllRevisions -and $s.Group -ne 'LCU') {
                $dedupeKey = '{0}|{1}|{2}' -f $s.Product.Catalog, $s.Group, $(if ($file.Sha256) { $file.Sha256 } else { $file.FileName })
                if ($seen.ContainsKey($dedupeKey)) {
                    Write-Verbose "Skipping duplicate payload $($file.FileName) from '$($s.Row.Title)'"
                    continue
                }
                $seen[$dedupeKey] = $true
            }
            New-PaladinUpdateObject -Product $s.Product -UpdateGroup $s.Group -Row $s.Row -File $file -RequiredFiles $files
        }
    }
}

function Get-PaladinFileMap {
    param([string[]]$UpdateId, [string]$CacheRoot)

    $mapPath = Join-Path $CacheRoot 'files.json'
    $map = @{}
    if (Test-Path -LiteralPath $mapPath) {
        try {
            $raw = Get-Content -LiteralPath $mapPath -Raw | ConvertFrom-Json
            foreach ($p in $raw.PSObject.Properties) { $map[$p.Name] = @($p.Value) }
        }
        catch { Write-Verbose "Ignoring unreadable file cache: $($_.Exception.Message)" }
    }

    $missing = @($UpdateId | Where-Object { -not $map.ContainsKey($_) })
    if ($missing.Count) {
        Write-Verbose "Resolving download files for $($missing.Count) update(s)"
        foreach ($g in (Get-PaladinCatalogFile -UpdateId $missing | Group-Object UpdateId)) {
            $map[$g.Name] = @($g.Group)
        }
        $map | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $mapPath -Encoding UTF8
    }
    return $map
}

function New-PaladinUpdateObject {
    param($Product, [string]$UpdateGroup, $Row, $File, [object[]]$RequiredFiles)

    $kb = $(if ($Row.Title -match '\(KB(\d+)\)') { $Matches[1] } else { $null })
    $fileKb = $(if ($File -and $File.FileName -match '(?i)kb(\d+)') { $Matches[1] } else { $kb })
    $osBuild = $(if ($Row.Title -match '\((\d+\.\d+)\)\s*$') { $Matches[1] } else { $null })

    $obj = [pscustomobject]@{
        PSTypeName                = 'PatchPaladin.Update'
        Catalog                   = $Product.Catalog
        UpdateOS                  = $Product.UpdateOS
        UpdateBuild               = $Product.UpdateBuild
        UpdateArch                = 'x64'
        UpdateGroup               = $UpdateGroup
        CreationDate              = [datetime]$Row.LastUpdated
        KBNumber                  = $kb
        FileKBNumber              = $fileKb
        Title                     = $Row.Title
        OSBuild                   = $osBuild
        IsPreview                 = [bool]($Row.Title -match '\bPreview\b')
        UpdateClassificationTitle = $Row.Classification
        UpdateId                  = $Row.UpdateId
        Size                      = [long]$Row.Size
        FileName                  = $(if ($File) { $File.FileName })
        RequiredFiles             = $(if ($UpdateGroup -eq 'LCU') { @($RequiredFiles) } else { @() })
        CdnFileName               = $(if ($File) { $File.CdnFileName })
        OriginUri                 = $(if ($File) { $File.Url })
        FileUri                   = $(if ($File) { $File.Url })
        Sha256                    = $(if ($File) { $File.Sha256 })
        Sha1                      = $(if ($File) { $File.Sha1 })
        SupersedenceKey           = Get-PaladinSupersedenceKey -Title $Row.Title
        CatalogUri                = "https://www.catalog.update.microsoft.com/ScopedViewInline.aspx?updateid=$($Row.UpdateId)"
    }
    $display = [System.Management.Automation.PSPropertySet]::new('DefaultDisplayPropertySet', [string[]]@('CreationDate', 'Catalog', 'UpdateGroup', 'KBNumber', 'FileName', 'Title'))
    $obj | Add-Member -MemberType MemberSet -Name PSStandardMembers -Value ([System.Management.Automation.PSMemberInfo[]]@($display)) -Force
    $obj
}
