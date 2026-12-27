function Save-PaladinUpdate {
    <#
    .SYNOPSIS
    Downloads updates returned by Get-PaladinUpdate (replacement for Get-DownOSDUpdate).

    .DESCRIPTION
    Saves each file to <DownloadPath>\<Title>\<FileName>, the same layout Get-DownOSDUpdate used,
    so multi-file updates (checkpoint + target MSU) land in the same folder.

    Files are downloaded to a .partial file, verified against the catalog SHA256 (falling back to
    SHA1) and only then renamed into place. Existing files are skipped unless -Force or -VerifyExisting.
    Windows 11 and Server 2025 LCU sets are buffered and staged in full, including all checkpoints.
    Existing LCU files are always verified. KB<target-KB>.json is published only after success.
    Pipe the complete Get-PaladinUpdate result, not a subset of its LCU files.

    .PARAMETER InputObject
    PatchPaladin.Update objects from Get-PaladinUpdate.

    .PARAMETER DownloadPath
    Root folder. A sub folder per update Title is created beneath it.

    .PARAMETER Flat
    Save directly into DownloadPath instead of a per-Title sub folder.

    .PARAMETER VerifyExisting
    Re-hash files that already exist and re-download them on mismatch.

    .PARAMETER Force
    Re-download even if the file exists.

    .PARAMETER NoBits
    Do not use BITS; download with .NET HttpWebRequest instead.

    .EXAMPLE
    Get-PaladinUpdate -UpdateOS 'Windows 11' -UpdateBuild 24H2 -UpdateGroup LCU | Save-PaladinUpdate -DownloadPath C:\Updates\LCU
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [psobject[]]$InputObject,

        [Parameter(Mandatory)]
        [string]$DownloadPath,

        [switch]$Flat,
        [switch]$VerifyExisting,
        [switch]$Force,
        [switch]$NoBits
    )

    begin {
        $pending = New-Object System.Collections.Generic.List[object]
    }
    process {
        foreach ($update in $InputObject) { $pending.Add($update) }
    }
    end {
        $folders = @{}
        foreach ($update in $pending) {
            $folder = if ($Flat) { $DownloadPath } else {
                Join-Path $DownloadPath (ConvertTo-PaladinSafePathName -Name $update.Title)
            }
            $folder = $PSCmdlet.SessionState.Path.GetUnresolvedProviderPathFromPSPath($folder)
            if (-not $folders.ContainsKey($folder)) { $folders[$folder] = New-Object System.Collections.Generic.List[object] }
            $folders[$folder].Add($update)
        }
        foreach ($folder in $folders.Keys) {
            $updates = @($folders[$folder].ToArray())
            $lcu = @($updates | Where-Object {
                $_.UpdateGroup -eq 'LCU' -and ($_.UpdateOS -eq 'Windows 11' -or
                    ($_.UpdateOS -eq 'Windows Server' -and $_.UpdateBuild -eq '24H2'))
            })
            if ($lcu.Count) {
                if ($lcu.Count -ne $updates.Count) { throw 'An LCU folder cannot contain other update groups. Do not mix groups with -Flat.' }
                Save-PaladinLcuSet -Updates $lcu -Folder $folder -Force:$Force -NoBits:$NoBits
            }
            else {
                foreach ($update in $updates) {
                    Save-PaladinUpdateFile -Update $update -Folder $folder -Force:$Force -VerifyExisting:$VerifyExisting -NoBits:$NoBits
                }
            }
        }
    }
}

function Save-PaladinUpdateFile {
    [CmdletBinding(SupportsShouldProcess)]
    param($Update, [string]$Folder, [switch]$Force, [switch]$VerifyExisting, [switch]$NoBits)

    if (-not $Update.OriginUri -or -not $Update.FileName) {
        Write-Warning "Skipping '$($Update.Title)': no download file resolved (was -MetadataOnly used?)."
        return
    }
    $target = Join-Path $Folder $Update.FileName
    if ((Test-Path -LiteralPath $target) -and -not $Force) {
        if (-not $VerifyExisting -or (Test-PaladinFileHash -Path $target -Update $Update)) {
            Write-Verbose "Already present: $target"
            Get-Item -LiteralPath $target
            return
        }
        Write-Warning "Hash mismatch for existing $target. Re-downloading."
    }

    if (-not $PSCmdlet.ShouldProcess($target, "Download $($Update.OriginUri)")) { return }
    if (-not (Test-Path -LiteralPath $Folder)) { New-Item -ItemType Directory -Path $Folder -Force -ErrorAction Stop | Out-Null }
    $partial = "$target.partial"
    if (Test-Path -LiteralPath $partial) { Remove-Item -LiteralPath $partial -Force -ErrorAction Stop }

    Write-Host "Downloading $($Update.FileName) [$($Update.Title)]" -ForegroundColor Cyan
    try {
        Invoke-PaladinDownload -Uri $Update.OriginUri -Destination $partial -NoBits:$NoBits
        if (-not (Test-PaladinFileHash -Path $partial -Update $Update)) {
            throw "Hash verification failed for $($Update.FileName)."
        }
        if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Force -ErrorAction Stop }
        Move-Item -LiteralPath $partial -Destination $target -ErrorAction Stop
        Get-Item -LiteralPath $target -ErrorAction Stop
    }
    catch {
        if (Test-Path -LiteralPath $partial) { Remove-Item -LiteralPath $partial -Force -ErrorAction Stop }
        Write-Error -Message "Failed to download $($Update.FileName): $($_.Exception.Message)" -TargetObject $Update
    }
}

function ConvertTo-PaladinSafePathName {
    param([Parameter(Mandatory)][string]$Name)
    $invalid = [regex]::Escape(-join [System.IO.Path]::GetInvalidFileNameChars())
    return ($Name -replace "[$invalid]", '_').Trim().TrimEnd('.')
}

function Test-PaladinFileHash {
    param([string]$Path, $Update)

    if ($Update.Sha256) {
        $actual = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
        Write-Verbose "SHA256 $actual (expected $($Update.Sha256))"
        return ($actual -eq $Update.Sha256)
    }
    if ($Update.Sha1) {
        $actual = (Get-FileHash -LiteralPath $Path -Algorithm SHA1).Hash
        Write-Verbose "SHA1 $actual (expected $($Update.Sha1))"
        return ($actual -eq $Update.Sha1)
    }
    Write-Warning "No catalog hash available for $Path; skipping verification."
    return $true
}

function Invoke-PaladinDownload {
    param([string]$Uri, [string]$Destination, [switch]$NoBits)

    if (-not $NoBits -and (Get-Command Start-BitsTransfer -ErrorAction SilentlyContinue)) {
        try {
            Start-BitsTransfer -Source $Uri -Destination $Destination -DisplayName 'Patch Paladin' -ErrorAction Stop
            return
        }
        catch {
            Write-Verbose "BITS failed ($($_.Exception.Message)); falling back to HttpWebRequest."
            if (Test-Path -LiteralPath $Destination) { Remove-Item -LiteralPath $Destination -Force -ErrorAction SilentlyContinue }
        }
    }

    $request = [System.Net.HttpWebRequest]::Create($Uri)
    $request.Timeout = 60000
    $request.ReadWriteTimeout = 300000
    $response = $request.GetResponse()
    try {
        $total = $response.ContentLength
        $in = $response.GetResponseStream()
        $out = [System.IO.File]::Create($Destination)
        try {
            $buffer = New-Object byte[] (1MB)
            $done = [long]0
            $lastReport = [datetime]::MinValue
            while (($read = $in.Read($buffer, 0, $buffer.Length)) -gt 0) {
                $out.Write($buffer, 0, $read)
                $done += $read
                if ($total -gt 0 -and ([datetime]::Now - $lastReport).TotalSeconds -ge 1) {
                    Write-Progress -Activity 'Patch Paladin download' -Status (Split-Path $Destination -Leaf) -PercentComplete ([int](100 * $done / $total))
                    $lastReport = [datetime]::Now
                }
            }
        }
        finally {
            $out.Dispose()
            $in.Dispose()
            Write-Progress -Activity 'Patch Paladin download' -Completed
        }
    }
    finally {
        $response.Dispose()
    }
}
