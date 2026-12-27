function Get-PaladinLcuTarget {
    <#
    .SYNOPSIS
    Validates a downloaded LCU set and returns its sole target MSU for DISM.

    .DESCRIPTION
    Reads KB<target-KB>.json locally, verifies every recorded MSU hash, and rejects
    missing, ambiguous or unrelated MSUs. Does not query the catalog. Checkpoint
    MSUs must remain beside the returned target, even on an already patched image.
    #>
    [CmdletBinding()]
    [OutputType([System.IO.FileInfo])]
    param([Parameter(Mandatory)][string]$Path)

    $folder = Get-Item -LiteralPath $Path -ErrorAction Stop
    if (-not $folder.PSIsContainer) { throw "'$Path' is not an LCU folder." }
    $metadata = @(Get-ChildItem -LiteralPath $folder.FullName -File -Filter 'KB*.json' -ErrorAction Stop)
    if ($metadata.Count -ne 1) { throw "Expected exactly one KB JSON manifest in '$Path'. Download the complete LCU set again." }
    $manifest = Get-Content -LiteralPath $metadata[0].FullName -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
    $kb = [string]$manifest.TargetKB
    $completed = [datetime]::MinValue
    if ($manifest.SchemaVersion -ne 1 -or $kb -notmatch '^\d+$' -or
        $metadata[0].Name -ne "KB$kb.json" -or -not $manifest.UpdateId -or
        -not [datetime]::TryParse([string]$manifest.CompletedUtc, [cultureinfo]::InvariantCulture,
            [globalization.DateTimeStyles]::RoundtripKind, [ref]$completed)) {
        throw "Invalid LCU manifest '$($metadata[0].FullName)'."
    }
    $files = @($manifest.Files)
    $names = @($files | ForEach-Object { $_.FileName })
    if (-not $files.Count -or @($names | Sort-Object -Unique).Count -ne $files.Count) {
        throw 'The LCU manifest must contain a nonempty, unique MSU file list.'
    }
    foreach ($file in $files) {
        if (-not (Test-PaladinMsuName $file.FileName)) { throw "Invalid MSU filename '$($file.FileName)' in manifest." }
        if (($file.Sha256 -and $file.Sha256 -notmatch '^[0-9a-f]{64}$') -or
            ($file.Sha1 -and $file.Sha1 -notmatch '^[0-9a-f]{40}$') -or
            (-not $file.Sha256 -and -not $file.Sha1)) {
            throw "Missing or invalid expected hash for '$($file.FileName)'."
        }
    }
    $targets = @($files | Where-Object { $_.FileName -match ("-kb" + $kb + "-") })
    if ($targets.Count -ne 1 -or $manifest.TargetMSU -ne $targets[0].FileName) {
        throw "Missing or ambiguous target MSU for KB$kb."
    }
    $checkpoints = @($names | Where-Object { $_ -ne $manifest.TargetMSU })
    if (@($manifest.CheckpointMSUs).Count -ne $checkpoints.Count -or
        @($manifest.CheckpointMSUs | Where-Object { $checkpoints -notcontains $_ }).Count -or
        @($manifest.CheckpointMSUs | Sort-Object -Unique).Count -ne $checkpoints.Count) {
        throw 'The checkpoint list does not match the manifest file list.'
    }
    $actual = @(Get-ChildItem -LiteralPath $folder.FullName -File -Filter '*.msu' -Recurse -ErrorAction Stop)
    if ($actual.Count -ne $files.Count -or @($actual | Where-Object {
        $_.DirectoryName -ne $folder.FullName -or $names -notcontains $_.Name
    }).Count) { throw "LCU folder '$Path' contains missing, nested or unrelated MSU files." }
    foreach ($file in $files) {
        $filePath = Join-Path $folder.FullName $file.FileName
        if (-not (Test-Path -LiteralPath $filePath -PathType Leaf)) { throw "Required MSU '$filePath' is missing." }
        if (-not (Test-PaladinFileHash -Path $filePath -Update $file)) { throw "Hash verification failed for '$filePath'." }
    }
    Get-Item -LiteralPath (Join-Path $folder.FullName $manifest.TargetMSU) -ErrorAction Stop
}
