function Invoke-PaladinWebRequest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Uri,
        [ValidateSet('Get', 'Post')][string]$Method = 'Get',
        [object]$Body,
        [string]$ContentType = 'application/x-www-form-urlencoded',
        [Microsoft.PowerShell.Commands.WebRequestSession]$WebSession,
        [int]$RetryCount = 3
    )

    $params = @{
        Uri             = $Uri
        Method          = $Method
        UseBasicParsing = $true
        ErrorAction     = 'Stop'
    }
    if ($PSBoundParameters.ContainsKey('Body')) {
        $params.Body = $Body
        $params.ContentType = $ContentType
    }
    if ($WebSession) { $params.WebSession = $WebSession }

    $previousProgress = $ProgressPreference
    $ProgressPreference = 'SilentlyContinue'
    try {
        for ($attempt = 1; $attempt -le $RetryCount; $attempt++) {
            try {
                $response = Invoke-WebRequest @params
                # The catalog sometimes answers 200 with its generic error page (e.g. 8DDD0010).
                if ($response.Content -match 'id="errorPageDisplayedError"') {
                    throw "Microsoft Update Catalog returned an error page for $Uri"
                }
                return $response
            }
            catch {
                if ($attempt -ge $RetryCount) { throw }
                Write-Verbose "Request to $Uri failed (attempt $attempt): $($_.Exception.Message). Retrying..."
                Start-Sleep -Seconds ([Math]::Pow(2, $attempt))
            }
        }
    }
    finally {
        $ProgressPreference = $previousProgress
    }
}
