BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'Resolve-MMChangelogNote' {

    BeforeAll {
        InModuleScope ModuleManager {
            $script:MMTestChangelog = @'
# Change Log

## [Unreleased]

* Not released yet.

## [1.2.0] - 2026-03-01

* [feature] Added `Thing`.

### Notes

More about 1.2.0.

## 1.1.0

* [fix] Fixed 1.1.0.

## v1.0.0

* First.
'@
            function script:New-FakeNote([string]$Version, [string]$Notes) { [pscustomobject]@{ Version = $Version; Published = $null; ReleaseNotes = $Notes } }
        }
    }

    It 'Replaces a link to a change log on GitHub with each version''s section of it, reading the file once' {
        InModuleScope ModuleManager {
            Mock Invoke-WebRequest { [pscustomobject]@{ Content = $script:MMTestChangelog } }
            $link = 'https://github.com/someone/MMThing/blob/main/CHANGELOG.md'
            $notes = @(Resolve-MMChangelogNote -Note @((New-FakeNote '1.2.0' $link), (New-FakeNote '1.1.0' " $link "), (New-FakeNote '1.0.5' $link)))
            $notes[0].ReleaseNotes | Should -Be "* [feature] Added ``Thing``.`n`n### Notes`n`nMore about 1.2.0."
            $notes[0].Source | Should -Be 'CHANGELOG.md'
            $notes[1].ReleaseNotes | Should -Be '* [fix] Fixed 1.1.0.'
            # Not in the change log: keeps its link.
            $notes[2].ReleaseNotes | Should -Be $link
            $notes[2].Source | Should -BeNullOrEmpty
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter { $Uri -eq 'https://raw.githubusercontent.com/someone/MMThing/main/CHANGELOG.md' }
        }
    }

    It 'Leaves alone notes that are more than a link, links to other places, and links it can''t read' {
        InModuleScope ModuleManager {
            Mock Invoke-WebRequest { throw 'Not found' }
            $notes = @(Resolve-MMChangelogNote -Note @(
                    (New-FakeNote '1.2.0' 'See https://github.com/someone/MMThing/blob/main/CHANGELOG.md for details')
                    (New-FakeNote '1.1.0' 'https://example.com/CHANGELOG.md')
                    (New-FakeNote '1.0.0' 'https://github.com/someone/MMThing/releases')
                    (New-FakeNote '0.9.0' 'https://github.com/someone/MMThing/blob/main/CHANGELOG.md')
                ))
            @($notes | ForEach-Object Source | Where-Object { $_ }) | Should -BeNullOrEmpty
            $notes[3].ReleaseNotes | Should -Be 'https://github.com/someone/MMThing/blob/main/CHANGELOG.md'
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly
        }
    }
}
