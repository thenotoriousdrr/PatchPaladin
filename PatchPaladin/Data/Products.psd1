@{
    # Each product is one servicing branch (x64 only).
    #   UpdateOS / UpdateBuild : folder + filter keys (OSDSUS-compatible values)
    #   SearchName             : phrase substituted into the group query templates
    #   TitlePattern           : regex an update title must match to belong to this product
    Products = @(
        @{ UpdateOS = 'Windows 11';     UpdateBuild = '26H2'; Catalog = 'Windows 11 26H2';     SearchName = 'Windows 11 Version 26H2';                        TitlePattern = 'Windows 11,? (version )?26H2\b' }
        @{ UpdateOS = 'Windows 11';     UpdateBuild = '26H1'; Catalog = 'Windows 11 26H1';     SearchName = 'Windows 11 Version 26H1';                        TitlePattern = 'Windows 11,? (version )?26H1\b' }
        @{ UpdateOS = 'Windows 11';     UpdateBuild = '25H2'; Catalog = 'Windows 11 25H2';     SearchName = 'Windows 11 Version 25H2';                        TitlePattern = 'Windows 11,? (version )?25H2\b' }
        @{ UpdateOS = 'Windows 11';     UpdateBuild = '24H2'; Catalog = 'Windows 11 24H2';     SearchName = 'Windows 11 Version 24H2';                        TitlePattern = 'Windows 11,? (version )?24H2\b' }
        @{ UpdateOS = 'Windows 11';     UpdateBuild = '23H2'; Catalog = 'Windows 11 23H2';     SearchName = 'Windows 11 Version 23H2';                        TitlePattern = 'Windows 11,? (version )?23H2\b' }
        @{ UpdateOS = 'Windows 11';     UpdateBuild = '22H2'; Catalog = 'Windows 11 22H2';     SearchName = 'Windows 11 Version 22H2';                        TitlePattern = 'Windows 11,? (version )?22H2\b' }
        @{ UpdateOS = 'Windows 10';     UpdateBuild = '22H2'; Catalog = 'Windows 10 22H2';     SearchName = 'Windows 10 Version 22H2';                        TitlePattern = 'Windows 10,? version 22H2\b' }
        @{ UpdateOS = 'Windows 10';     UpdateBuild = '21H2'; Catalog = 'Windows 10 21H2';     SearchName = 'Windows 10 Version 21H2';                        TitlePattern = 'Windows 10,? version 21H2\b' }
        @{ UpdateOS = 'Windows 10';     UpdateBuild = '1809'; Catalog = 'Windows 10 1809';     SearchName = 'Windows 10 Version 1809';                        TitlePattern = 'Windows 10,? version 1809\b' }
        @{ UpdateOS = 'Windows 10';     UpdateBuild = '1607'; Catalog = 'Windows 10 1607';     SearchName = 'Windows 10 Version 1607';                        TitlePattern = 'Windows 10,? version 1607\b' }
        @{ UpdateOS = 'Windows Server'; UpdateBuild = '24H2'; Catalog = 'Windows Server 2025'; SearchName = 'Microsoft server operating system version 24H2'; TitlePattern = 'Microsoft server operating system,? version 24H2\b' }
        @{ UpdateOS = 'Windows Server'; UpdateBuild = '21H2'; Catalog = 'Windows Server 2022'; SearchName = 'Microsoft server operating system version 21H2'; TitlePattern = 'Microsoft server operating system,? version 21H2\b' }
        @{ UpdateOS = 'Windows Server'; UpdateBuild = '1809'; Catalog = 'Windows Server 2019'; SearchName = 'Windows Server 2019';                            TitlePattern = 'Windows Server 2019\b' }
        @{ UpdateOS = 'Windows Server'; UpdateBuild = '1607'; Catalog = 'Windows Server 2016'; SearchName = 'Windows Server 2016';                            TitlePattern = 'Windows Server 2016\b' }
    )

    # Titles matching any of these are never returned: language packs, UUP-only dynamic updates,
    # Azure Edition, and Semi-Annual Channel variants such as "Windows Server 2016 (1803)".
    ExcludeTitlePatterns = @(
        'Language Pack'
        '\bUUP\b'
        'Azure Edition'
        '\((1709|1803|1903|1909|2004|20H2)\)'
    )

    # Catalog search templates per update group. {0} = product SearchName.
    # PreviewQueries only run when -IncludePreview is requested.
    Groups = @(
        @{ UpdateGroup = 'SSU';                Queries = @('"Servicing Stack Update for {0}" x64') }
        @{ UpdateGroup = 'LCU';                Queries = @('"Cumulative Update for {0}" x64');                   PreviewQueries = @('"Cumulative Update Preview for {0}" x64') }
        @{ UpdateGroup = 'DotNetCU';           Queries = @('"Cumulative Update for .NET Framework" "{0}" x64'); PreviewQueries = @('"Cumulative Update Preview for .NET Framework" "{0}" x64') }
        @{ UpdateGroup = 'DotNet';             Queries = @('"Microsoft .NET Framework" "{0}" x64') }
        @{ UpdateGroup = 'AdobeSU';            Queries = @('"Adobe Flash Player" "{0}" x64') }
        @{ UpdateGroup = 'Optional';           Queries = @('"Update for {0}" x64', '"Microsoft Edge for {0}" x64') }
        @{ UpdateGroup = 'SetupDU';            Queries = @('"Setup Dynamic Update for {0}" x64') }
        @{ UpdateGroup = 'ComponentDU SafeOS'; Queries = @('"Safe OS Dynamic Update for {0}" x64') }
    )
}
