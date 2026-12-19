BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    # The PSResourceGet test mocks its command, so it must be loaded where the module can see it (see GalleryLookup.Tests.ps1).
    Import-Module Microsoft.PowerShell.PSResourceGet -Global -ErrorAction SilentlyContinue
    Initialize-MMTestEnvironment
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'Get-MMUpdateReleaseNote' {

    It 'From a NuGet v2 feed, lists each version after the installed one up to the update, newest first' {
        InModuleScope ModuleManager {
            Mock Get-MMRepositoryApi { 'https://feed.invalid/api/v2' }
            Mock Invoke-RestMethod {
                $entries = foreach ($v in @(
                        , @('1.0.0', '2025-01-01T00:00:00', 'Installed')
                        , @('1.1.0', '2025-02-01T00:00:00', '  Added `Thing`.  ')
                        , @('1.2.0', '1900-01-01T00:00:00', 'Unlisted')
                        , @('1.3.0-beta1', '2025-03-01T00:00:00', 'A prerelease')
                        , @('1.3.0', '2025-04-01T00:00:00', '')
                        , @('2.0.0', '2025-05-01T00:00:00', 'Newer than the update')
                    )) {
                    "<entry><m:properties><d:Version>$($v[0])</d:Version><d:Published m:type=`"Edm.DateTime`">$($v[1])</d:Published><d:ReleaseNotes>$($v[2])</d:ReleaseNotes></m:properties></entry>"
                }
                ([xml]"<feed xmlns=`"http://www.w3.org/2005/Atom`" xmlns:d=`"http://schemas.microsoft.com/ado/2007/08/dataservices`" xmlns:m=`"http://schemas.microsoft.com/ado/2007/08/dataservices/metadata`">$($entries -join '')</feed>").feed.entry
            }
            $notes = @(Get-MMUpdateReleaseNote -Name 'MMThing' -Repository 'PSGallery' -FromVersion '1.0.0' -ToVersion '1.3.0')
            $notes.Version | Should -Be @('1.3.0', '1.1.0')
            # A real $null (not AutomationNull, which Select-Object turns into an empty object), so
            # Resolve-MMChangelogNote can read it.
            $null -eq $notes[0].ReleaseNotes | Should -BeTrue
            { Resolve-MMChangelogNote -Note $notes -ErrorAction Stop } | Should -Not -Throw
            $notes[1].ReleaseNotes | Should -Be 'Added `Thing`.'
            $notes[1].Published | Should -Be ([datetime]'2025-02-01')
            Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter { [uri]::UnescapeDataString($Uri) -like "https://feed.invalid/api/v2/FindPackagesById()?id='MMThing'&`$select=Version,Published,ReleaseNotes*" }

            # A prerelease update includes prereleases.
            @(Get-MMUpdateReleaseNote -Name 'MMThing' -Repository 'PSGallery' -FromVersion '1.1.0' -ToVersion '1.3.0-beta1').Version | Should -Be @('1.3.0-beta1')
        }
    }

    It 'Without a feed, lists them with PSResourceGet' {
        if (-not (Get-Command -Name Find-PSResource -ErrorAction Ignore)) { Set-ItResult -Skipped -Because 'PSResourceGet is not installed'; return }
        InModuleScope ModuleManager {
            Mock Get-MMRepositoryApi { $null }
            Mock Get-MMBackend { 'PSResourceGet' }
            Mock Find-PSResource {
                foreach ($v in '1.0.0', '1.5.0', '2.0.0') { [pscustomobject]@{ Version = [version]$v; Prerelease = ''; PublishedDate = [datetime]'2025-01-01'; ReleaseNotes = "Notes $v" } }
            }
            $notes = @(Get-MMUpdateReleaseNote -Name 'MMThing' -Repository 'Private' -FromVersion '1.0.0' -ToVersion '2.0.0')
            $notes.Version | Should -Be @('2.0.0', '1.5.0')
            $notes.ReleaseNotes | Should -Be @('Notes 2.0.0', 'Notes 1.5.0')
            Should -Invoke Find-PSResource -Times 1 -Exactly -ParameterFilter { $Version -eq '*' -and $Repository -eq 'Private' }
        }
    }
}
