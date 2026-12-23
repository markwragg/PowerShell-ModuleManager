BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
    Reset-FakeModules
    Set-FakeGalleryCache
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'Get-ManagedModuleReleaseNote' {

    BeforeEach {
        # Fetches from the network (see Get-MMReleaseNotePage.Tests.ps1).
        Mock Get-MMReleaseNotePage -ModuleName ModuleManager { @{ 'psgallery|mmalpha' = @('first page') } }
        # Versions 1.0.0 to 2.0.0 (and 2.0.0-beta1, 2.5.0 and 3.0.0), filtered as Get-MMUpdateReleaseNote would.
        Mock Get-MMUpdateReleaseNote -ModuleName ModuleManager {
            # A sortable key: the version, then a prerelease before its release.
            $key = {
                param($v)
                $p = $v.Split('-', 2)
                $b = [version]$p[0]
                $pre = if ($p.Count -gt 1) { "0$($p[1])" } else { '1' }
                '{0:D5}.{1:D5}.{2:D5}.{3}' -f $b.Major, $b.Minor, [Math]::Max($b.Build, 0), $pre
            }
            $from = & $key $FromVersion
            $to = & $key $ToVersion
            foreach ($v in '3.0.0', '2.5.0', '2.0.0', '2.0.0-beta1', '1.1.0', '1.0.0') {
                if ($v.Contains('-') -and -not ($Prerelease -or $ToVersion.Contains('-'))) { continue }
                $k = & $key $v
                if ($k -le $from -or $k -gt $to) { continue }
                [pscustomobject]@{ Version = $v; Published = [datetime]'2026-01-01'; ReleaseNotes = "Notes $v" }
            }
        }
        Mock Resolve-MMChangelogNote -ModuleName ModuleManager {
            foreach ($n in $Note) { $n | Select-Object -Property *, @{ Name = 'Source'; Expression = { 'CHANGELOG.md' } } }
        }
    }

    It 'Gets the notes of every version after the installed one up to the latest, newest first' {
        $notes = @(Get-ManagedModuleReleaseNote MMAlpha)
        # MMAlpha 2.0.0-beta1 is installed, so prereleases are included; 2.0.0 is the latest.
        $notes.Version | Should -Be @('2.0.0')
        $notes[0].Name | Should -Be 'MMAlpha'
        $notes[0].ReleaseNotes | Should -Be 'Notes 2.0.0'
        $notes[0].Published | Should -Be ([datetime]'2026-01-01')
        $notes[0].Source | Should -Be 'CHANGELOG.md'
        $notes[0].Repository | Should -Be 'PSGallery'
        $notes[0].PSObject.TypeNames[0] | Should -Be 'ModuleManager.ReleaseNote'
        Should -Invoke Get-MMUpdateReleaseNote -ModuleName ModuleManager -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'MMAlpha' -and $Repository -eq 'PSGallery' -and $FromVersion -eq '2.0.0-beta1' -and $ToVersion -eq '2.0.0' -and $Prerelease
        }
    }

    It 'Takes the versions from Get-ManagedModuleUpdate in the pipeline, and gets the latest version''s notes with no update' {
        $notes = @(Get-ManagedModuleUpdate MMAlpha, MMDependent, MMGamma | Get-ManagedModuleReleaseNote)
        ($notes | Where-Object Name -EQ 'MMAlpha').Version | Should -Be @('2.0.0')
        # Up to date: the latest version's notes.
        ($notes | Where-Object Name -EQ 'MMDependent').Version | Should -Be @('1.0.0')
        # Newer than the repository: the repository's latest version's notes.
        ($notes | Where-Object Name -EQ 'MMGamma').Version | Should -Be @('2.5.0')
    }

    It 'Gets the notes between -FromVersion and -ToVersion, without looking the module up when -Repository is given too' {
        Mock Get-ManagedModuleUpdate -ModuleName ModuleManager { throw 'Not expected' }
        $notes = @(Get-ManagedModuleReleaseNote MMNotInstalled -FromVersion 1.0.0 -ToVersion 2.5.0 -Repository PSGallery)
        $notes.Version | Should -Be @('2.5.0', '2.0.0', '1.1.0')
        $notes.Name | Select-Object -Unique | Should -Be 'MMNotInstalled'

        # -IncludePrerelease adds the prereleases in between.
        @(Get-ManagedModuleReleaseNote MMNotInstalled -FromVersion 1.1.0 -ToVersion 2.5.0 -Repository PSGallery -IncludePrerelease).Version |
            Should -Be @('2.5.0', '2.0.0', '2.0.0-beta1')
    }

    It 'Fetches the modules together, and passes on what was fetched for each' {
        $null = Get-ManagedModuleReleaseNote MMAlpha, MMDependent
        Should -Invoke Get-MMReleaseNotePage -ModuleName ModuleManager -Times 1 -Exactly -ParameterFilter { $Module.Count -eq 2 }
        Should -Invoke Get-MMUpdateReleaseNote -ModuleName ModuleManager -Times 1 -Exactly -ParameterFilter { $Name -eq 'MMAlpha' -and $FirstPage[0] -eq 'first page' }
        Should -Invoke Get-MMUpdateReleaseNote -ModuleName ModuleManager -Times 1 -Exactly -ParameterFilter { $Name -eq 'MMDependent' -and -not $FirstPage }
    }

    It 'Uses -FromVersion with the latest version when no -ToVersion is given' {
        @(Get-ManagedModuleReleaseNote MMDependent -FromVersion 0.1.0).Version | Should -Be @('1.0.0')
    }

    It 'Keeps links to change logs with -NoChangelog' {
        $notes = @(Get-ManagedModuleReleaseNote MMAlpha -NoChangelog)
        $notes[0].Source | Should -BeNullOrEmpty
        $notes[0].PSObject.Properties.Name | Should -Contain 'Source'
        Should -Invoke Resolve-MMChangelogNote -ModuleName ModuleManager -Times 0 -Exactly
    }

    It 'Is an error for a module that isn''t in its repository, and goes on to the others' {
        $notes = @(Get-ManagedModuleReleaseNote MMBeta, MMAlpha -ErrorAction SilentlyContinue -ErrorVariable errs)
        $notes.Name | Should -Be @('MMAlpha')
        "$($errs | Select-Object -Last 1)" | Should -BeLike "Can't get the release notes of MMBeta from PSGallery:*NotInRepository*"
    }

    It 'Is an error when the repository can''t be asked' {
        Mock Get-MMUpdateReleaseNote -ModuleName ModuleManager { throw 'The feed is down' }
        $notes = @(Get-ManagedModuleReleaseNote MMAlpha -ErrorAction SilentlyContinue -ErrorVariable errs)
        $notes | Should -BeNullOrEmpty
        "$($errs | Select-Object -Last 1)" | Should -Be "Can't get the release notes of MMAlpha from PSGallery: The feed is down"
    }

    It 'Leaves out -Exclude names, and gets each module once' {
        $notes = @(Get-ManagedModuleReleaseNote MM* -Exclude MMBeta, MMGamma)
        ($notes.Name | Sort-Object -Unique) | Should -Be @('MMAlpha', 'MMDependent')
        @('MMAlpha', 'MMAlpha') | Get-ManagedModuleReleaseNote | Should -HaveCount 1
    }

    It 'Shows each version under a heading, with its notes indented and wrapped, and escape sequences removed' {
        $long = (1..60 | ForEach-Object { "word$_" }) -join ' '
        $notes = @(
            [pscustomobject]@{
                PSTypeName = 'ModuleManager.ReleaseNote'; Name = 'MMThing'; Version = '1.2.0'; Published = [datetime]'2026-03-01'; Source = 'CHANGELOG.md'; Repository = 'PSGallery'
                ReleaseNotes = "* [feature] $long`r`n`r`n### Notes$([char]27)]0;title$([char]7)$([char]27)[31m here"
            }
            [pscustomobject]@{ PSTypeName = 'ModuleManager.ReleaseNote'; Name = 'MMThing'; Version = '1.1.0'; Published = $null; Source = $null; Repository = 'PSGallery'; ReleaseNotes = $null }
        )
        $text = ($notes | Out-String -Width 500) -replace '\x1b\[[0-9;]*m', ''
        $lines = @($text -split '\r?\n')
        $lines | Should -Contain 'MMThing 1.2.0 (2026-03-01, from CHANGELOG.md)'
        $lines | Should -Contain '  ### Notes here'
        $lines | Should -Contain 'MMThing 1.1.0'
        $lines | Should -Contain '  (no release notes)'
        $text | Should -Not -Match '[\x00-\x09\x0B\x0C\x0E-\x1F]'
        # The list item is indented, and its wrapped lines line up under its text.
        $start = [array]::IndexOf($lines, ($lines | Where-Object { $_ -like '  `* `[feature`]*' } | Select-Object -First 1))
        $start | Should -BeGreaterOrEqual 0
        for ($i = $start + 1; $lines[$i]; $i++) { $lines[$i] | Should -Match '^    \S' }
    }

    It 'Warns when the repository has no listed versions in the range' {
        Mock Get-MMUpdateReleaseNote -ModuleName ModuleManager { }
        $notes = @(Get-ManagedModuleReleaseNote MMAlpha -WarningVariable warns -WarningAction SilentlyContinue)
        $notes | Should -BeNullOrEmpty
        "$($warns[0])" | Should -Be 'PSGallery has no listed versions of MMAlpha after 2.0.0-beta1 up to 2.0.0.'
    }
}
