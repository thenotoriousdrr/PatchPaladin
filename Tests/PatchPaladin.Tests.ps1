BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\PatchPaladin\PatchPaladin.psd1') -Force
}

Describe 'Catalog HTML parsing' {
    It 'parses search result rows and paging info' {
        InModuleScope PatchPaladin {
            $html = @'
<span id="ctl00_catalogBody_searchDuration">1 - 25 of 91 (page 1 of 4)</span>
<tr id="f5c01ac0-c31e-4aa5-8d39-85b0384ac9ab_R1" style="border-width:0px;">
  <td id="f5c01ac0-c31e-4aa5-8d39-85b0384ac9ab_C0_R1"></td>
  <td id="f5c01ac0-c31e-4aa5-8d39-85b0384ac9ab_C1_R1"><a id='f5c01ac0-c31e-4aa5-8d39-85b0384ac9ab_link'>
      2026-10 Cumulative Update for Windows 11, version 24H2 for x64-based Systems (KB5134133) (26100.9725)
  </a></td>
  <td id="f5c01ac0-c31e-4aa5-8d39-85b0384ac9ab_C2_R1"> Windows 11 </td>
  <td id="f5c01ac0-c31e-4aa5-8d39-85b0384ac9ab_C3_R1"> Updates </td>
  <td id="f5c01ac0-c31e-4aa5-8d39-85b0384ac9ab_C4_R1"> 10/26/2026 </td>
  <td id="f5c01ac0-c31e-4aa5-8d39-85b0384ac9ab_C5_R1"> n/a </td>
  <td id="f5c01ac0-c31e-4aa5-8d39-85b0384ac9ab_C6_R1">
     <span id="f5c01ac0-c31e-4aa5-8d39-85b0384ac9ab_size">5162.1 MB</span>
     <span class="noDisplay" id="f5c01ac0-c31e-4aa5-8d39-85b0384ac9ab_originalSize">5412878931</span>
  </td>
</tr>
'@
            $row = @(ConvertFrom-PaladinSearchHtml -Html $html)
            $row.Count | Should -Be 1
            $row[0].UpdateId | Should -Be 'f5c01ac0-c31e-4aa5-8d39-85b0384ac9ab'
            $row[0].Title | Should -Be '2026-10 Cumulative Update for Windows 11, version 24H2 for x64-based Systems (KB5134133) (26100.9725)'
            $row[0].Classification | Should -Be 'Updates'
            $row[0].LastUpdated | Should -Be ([datetime]'2026-10-26')
            $row[0].Size | Should -Be 5412878931

            $info = Get-PaladinSearchPageInfo -Html $html
            $info.Page | Should -Be 1
            $info.PageCount | Should -Be 4
        }
    }

    It 'parses multi-file download dialogs and decodes hashes' {
        InModuleScope PatchPaladin {
            $html = @"
downloadInformation[0] = new Object();
downloadInformation[0].updateID ='F5C01AC0-c31e-4aa5-8d39-85b0384ac9ab';
downloadInformation[0].files[0].url = 'https://catalog.sf.dl.delivery.mp.microsoft.com/a/public/windows11.0-kb5043080-x64_953449672073f8fb99badb4cc6d5d7849b9c83e8.msu';
downloadInformation[0].files[0].digest = 'lTRJZyBz+PuZuttMxtXXhJucg+g=';
downloadInformation[0].files[0].sha256 = 'gZYyYQoQGvEccpB/sT/wW1+0IiwOJj7poDvMHR1fJqQ=';
downloadInformation[0].files[0].fileName = 'windows11.0-kb5043080-x64_953449672073f8fb99badb4cc6d5d7849b9c83e8.msu';
downloadInformation[0].files[1].url = 'https://catalog.sf.dl.delivery.mp.microsoft.com/b/public/windows11.0-kb5134133-x64_0e59d2f988a5422dfb489e97faed3b3835fc7568.msu';
downloadInformation[0].files[1].digest = 'DlnS+YilQi37SJ6X+u07ODX8dWg=';
downloadInformation[0].files[1].sha256 = 'zdnQgqh8Ex8uz/NGcX4WPCPT2twyP6j67QCCbY4TWHI=';
downloadInformation[0].files[1].fileName = 'windows11.0-kb5134133-x64_0e59d2f988a5422dfb489e97faed3b3835fc7568.msu';
"@
            $files = @(ConvertFrom-PaladinDownloadDialog -Html $html)
            $files.Count | Should -Be 2
            $files[0].UpdateId | Should -Be 'f5c01ac0-c31e-4aa5-8d39-85b0384ac9ab'
            $files[0].FileName | Should -Be 'windows11.0-kb5043080-x64.msu'
            $files[1].FileName | Should -Be 'windows11.0-kb5134133-x64.msu'
            # The catalog SHA1 digest is the hash embedded in the CDN file name.
            $files[0].Sha1 | Should -Be '953449672073F8FB99BADB4CC6D5D7849B9C83E8'
            $files[0].Sha256 | Should -Be '819632610A101AF11C72907FB13FF05B5FB4222C0E263EE9A03BCC1D1D5F26A4'
        }
    }
}

Describe 'Update classification' {
    It 'classifies <Title> as <Group>' -ForEach @(
        @{ Title = '2026-11 Cumulative Update for Windows 11, version 24H2 for x64-based Systems (KB5132061) (26100.9974)'; Group = 'LCU' }
        @{ Title = '2026-11 Cumulative Update for Microsoft server operating system version 21H2 for x64-based Systems (KB5136487)'; Group = 'LCU' }
        @{ Title = '2026-09 Cumulative Update Preview for Windows 11, version 24H2 for x64-based Systems (KB5124010) (26100.9550)'; Group = 'LCU' }
        @{ Title = '2026-10 Cumulative Update for .NET Framework 3.5 and 4.8.1 for Windows 11, version 24H2 for x64 (KB5127690)'; Group = 'DotNetCU' }
        @{ Title = 'Microsoft .NET Framework 4.8.1 for Windows 10 Version 22H2 for x64 (KB5011048)'; Group = 'DotNet' }
        @{ Title = '2026-11 Servicing Stack Update for Windows Server 2016 for x64-based Systems (KB5131083)'; Group = 'SSU' }
        @{ Title = '2026-11 Setup Dynamic Update for Microsoft server operating system version 24H2 for x64-based Systems (KB5135883)'; Group = 'SetupDU' }
        @{ Title = '2026-11 Safe OS Dynamic Update for Windows 11, version 24H2 for x64-based Systems (KB5132060)'; Group = 'ComponentDU SafeOS' }
        @{ Title = '2020-06 Security Update for Adobe Flash Player for Windows 10 Version 1809 for x64-based Systems (KB4561600)'; Group = 'AdobeSU' }
        @{ Title = 'Update for Removal of Adobe Flash Player for Windows Server 2019 for x64-based systems (KB4577586)'; Group = 'AdobeSU' }
        @{ Title = '2021-01 Update for Windows 10 Version 1809 for x64-based Systems (KB4589208)'; Group = 'Optional' }
        @{ Title = '2022-08 Security Update for Windows 11 22H2 for x64-based Systems (KB5012170)'; Group = 'Optional' }
        @{ Title = 'The new Microsoft Edge for Windows 10 Version 1809 for x64-based Systems (KB4584642)'; Group = 'Optional' }
        @{ Title = 'Feature update to Windows 10 Version 1809 for x64-based Systems'; Group = $null }
        @{ Title = 'Update for Windows 10 Version 1809 for x86-based Systems (KB4589208)'; Group = $null }
        @{ Title = '2026-11 Cumulative Update for Windows 11, version 24H2 for arm64-based Systems (KB5132061)'; Group = $null }
        @{ Title = '2026-11 Dynamic Cumulative Update for Windows 11, version 24H2 for x64-based Systems (KB5132061)'; Group = $null }
    ) {
        InModuleScope PatchPaladin -Parameters @{ Title = $Title; Group = $Group } {
            Get-PaladinUpdateGroup -Title $Title | Should -Be $Group
        }
    }

    It 'gives successive releases of the same update line the same supersedence key' -ForEach @(
        @{ Old = '2025-06 Cumulative Update for Windows 11 Version 24H2 for x64-based Systems (KB5060842)'
           New = '2026-11 Cumulative Update for Windows 11, version 24H2 for x64-based Systems (KB5132061) (26100.9974)' }
        @{ Old = '2019-07 Cumulative Update for .NET Framework 3.5, 4.7.2, 4.8 on Windows Server 2019 for x64 (KB4507419)'
           New = '2026-10 Cumulative Update for .NET Framework 3.5, 4.7.2 and 4.8 for Windows Server 2019 for x64 (KB5128923)' }
        @{ Old = '2026-09 Cumulative Update Preview for Windows 11, version 24H2 for x64-based Systems (KB5124010) (26100.9550)'
           New = '2026-10 Cumulative Update for Windows 11, version 24H2 for x64-based Systems (KB5127648) (26100.9711)' }
    ) {
        InModuleScope PatchPaladin -Parameters @{ Old = $Old; New = $New } {
            Get-PaladinSupersedenceKey -Title $Old | Should -Be (Get-PaladinSupersedenceKey -Title $New)
        }
    }

    It 'keeps different .NET payload lines apart' {
        InModuleScope PatchPaladin {
            $a = Get-PaladinSupersedenceKey -Title '2026-10 Cumulative Update for .NET Framework 3.5 and 4.8 for Windows 10 Version 22H2 for x64 (KB5127683)'
            $b = Get-PaladinSupersedenceKey -Title '2026-10 Cumulative Update for .NET Framework 3.5 and 4.8.1 for Windows 10 Version 22H2 for x64 (KB5127689)'
            $a | Should -Not -Be $b
        }
    }
}

Describe 'Get-PaladinUpdate selection' {
    BeforeAll {
        $script:cache = Join-Path $TestDrive 'cache'
        Mock -ModuleName PatchPaladin Search-PaladinCatalog {
            $d = { param($s) [datetime]$s }
            @(
                [pscustomobject]@{ UpdateId = 'a1'; Title = '2026-10 Cumulative Update for Windows 11, version 24H2 for x64-based Systems (KB5127648) (26100.9711)'; Classification = 'Security Updates'; LastUpdated = (& $d '2026-10-13'); Size = 1 }
                [pscustomobject]@{ UpdateId = 'a2'; Title = '2026-11 Cumulative Update for Windows 11, version 24H2 for x64-based Systems (KB5132061) (26100.9974)'; Classification = 'Security Updates'; LastUpdated = (& $d '2026-11-10'); Size = 1 }
                [pscustomobject]@{ UpdateId = 'a3'; Title = '2026-11 Cumulative Update Preview for Windows 11, version 24H2 for x64-based Systems (KB5199999) (26100.9999)'; Classification = 'Updates'; LastUpdated = (& $d '2026-11-25'); Size = 1 }
                [pscustomobject]@{ UpdateId = 'a4'; Title = '2026-11 Cumulative Update for Windows 11, version 25H2 for x64-based Systems (KB5132061) (26200.9974)'; Classification = 'Security Updates'; LastUpdated = (& $d '2026-11-10'); Size = 1 }
                [pscustomobject]@{ UpdateId = 'h1-old'; Title = '2026-10 Cumulative Update for Windows 11 Version 26H1 for x64-based Systems (KB5127646) (28000.3231)'; Classification = 'Security Updates'; LastUpdated = (& $d '2026-10-13'); Size = 1 }
                [pscustomobject]@{ UpdateId = 'h1'; Title = '2026-11 Cumulative Update for Windows 11, version 26H1 for x64-based Systems (KB5132059) (28000.3501)'; Classification = 'Security Updates'; LastUpdated = (& $d '2026-11-10'); Size = 1 }
                [pscustomobject]@{ UpdateId = 'h1-arm'; Title = '2026-11 Cumulative Update for Windows 11, version 26H1 for arm64-based Systems (KB5132059) (28000.3501)'; Classification = 'Security Updates'; LastUpdated = (& $d '2026-11-10'); Size = 1 }
                [pscustomobject]@{ UpdateId = 'h2-old'; Title = '2026-10 Cumulative Update for Windows 11 Version 26H2 for x64-based Systems (KB5127648) (26300.9711)'; Classification = 'Security Updates'; LastUpdated = (& $d '2026-10-13'); Size = 1 }
                [pscustomobject]@{ UpdateId = 'h2'; Title = '2026-11 Cumulative Update for Windows 11, version 26H2 for x64-based Systems (KB5132061) (26300.9974)'; Classification = 'Security Updates'; LastUpdated = (& $d '2026-11-10'); Size = 1 }
                [pscustomobject]@{ UpdateId = 'h2-arm'; Title = '2026-11 Cumulative Update for Windows 11, version 26H2 for arm64-based Systems (KB5132061) (26300.9974)'; Classification = 'Security Updates'; LastUpdated = (& $d '2026-11-10'); Size = 1 }
            )
        }
        Mock -ModuleName PatchPaladin Get-PaladinCatalogFile {
            foreach ($id in $UpdateId) {
                [pscustomobject]@{ UpdateId = $id; Url = "https://cdn/$id-checkpoint.msu"; CdnFileName = 'checkpoint.msu'; FileName = 'windows11.0-kb5043080-x64.msu'; Sha1 = $null; Sha256 = 'AA' }
                [pscustomobject]@{ UpdateId = $id; Url = "https://cdn/$id.msu"; CdnFileName = "$id.msu"; FileName = "$id.msu"; Sha1 = $null; Sha256 = "BB$id" }
            }
        }
    }

    It 'returns only the newest non-preview release, one object per file' {
        $u = @(Get-PaladinUpdate -UpdateOS 'Windows 11' -UpdateBuild 24H2 -UpdateGroup LCU -CachePath $script:cache -Refresh)
        $u.Count | Should -Be 2
        $u.KBNumber | Sort-Object -Unique | Should -Be '5132061'
        $u.FileName | Should -Contain 'windows11.0-kb5043080-x64.msu'
        ($u | Where-Object UpdateBuild -ne '24H2') | Should -BeNullOrEmpty
    }

    It 'lets a newer preview supersede the security release with -IncludePreview' {
        $u = @(Get-PaladinUpdate -UpdateOS 'Windows 11' -UpdateBuild 24H2 -UpdateGroup LCU -CachePath $script:cache -Refresh -IncludePreview)
        $u.KBNumber | Sort-Object -Unique | Should -Be '5199999'
        $u[0].IsPreview | Should -BeTrue
    }

    It 'resolves the latest x64 <Build> release and its checkpoint without mixing branches' -ForEach @(
        @{ Build = '26H1'; UpdateId = 'h1'; KB = '5132059' }
        @{ Build = '26H2'; UpdateId = 'h2'; KB = '5132061' }
    ) {
        $u = @(Get-PaladinUpdate -UpdateOS 'Windows 11' -UpdateBuild $Build -UpdateGroup LCU -CachePath $script:cache -Refresh)
        $u.Count | Should -Be 2
        $u.UpdateId | Sort-Object -Unique | Should -Be $UpdateId
        $u.UpdateBuild | Sort-Object -Unique | Should -Be $Build
        $u.KBNumber | Sort-Object -Unique | Should -Be $KB
        $u.FileName | Should -Contain 'windows11.0-kb5043080-x64.msu'
        $u.FileName | Should -Contain "$UpdateId.msu"
        Should -Invoke -ModuleName PatchPaladin Search-PaladinCatalog -Times 1 -Exactly -Scope It -ParameterFilter {
            $Query -eq ('"Cumulative Update for Windows 11 Version {0}" x64' -f $Build)
        }
    }

    It 'serves results from cache without querying the catalog again' {
        $null = Get-PaladinUpdate -UpdateOS 'Windows 11' -UpdateBuild 24H2 -UpdateGroup LCU -CachePath $script:cache -Refresh
        $u = @(Get-PaladinUpdate -UpdateOS 'Windows 11' -UpdateBuild 24H2 -UpdateGroup LCU -CachePath $script:cache)
        Should -Invoke -ModuleName PatchPaladin Search-PaladinCatalog -Times 1 -Exactly -Scope It
        $u[0].CreationDate | Should -Be ([datetime]'2026-11-10')
    }
}

Describe 'Legacy AdobeSU and Optional selection' {
    BeforeAll {
        $script:legacyCache = Join-Path $TestDrive 'legacy-cache'
        Mock -ModuleName PatchPaladin Search-PaladinCatalog {
            $titles = if ($Query -like '*"Adobe Flash Player"*') {
                @(
                    @{ Id = 'flash-old'; Title = '2019-09 Security Update for Adobe Flash Player for Windows 10 Version 1809 for x64-based Systems (KB4516115)'; Date = '2019-09-10' }
                    @{ Id = 'flash'; Title = '2020-06 Security Update for Adobe Flash Player for Windows 10 Version 1809 for x64-based Systems (KB4561600)'; Date = '2020-06-09' }
                    @{ Id = 'removal'; Title = 'Update for Removal of Adobe Flash Player for Windows 10 Version 1809 for x64-based systems (KB4577586)'; Date = '2020-10-27' }
                )
            }
            elseif ($Query -like '*"Microsoft Edge for *') {
                @(@{ Id = 'edge'; Title = 'The new Microsoft Edge for Windows 10 Version 1809 for x64-based Systems (KB4584642)'; Date = '2020-10-29' })
            }
            else {
                @(
                    @{ Id = 'microcode-old'; Title = '2020-11 Update for Windows 10 Version 1809 for x64-based Systems (KB4589208)'; Date = '2020-11-10' }
                    @{ Id = 'microcode'; Title = '2021-01 Update for Windows 10 Version 1809 for x64-based Systems (KB4589208)'; Date = '2021-01-26' }
                    @{ Id = 'other-fix'; Title = '2021-02 Update for Windows 10 Version 1809 for x64-based Systems (KB4601555)'; Date = '2021-02-09' }
                    @{ Id = 'dbx'; Title = '2022-08 Security Update for Windows 11 22H2 for x64-based Systems (KB5012170)'; Date = '2022-08-09' }
                    @{ Id = 'wrong-build'; Title = '2022-08 Security Update for Windows 11 23H2 for x64-based Systems (KB5012170)'; Date = '2022-08-09' }
                    @{ Id = 'x86'; Title = '2021-01 Update for Windows 10 Version 1809 for x86-based Systems (KB4589208)'; Date = '2021-01-26' }
                    @{ Id = 'lcu'; Title = '2021-02 Cumulative Update for Windows 10 Version 1809 for x64-based Systems (KB4601345)'; Date = '2021-02-09' }
                    @{ Id = 'preview'; Title = '2021-02 Cumulative Update Preview for Windows 10 Version 1809 for x64-based Systems (KB4601383)'; Date = '2021-02-16' }
                    @{ Id = 'feature'; Title = 'Feature update to Windows 10 Version 1809 for x64-based Systems'; Date = '2021-02-09' }
                )
            }
            foreach ($item in $titles) {
                [pscustomobject]@{ UpdateId = $item.Id; Title = $item.Title; Classification = 'Updates'; LastUpdated = [datetime]$item.Date; Size = 1 }
            }
        }
        Mock -ModuleName PatchPaladin Get-PaladinCatalogFile {
            foreach ($id in $UpdateId) {
                [pscustomobject]@{ UpdateId = $id; Url = "https://cdn/$id.msu"; CdnFileName = "$id.msu"; FileName = "$id.msu"; Sha1 = $null; Sha256 = $id }
            }
        }
    }

    It 'resolves Flash updates and removal separately, keeping the latest security release' {
        $u = @(Get-PaladinUpdate -UpdateOS 'Windows 10' -UpdateBuild 1809 -UpdateGroup AdobeSU -CachePath $script:legacyCache -Refresh)
        $u.Count | Should -Be 2
        $u.KBNumber | Should -Contain '4561600'
        $u.KBNumber | Should -Contain '4577586'
        $u.FileName | Should -Contain 'removal.msu'
        ($u | Where-Object UpdateGroup -ne 'AdobeSU') | Should -BeNullOrEmpty
        Should -Invoke -ModuleName PatchPaladin Search-PaladinCatalog -Times 1 -Exactly -Scope It -ParameterFilter {
            $Query -eq '"Adobe Flash Player" "Windows 10 Version 1809" x64'
        }
    }

    It 'keeps independent Optional KBs and Edge, but not older revisions or cumulative updates' {
        $u = @(Get-PaladinUpdate -UpdateOS 'Windows 10' -UpdateBuild 1809 -UpdateGroup Optional -CachePath $script:legacyCache -Refresh -IncludePreview)
        $u.Count | Should -Be 3
        $u.UpdateId | Should -Contain 'microcode'
        $u.UpdateId | Should -Contain 'other-fix'
        $u.UpdateId | Should -Contain 'edge'
        @($u.SupersedenceKey | Sort-Object -Unique).Count | Should -Be 3
        ($u | Where-Object UpdateGroup -ne 'Optional') | Should -BeNullOrEmpty
        Should -Invoke -ModuleName PatchPaladin Search-PaladinCatalog -Times 1 -Exactly -Scope It -ParameterFilter {
            $Query -eq '"Update for Windows 10 Version 1809" x64'
        }
        Should -Invoke -ModuleName PatchPaladin Search-PaladinCatalog -Times 1 -Exactly -Scope It -ParameterFilter {
            $Query -eq '"Microsoft Edge for Windows 10 Version 1809" x64'
        }
    }

    It 'finds standalone Windows 11 fixes whose titles omit Version without crossing builds' {
        $u = @(Get-PaladinUpdate -UpdateOS 'Windows 11' -UpdateBuild 22H2 -UpdateGroup Optional -CachePath $script:legacyCache -Refresh)
        $u.Count | Should -Be 1
        $u[0].KBNumber | Should -Be '5012170'
        $u[0].UpdateBuild | Should -Be '22H2'
        Should -Invoke -ModuleName PatchPaladin Search-PaladinCatalog -Times 1 -Exactly -Scope It -ParameterFilter {
            $Query -eq '"Update for Windows 11 22H2" x64'
        }
    }
}

Describe 'Update store maintenance' {
    It 'syncs AdobeSU and Optional into their own folders without pruning unselected groups' {
        InModuleScope PatchPaladin -Parameters @{ Root = (Join-Path $TestDrive 'legacy-store') } {
            Mock Get-PaladinUpdate {
                @(
                    [pscustomobject]@{ UpdateGroup = 'AdobeSU'; Title = 'Flash removal'; FileName = 'flash.msu' }
                    [pscustomobject]@{ UpdateGroup = 'Optional'; Title = 'Standalone fix'; FileName = 'fix.msu' }
                )
            }

            
            Mock Save-PaladinUpdate {}
            $lcu = Join-Path $Root 'Windows 10\1809\LCU\Existing'
            $staleAdobe = Join-Path $Root 'Windows 10\1809\AdobeSU\Old'
            $staleOptional = Join-Path $Root 'Windows 10\1809\Optional\Old'
            New-Item -ItemType Directory -Path $lcu, $staleAdobe, $staleOptional -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $lcu 'keep.msu') -Value 'existing'

            Sync-PaladinUpdateStore -Path $Root -UpdateOS 'Windows 10' -UpdateBuild 1809 -UpdateGroup AdobeSU, Optional

            Should -Invoke Get-PaladinUpdate -Times 1 -Exactly -ParameterFilter {
                $UpdateOS -eq 'Windows 10' -and $UpdateBuild -eq '1809' -and
                $UpdateGroup.Count -eq 2 -and $UpdateGroup -contains 'AdobeSU' -and $UpdateGroup -contains 'Optional'
            }
            Should -Invoke Save-PaladinUpdate -Times 1 -Exactly -ParameterFilter {
                $DownloadPath -eq (Join-Path $Root 'Windows 10\1809\AdobeSU') -and $InputObject[0].UpdateGroup -eq 'AdobeSU'
            }
            Should -Invoke Save-PaladinUpdate -Times 1 -Exactly -ParameterFilter {
                $DownloadPath -eq (Join-Path $Root 'Windows 10\1809\Optional') -and $InputObject[0].UpdateGroup -eq 'Optional'
            }
            Test-Path -LiteralPath $staleAdobe | Should -BeFalse
            Test-Path -LiteralPath $staleOptional | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $lcu 'keep.msu') | Should -BeTrue
        }
    }

    It 'removes superseded title folders and stale files but keeps current content' {
        InModuleScope PatchPaladin -Parameters @{ Root = (Join-Path $TestDrive 'LCU') } {
            $current = '2026-11 Cumulative Update for Windows 11, version 24H2 for x64-based Systems (KB5132061) (26100.9974)'
            $old = '2026-10 Cumulative Update for Windows 11, version 24H2 for x64-based Systems (KB5127648) (26100.9711)'
            New-Item -ItemType Directory -Path (Join-Path $Root $current), (Join-Path $Root $old) -Force | Out-Null
            Set-Content (Join-Path $Root "$current\windows11.0-kb5132061-x64.msu") 'x'
            Set-Content (Join-Path $Root "$current\leftover.msu") 'x'
            Set-Content (Join-Path $Root "$old\windows11.0-kb5127648-x64.msu") 'x'

            Remove-PaladinStaleContent -GroupRoot $Root -Current @(
                [pscustomobject]@{ Title = $current; FileName = 'windows11.0-kb5132061-x64.msu' }
            )

            Test-Path (Join-Path $Root $old) | Should -BeFalse
            Test-Path (Join-Path $Root "$current\windows11.0-kb5132061-x64.msu") | Should -BeTrue
            Test-Path (Join-Path $Root "$current\leftover.msu") | Should -BeFalse
        }
    }

    It 'maps groups to the WIM Witch folder names' {
        InModuleScope PatchPaladin {
            Get-PaladinStoreFolderName -UpdateGroup 'SetupDU' | Should -Be 'Dynamic'
            Get-PaladinStoreFolderName -UpdateGroup 'ComponentDU SafeOS' | Should -Be 'SafeOS'
            Get-PaladinStoreFolderName -UpdateGroup 'LCU' | Should -Be 'LCU'
        }
    }
}

Describe 'Checkpoint download sets and JSON metadata' {
    BeforeAll {
        function New-LcuFixture {
            param([string]$Root, [string]$TargetKB = '5000004')
            New-Item -ItemType Directory -Path $Root -Force | Out-Null
            $files = @(foreach ($kb in '5000001', '5000002', '5000003', $TargetKB) {
                $name = "windows11.0-kb$kb-x64.msu"
                $source = Join-Path $Root $name
                [IO.File]::WriteAllText($source, "Fixture MSU $kb")
                [pscustomobject]@{ FileName = $name; Sha256 = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash; Sha1 = $null; Url = $source }
            })
            foreach ($file in $files) {
                [pscustomobject]@{
                    Title = 'LCU fixture'; KBNumber = $TargetKB; UpdateId = "fixture-$TargetKB"
                    UpdateOS = 'Windows 11'; UpdateBuild = '25H2'; UpdateGroup = 'LCU'
                    FileName = $file.FileName; Sha256 = $file.Sha256; Sha1 = $null
                    OriginUri = $file.Url; RequiredFiles = $files
                }
            }
        }
    }

    BeforeEach {
        $script:caseRoot = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $script:fixture = @(New-LcuFixture -Root (Join-Path $script:caseRoot 'source'))
        $script:destination = Join-Path $script:caseRoot 'download'
        $script:lcuFolder = Join-Path $script:destination 'LCU fixture'
        Mock -ModuleName PatchPaladin Invoke-PaladinDownload {
            Copy-Item -LiteralPath $Uri -Destination $Destination -ErrorAction Stop
        }
    }

    It 'saves three checkpoints and the target, publishing a verified JSON manifest last' {
        $saved = @($script:fixture | Save-PaladinUpdate -DownloadPath $script:destination)
        $saved.Count | Should -Be 4
        $manifest = Get-Content -LiteralPath (Join-Path $script:lcuFolder 'KB5000004.json') -Raw | ConvertFrom-Json
        $manifest.TargetKB | Should -Be '5000004'
        $manifest.TargetMSU | Should -Be 'windows11.0-kb5000004-x64.msu'
        $manifest.CheckpointMSUs.Count | Should -Be 3
        $manifest.Files.Count | Should -Be 4
        $manifest.UpdateId | Should -Be 'fixture-5000004'
        $manifest.CompletedUtc | Should -Not -BeNullOrEmpty
        (Get-PaladinLcuTarget -Path $script:lcuFolder).Name | Should -Be $manifest.TargetMSU
    }

    It 'rejects a filtered pipeline that omits required checkpoint files' {
        { $script:fixture[-1] | Save-PaladinUpdate -DownloadPath $script:destination -ErrorAction Stop } | Should -Throw '*complete catalog file set*'
        Test-Path -LiteralPath $script:lcuFolder | Should -BeFalse
        Should -Invoke -ModuleName PatchPaladin Invoke-PaladinDownload -Times 0 -Exactly
    }

    It 'supports a single target MSU with no checkpoint dependencies' {
        $target = $script:fixture[-1]
        $target.RequiredFiles = @($target.RequiredFiles[-1])
        $saved = @($target | Save-PaladinUpdate -DownloadPath $script:destination)
        $saved.Count | Should -Be 1
        $manifest = Get-Content -LiteralPath (Join-Path $script:lcuFolder 'KB5000004.json') -Raw | ConvertFrom-Json
        @($manifest.CheckpointMSUs).Count | Should -Be 0
        (Get-PaladinLcuTarget -Path $script:lcuFolder).Name | Should -Be $target.FileName
    }

    It 'rejects an <Problem> target before downloading any files' -ForEach @(
        @{ Problem = 'absent' }
        @{ Problem = 'ambiguous' }
    ) {
        if ($Problem -eq 'absent') {
            foreach ($update in $script:fixture) { $update.KBNumber = '9999999' }
        } else {
            $script:fixture[0].FileName = 'windows11.0-kb5000004-x64-alt.msu'
            $script:fixture[0].RequiredFiles[0].FileName = $script:fixture[0].FileName
        }
        { $script:fixture | Save-PaladinUpdate -DownloadPath $script:destination -ErrorAction Stop } | Should -Throw '*exactly one target MSU*'
        Should -Invoke -ModuleName PatchPaladin Invoke-PaladinDownload -Times 0 -Exactly
    }

    It 'keeps ordinary downloads and relative PowerShell paths working without LCU metadata' {
        $update = $script:fixture[-1]
        $update.UpdateGroup = 'DotNetCU'
        Push-Location -LiteralPath $script:caseRoot
        try {
            $saved = @($update | Save-PaladinUpdate -DownloadPath '.\relative-download')
            $again = @($update | Save-PaladinUpdate -DownloadPath '.\relative-download')
            $expectedFolder = Join-Path $script:caseRoot 'relative-download\LCU fixture'
            $saved[0].DirectoryName | Should -Be $expectedFolder
            $again[0].FullName | Should -Be $saved[0].FullName
            @(Get-ChildItem -LiteralPath $expectedFolder -Filter '*.json').Count | Should -Be 0
            Should -Invoke -ModuleName PatchPaladin Invoke-PaladinDownload -Times 1 -Exactly
        } finally {
            Pop-Location
        }
    }

    It 'does not publish metadata when a downloaded checkpoint fails verification' {
        Mock -ModuleName PatchPaladin Invoke-PaladinDownload { Set-Content -LiteralPath $Destination -Value 'corrupt download' }
        { $script:fixture | Save-PaladinUpdate -DownloadPath $script:destination -ErrorAction Stop } | Should -Throw '*Hash verification failed*'
        @(Get-ChildItem -LiteralPath $script:lcuFolder -Force).Count | Should -Be 0
    }

    It 'preserves the previous ready set and metadata when a replacement download fails' {
        $null = $script:fixture | Save-PaladinUpdate -DownloadPath $script:destination
        $metadataPath = Join-Path $script:lcuFolder 'KB5000004.json'
        $before = Get-Content -LiteralPath $metadataPath -Raw
        $replacement = @(New-LcuFixture -Root (Join-Path $script:caseRoot 'replacement') -TargetKB 5000005)
        Mock -ModuleName PatchPaladin Invoke-PaladinDownload { throw 'Fixture network failure' }
        { $replacement | Save-PaladinUpdate -DownloadPath $script:destination -ErrorAction Stop } | Should -Throw '*Fixture network failure*'
        Get-Content -LiteralPath $metadataPath -Raw | Should -BeExactly $before
        Test-Path -LiteralPath (Join-Path $script:lcuFolder 'KB5000005.json') | Should -BeFalse
        (Get-PaladinLcuTarget -Path $script:lcuFolder).Name | Should -Be 'windows11.0-kb5000004-x64.msu'
        @(Get-ChildItem -LiteralPath $script:lcuFolder -Directory -Force).Count | Should -Be 0
    }

    It 'replaces old metadata and removes unrelated MSUs only after the new set verifies' {
        $null = $script:fixture | Save-PaladinUpdate -DownloadPath $script:destination
        $replacement = @(New-LcuFixture -Root (Join-Path $script:caseRoot 'replacement') -TargetKB 5000005)
        $null = $replacement | Save-PaladinUpdate -DownloadPath $script:destination
        Test-Path -LiteralPath (Join-Path $script:lcuFolder 'KB5000004.json') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $script:lcuFolder 'windows11.0-kb5000004-x64.msu') | Should -BeFalse
        (Get-PaladinLcuTarget -Path $script:lcuFolder).Name | Should -Be 'windows11.0-kb5000005-x64.msu'
        @(Get-ChildItem -LiteralPath $script:lcuFolder -File -Filter 'KB*.json').Count | Should -Be 1
    }

    It 'reverifies existing LCUs and repairs corruption even without VerifyExisting' {
        $null = $script:fixture | Save-PaladinUpdate -DownloadPath $script:destination
        Set-Content -LiteralPath (Join-Path $script:lcuFolder $script:fixture[-1].FileName) -Value 'corruption'
        $null = $script:fixture | Save-PaladinUpdate -DownloadPath $script:destination
        (Get-PaladinLcuTarget -Path $script:lcuFolder).Name | Should -Be $script:fixture[-1].FileName
        Should -Invoke -ModuleName PatchPaladin Invoke-PaladinDownload -Times 5 -Exactly
    }

    It 'does not download or publish metadata under WhatIf' {
        $null = $script:fixture | Save-PaladinUpdate -DownloadPath $script:destination -WhatIf
        Test-Path -LiteralPath $script:lcuFolder | Should -BeFalse
        Should -Invoke -ModuleName PatchPaladin Invoke-PaladinDownload -Times 0 -Exactly
    }

    It 'rejects an unsafe or incomplete application set: <Problem>' -ForEach @(
        @{ Problem = 'missing checkpoint' }
        @{ Problem = 'corrupt file' }
        @{ Problem = 'missing manifest' }
        @{ Problem = 'ambiguous manifests' }
        @{ Problem = 'unrelated MSU' }
        @{ Problem = 'nested MSU' }
        @{ Problem = 'mismatched target' }
        @{ Problem = 'path traversal' }
        @{ Problem = 'missing hash' }
        @{ Problem = 'malformed JSON' }
    ) {
        $null = $script:fixture | Save-PaladinUpdate -DownloadPath $script:destination
        $metadataPath = Join-Path $script:lcuFolder 'KB5000004.json'
        $manifest = Get-Content -LiteralPath $metadataPath -Raw | ConvertFrom-Json
        switch ($Problem) {
            'missing checkpoint' { Remove-Item -LiteralPath (Join-Path $script:lcuFolder $manifest.CheckpointMSUs[0]) }
            'corrupt file' { Set-Content -LiteralPath (Join-Path $script:lcuFolder $manifest.TargetMSU) -Value 'corruption' }
            'missing manifest' { Remove-Item -LiteralPath $metadataPath }
            'ambiguous manifests' { Copy-Item -LiteralPath $metadataPath -Destination (Join-Path $script:lcuFolder 'KB5000005.json') }
            'unrelated MSU' { Set-Content -LiteralPath (Join-Path $script:lcuFolder 'windows11.0-kb9999999-x64.msu') -Value 'unrelated' }
            'nested MSU' {
                $nested = Join-Path $script:lcuFolder 'nested'
                New-Item -ItemType Directory -Path $nested | Out-Null
                Set-Content -LiteralPath (Join-Path $nested 'windows11.0-kb9999999-x64.msu') -Value 'unrelated'
            }
            'mismatched target' {
                $manifest.TargetMSU = $manifest.CheckpointMSUs[0]
                $manifest | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $metadataPath
            }
            'path traversal' {
                $manifest.Files[0].FileName = '..\windows11.0-kb5000001-x64.msu'
                $manifest | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $metadataPath
            }
            'missing hash' {
                $manifest.Files[0].Sha256 = $null
                $manifest | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $metadataPath
            }
            'malformed JSON' { Set-Content -LiteralPath $metadataPath -Value '{invalid' }
        }
        { Get-PaladinLcuTarget -Path $script:lcuFolder -ErrorAction Stop } | Should -Throw
    }

    It 'retains a shared checkpoint in each selected LCU set' {
        Mock -ModuleName PatchPaladin Search-PaladinCatalog {
            foreach ($suffix in 'A', 'B') {
                [pscustomobject]@{
                    UpdateId = $suffix
                    Title = "2026-11 Cumulative Update for Windows 11 Version 25H2 for x64-based Systems $suffix (KB5000004)"
                    Classification = 'Security Updates'; LastUpdated = [datetime]'2026-11-10'; Size = 1
                }
            }
        }
        Mock -ModuleName PatchPaladin Get-PaladinCatalogFile {
            foreach ($id in $UpdateId) {
                [pscustomobject]@{ UpdateId = $id; Url = 'https://cdn/checkpoint.msu'; FileName = 'windows11.0-kb5000001-x64.msu'; Sha256 = 'shared'; Sha1 = $null }
                [pscustomobject]@{ UpdateId = $id; Url = "https://cdn/$id.msu"; FileName = 'windows11.0-kb5000004-x64.msu'; Sha256 = $id; Sha1 = $null }
            }
        }
        $u = @(Get-PaladinUpdate -UpdateOS 'Windows 11' -UpdateBuild 25H2 -UpdateGroup LCU -CachePath (Join-Path $script:caseRoot 'cache') -Refresh)
        $u.Count | Should -Be 4
        foreach ($group in ($u | Group-Object Title)) {
            $group.Count | Should -Be 2
            $group.Group.FileName | Should -Contain 'windows11.0-kb5000001-x64.msu'
            @($group.Group[0].RequiredFiles).Count | Should -Be 2
        }
    }

    It 'preserves the current JSON during store cleanup and removes obsolete metadata' {
        $null = $script:fixture | Save-PaladinUpdate -DownloadPath $script:destination
        Set-Content -LiteralPath (Join-Path $script:lcuFolder 'KB1111111.json') -Value 'obsolete'
        InModuleScope PatchPaladin -Parameters @{ Root = $script:destination; Current = $script:fixture } {
            Remove-PaladinStaleContent -GroupRoot $Root -Current $Current
        }
        Test-Path -LiteralPath (Join-Path $script:lcuFolder 'KB5000004.json') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $script:lcuFolder 'KB1111111.json') | Should -BeFalse
        (Get-PaladinLcuTarget -Path $script:lcuFolder).Name | Should -Be $script:fixture[-1].FileName
    }

    It 'does not prune the previous store if downloading a replacement fails' {
        Mock -ModuleName PatchPaladin Get-PaladinUpdate { [pscustomobject]@{ UpdateGroup = 'LCU'; Title = 'LCU fixture'; FileName = 'target.msu' } }
        Mock -ModuleName PatchPaladin Save-PaladinUpdate { throw 'Fixture download failure' }
        Mock -ModuleName PatchPaladin Remove-PaladinStaleContent { throw 'Pruning must not run after a failed download.' }
        { Sync-PaladinUpdateStore -Path $script:destination -UpdateOS 'Windows 11' -UpdateBuild 25H2 -UpdateGroup LCU -ErrorAction Stop } | Should -Throw '*Fixture download failure*'
        Should -Invoke -ModuleName PatchPaladin Remove-PaladinStaleContent -Times 0 -Exactly
    }
}
