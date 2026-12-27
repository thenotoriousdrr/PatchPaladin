function ConvertFrom-PaladinDownloadDialog {
    <#
    Parses DownloadDialog.aspx script output into per-file objects.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Html)

    $updates = @{}
    foreach ($m in [regex]::Matches($Html, "downloadInformation\[(\d+)\]\.updateID\s*=\s*'([^']+)'")) {
        $updates[$m.Groups[1].Value] = $m.Groups[2].Value.ToLowerInvariant()
    }

    $files = @{}
    $filePattern = "downloadInformation\[(?<u>\d+)\]\.files\[(?<f>\d+)\]\.(?<p>\w+)\s*=\s*'(?<v>[^']*)'"
    foreach ($m in [regex]::Matches($Html, $filePattern)) {
        $key = $m.Groups['u'].Value + ':' + $m.Groups['f'].Value
        if (-not $files.ContainsKey($key)) {
            $files[$key] = @{ UpdateIndex = $m.Groups['u'].Value; FileIndex = [int]$m.Groups['f'].Value }
        }
        $files[$key][$m.Groups['p'].Value] = $m.Groups['v'].Value
    }

    foreach ($f in ($files.Values | Sort-Object { [int]$_.UpdateIndex }, { $_.FileIndex })) {
        [pscustomobject]@{
            UpdateId       = $updates[$f.UpdateIndex]
            Url            = $f.url
            CdnFileName    = $(if ($f.fileName) { $f.fileName } else { ($f.url -split '/')[-1] })
            FileName       = ConvertTo-PaladinFileName -Name $(if ($f.fileName) { $f.fileName } else { ($f.url -split '/')[-1] })
            Sha1           = ConvertFrom-PaladinBase64Hash -Value $f.digest
            Sha256         = ConvertFrom-PaladinBase64Hash -Value $f.sha256
        }
    }
}

function ConvertFrom-PaladinBase64Hash {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $null }
    try { return (([System.Convert]::FromBase64String($Value) | ForEach-Object { $_.ToString('X2') }) -join '') }
    catch { return $null }
}

function ConvertTo-PaladinFileName {
    <#
    CDN file names carry a trailing _<sha1> (40 hex). Strip it so names match the
    OSDSUS/WIM Witch convention, e.g. windows11.0-kb5040435-x64.msu
    #>
    param([Parameter(Mandatory)][string]$Name)
    return ($Name -replace '_[0-9a-fA-F]{40}(?=\.[^.]+$)', '')
}

function Get-PaladinCatalogFile {
    <#
    Resolves the CDN download files for one or more catalog update IDs.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string[]]$UpdateId,
        [int]$BatchSize = 10
    )

    for ($i = 0; $i -lt $UpdateId.Count; $i += $BatchSize) {
        $batch = $UpdateId[$i..([Math]::Min($i + $BatchSize, $UpdateId.Count) - 1)]
        $json = '[' + (($batch | ForEach-Object {
                    '{"size":0,"languages":"","uidInfo":"' + $_ + '","updateID":"' + $_ + '"}'
                }) -join ',') + ']'
        $response = Invoke-PaladinWebRequest -Uri 'https://www.catalog.update.microsoft.com/DownloadDialog.aspx' `
            -Method Post -Body @{ updateIDs = $json }
        ConvertFrom-PaladinDownloadDialog -Html $response.Content
    }
}
