function Get-PaladinUpdateGroup {
    <#
    Maps a catalog title to an OSDSUS-style UpdateGroup. Returns $null for titles
    Patch Paladin does not service (hotpatch, Dynamic Cumulative Updates, non-x64).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Title)

    if ($Title -notmatch '\bx64\b' -or $Title -match '\b(arm64|x86)\b') { return $null }
    if ($Title -match 'Hotpatch|Dynamic Cumulative Update') { return $null }

    switch -Regex ($Title) {
        'Safe OS Dynamic Update'                                    { return 'ComponentDU SafeOS' }
        'Setup Dynamic Update'                                      { return 'SetupDU' }
        'Servicing Stack Update'                                    { return 'SSU' }
        'Cumulative Update (Preview )?for \.NET'                    { return 'DotNetCU' }
        '\.NET Framework'                                           { return 'DotNet' }
        'Cumulative Update (Preview )?for (Windows|Microsoft server)' { return 'LCU' }
        'Adobe Flash'                                               { return 'AdobeSU' }
        '^(\d{4}-\d{2}\s+)?(Security )?Update for (Windows|Microsoft server)' { return 'Optional' }
        '^The new Microsoft Edge for Windows'                       { return 'Optional' }
    }
    return $null
}

function Get-PaladinSupersedenceKey {
    <#
    Normalizes a title so successive monthly releases of the same update line share a key:
    "2026-10 Cumulative Update for Windows 11, version 24H2 for x64-based Systems (KB5134133) (26100.9725)"
      -> "cumulative update for windows 11 version 24h2 for x64-based systems"
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Title)

    # Generic Optional titles cover independent fixes; different KBs are not supersedence.
    $optionalKb = $null
    if ((Get-PaladinUpdateGroup -Title $Title) -eq 'Optional' -and $Title -match '\(KB(\d+)\)') {
        $optionalKb = $Matches[1]
    }

    $key = $Title -replace '^\d{4}-\d{2}\s+', ''
    $key = $key -replace '\s*\(KB\d+\)', ''
    $key = $key -replace '\s*\(\d+\.\d+\)\s*$', ''
    $key = $key -replace '\bPreview\s+', ''
    # .NET titles drifted over the years: "3.5, 4.7.2, 4.8 on Windows Server 2019" == "3.5, 4.7.2 and 4.8 for Windows Server 2019"
    $key = $key -replace ',', ' '
    $key = $key -replace '\s+and\s+(?=\d)', ' '
    $key = $key -replace '\s+on\s+(?=Windows|Microsoft)', ' for '
    $key = $key -replace '\s+', ' '
    if ($optionalKb) { $key += " KB$optionalKb" }
    return $key.Trim().ToLowerInvariant()
}

function Get-PaladinData {
    if (-not $script:PaladinData) {
        $script:PaladinData = Import-PowerShellDataFile -Path (Join-Path $script:ModuleRoot 'Data\Products.psd1')
    }
    return $script:PaladinData
}

function Get-PaladinCachePath {
    param([string]$CachePath)
    if (-not $CachePath) { $CachePath = $script:DefaultCachePath }
    if (-not (Test-Path -LiteralPath $CachePath)) { New-Item -ItemType Directory -Path $CachePath -Force | Out-Null }
    return $CachePath
}

function Read-PaladinCache {
    param([string]$Path, [double]$MaxAgeHours)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    try {
        $data = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
        $fetched = [datetime]::Parse($data.FetchedUtc, [cultureinfo]::InvariantCulture, 'RoundtripKind')
        if ($MaxAgeHours -ge 0 -and ([datetime]::UtcNow - $fetched).TotalHours -gt $MaxAgeHours) { return $null }
        return $data
    }
    catch {
        Write-Verbose "Ignoring unreadable cache $Path : $($_.Exception.Message)"
        return $null
    }
}

function Write-PaladinCache {
    param([string]$Path, [object]$Items)
    $payload = [pscustomobject]@{
        FetchedUtc = [datetime]::UtcNow.ToString('o')
        Items      = @($Items | ForEach-Object {
                $copy = $_.PSObject.Copy()
                if ($copy.LastUpdated -is [datetime]) { $copy.LastUpdated = $copy.LastUpdated.ToString('yyyy-MM-dd') }
                $copy
            })
    }
    $payload | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $Path -Encoding UTF8
}
