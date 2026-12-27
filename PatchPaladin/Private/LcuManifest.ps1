function Test-PaladinMsuName {
    param([string]$Name)
    return ($Name -and [IO.Path]::GetFileName($Name) -eq $Name -and
        $Name.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -lt 0 -and
        $Name -match '^.+-kb\d+-.+\.msu$')
}

function New-PaladinLcuManifest {
    param([Parameter(Mandatory)][object[]]$Updates)

    $first = $Updates[0]
    $kb = [string]$first.KBNumber
    if ($kb -notmatch '^\d+$' -or -not $first.UpdateId -or
        @($Updates | Where-Object { $_.KBNumber -ne $kb -or $_.UpdateId -ne $first.UpdateId }).Count) {
        throw 'An LCU folder must contain one catalog update with an unambiguous target KB.'
    }

    $required = @($first.RequiredFiles)
    if (-not $required.Count -or $null -eq $required[0]) {
        throw 'LCU records have no required file list. Query Get-PaladinUpdate again before downloading.'
    }
    $names = @($Updates | ForEach-Object { $_.FileName } | Sort-Object -Unique)
    if ($names.Count -ne $Updates.Count -or $required.Count -ne $Updates.Count) {
        throw 'The LCU pipeline must include the complete catalog file set, without duplicate filenames.'
    }
    foreach ($update in $Updates) {
        if (-not (Test-PaladinMsuName $update.FileName) -or -not $update.OriginUri) {
            throw "Invalid or unresolved LCU MSU: '$($update.FileName)'."
        }
        $expected = @($required | Where-Object { $_.FileName -eq $update.FileName })
        if ($expected.Count -ne 1 -or $expected[0].Sha256 -ne $update.Sha256 -or $expected[0].Sha1 -ne $update.Sha1) {
            throw "LCU file '$($update.FileName)' does not match the catalog file set."
        }
        if (($update.Sha256 -and $update.Sha256 -notmatch '^[0-9a-f]{64}$') -or
            ($update.Sha1 -and $update.Sha1 -notmatch '^[0-9a-f]{40}$') -or
            (-not $update.Sha256 -and -not $update.Sha1)) {
            throw "A valid catalog hash is required for '$($update.FileName)'."
        }
    }
    $targets = @($Updates | Where-Object { $_.FileName -match ("-kb" + $kb + "-") })
    if ($targets.Count -ne 1) { throw "Expected exactly one target MSU for KB$kb." }

    [pscustomobject]@{
        SchemaVersion   = 1
        TargetKB        = $kb
        TargetMSU       = $targets[0].FileName
        CheckpointMSUs  = @($names | Where-Object { $_ -ne $targets[0].FileName })
        UpdateId        = $first.UpdateId
        UpdateOS        = $first.UpdateOS
        UpdateBuild     = $first.UpdateBuild
        Title           = $first.Title
        CompletedUtc    = [datetime]::UtcNow.ToString('o')
        Files           = @($Updates | ForEach-Object {
            [pscustomobject]@{ FileName = $_.FileName; Sha256 = $_.Sha256; Sha1 = $_.Sha1 }
        })
    }
}

function Save-PaladinLcuSet {
    [CmdletBinding(SupportsShouldProcess)]
    param([object[]]$Updates, [string]$Folder, [switch]$Force, [switch]$NoBits)

    $manifest = New-PaladinLcuManifest -Updates $Updates
    if (-not $PSCmdlet.ShouldProcess($Folder, "Download and verify complete LCU set for KB$($manifest.TargetKB)")) { return }
    if (-not (Test-Path -LiteralPath $Folder)) {
        New-Item -ItemType Directory -Path $Folder -Force -ErrorAction Stop | Out-Null
    }
    $nestedMsus = @(Get-ChildItem -LiteralPath $Folder -Directory -ErrorAction Stop |
        Get-ChildItem -Recurse -Filter '*.msu' -File -ErrorAction Stop)
    if ($nestedMsus.Count) { throw "Remove nested MSU packages from '$Folder' before publishing an LCU set." }

    $stage = Join-Path $Folder ('.paladin-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $stage -ErrorAction Stop | Out-Null
    try {
        foreach ($update in $Updates) {
            $existing = Join-Path $Folder $update.FileName
            if (-not $Force -and (Test-Path -LiteralPath $existing -PathType Leaf)) {
                Copy-Item -LiteralPath $existing -Destination (Join-Path $stage $update.FileName) -ErrorAction Stop
            }
            $null = Save-PaladinUpdateFile -Update $update -Folder $stage -Force:$Force -VerifyExisting -NoBits:$NoBits -Confirm:$false -ErrorAction Stop
        }
        $metadataName = "KB$($manifest.TargetKB).json"
        $stagedMetadata = Join-Path $stage $metadataName
        $manifest | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $stagedMetadata -Encoding UTF8 -ErrorAction Stop
        $null = Get-PaladinLcuTarget -Path $stage -ErrorAction Stop

        # Invalidate readiness before committing files; publish metadata last.
        Get-ChildItem -LiteralPath $Folder -File -Filter 'KB*.json' -ErrorAction Stop |
            Remove-Item -Force -ErrorAction Stop
        foreach ($update in $Updates) {
            Move-Item -LiteralPath (Join-Path $stage $update.FileName) -Destination (Join-Path $Folder $update.FileName) -Force -ErrorAction Stop
        }
        foreach ($file in Get-ChildItem -LiteralPath $Folder -File -Filter '*.msu' -ErrorAction Stop) {
            if ($manifest.Files.FileName -notcontains $file.Name) {
                Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
            }
        }
        Move-Item -LiteralPath $stagedMetadata -Destination (Join-Path $Folder $metadataName) -Force -ErrorAction Stop
        foreach ($update in $Updates) { Get-Item -LiteralPath (Join-Path $Folder $update.FileName) -ErrorAction Stop }
    }
    finally {
        Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction Stop
    }
}
