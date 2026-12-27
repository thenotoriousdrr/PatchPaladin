function ConvertFrom-PaladinSearchHtml {
    <#
    Parses a Microsoft Update Catalog Search.aspx results page into row objects.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Html)

    $rowPattern = '<tr id="(?<id>[0-9a-fA-F\-]{36})_R\d+"[^>]*>(?<body>.*?)</tr>'
    foreach ($row in [regex]::Matches($Html, $rowPattern, 'Singleline')) {
        $id = $row.Groups['id'].Value
        $body = $row.Groups['body'].Value

        $cell = @{}
        foreach ($c in [regex]::Matches($body, ('id="' + [regex]::Escape($id) + '_C(?<n>\d)_R\d+"[^>]*>(?<v>.*?)</td>'), 'Singleline')) {
            $text = [regex]::Replace($c.Groups['v'].Value, '<[^>]+>', ' ')
            $text = [System.Net.WebUtility]::HtmlDecode($text)
            $cell[[int]$c.Groups['n'].Value] = ([regex]::Replace($text, '\s+', ' ')).Trim()
        }

        $sizeMatch = [regex]::Match($body, ('id="' + [regex]::Escape($id) + '_originalSize">(\d+)<'))
        $date = [datetime]::MinValue
        [void][datetime]::TryParseExact($cell[4], 'M/d/yyyy', [cultureinfo]::InvariantCulture, 'None', [ref]$date)

        [pscustomobject]@{
            UpdateId       = $id.ToLowerInvariant()
            Title          = $cell[1]
            Products       = $cell[2]
            Classification = $cell[3]
            LastUpdated    = $date
            Version        = $cell[5]
            Size           = $(if ($sizeMatch.Success) { [long]$sizeMatch.Groups[1].Value } else { [long]0 })
        }
    }
}

function Get-PaladinSearchPageInfo {
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Html)

    $m = [regex]::Match($Html, '\(page (\d+) of (\d+)\)')
    if ($m.Success) {
        [pscustomobject]@{ Page = [int]$m.Groups[1].Value; PageCount = [int]$m.Groups[2].Value }
    }
    else {
        [pscustomobject]@{ Page = 1; PageCount = 1 }
    }
}

function Search-PaladinCatalog {
    <#
    Runs a Microsoft Update Catalog search, following result paging.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Query,
        [ValidateRange(1, 40)][int]$MaxPages = 10
    )

    # Paging is a zero-based 'p' query-string parameter (SiteConstants QueryStringPageIndex).
    $baseUri = 'https://www.catalog.update.microsoft.com/Search.aspx?q=' + [uri]::EscapeDataString($Query)
    $pageIndex = 0
    while ($true) {
        $uri = $(if ($pageIndex -eq 0) { $baseUri } else { "$baseUri&p=$pageIndex" })
        Write-Verbose "Catalog search: $Query (page $($pageIndex + 1))"
        $html = (Invoke-PaladinWebRequest -Uri $uri).Content
        ConvertFrom-PaladinSearchHtml -Html $html

        $info = Get-PaladinSearchPageInfo -Html $html
        $pageIndex++
        if ($info.Page -ge $info.PageCount -or $pageIndex -ge $MaxPages) { break }
    }
}
