BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    # These tests mock the package managers' commands, so the real modules must be loaded and visible from
    # inside the module under test. -Global matters: the build runs Pester from within psake (a module), and a
    # plain Import-Module would land in psake's scope, out of sight of InModuleScope ModuleManager.
    Import-Module Microsoft.PowerShell.PSResourceGet, PowerShellGet -Global -ErrorAction SilentlyContinue
    Initialize-MMTestEnvironment
    # No Reset-FakeModules here: nothing below needs the fake module tree, and pointing PSModulePath at it
    # would hide the package managers from command lookup and from the lookup runspaces.
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'The repository lookup script' {

    Context 'With PSResourceGet' {

        It 'Returns the newest version found, with its dependencies' {
            InModuleScope ModuleManager {
                Mock Find-PSResource {
                    [pscustomobject]@{ Name = 'MMThing'; Version = [version]'1.0.0'; Prerelease = ''; PublishedDate = [datetime]'2025-01-01'; Dependencies = @() }
                    [pscustomobject]@{
                        Name = 'MMThing'; Version = [version]'2.0.0'; Prerelease = 'beta1'; PublishedDate = [datetime]'2025-06-01'
                        Dependencies = @($null, [pscustomobject]@{ Name = 'MMCore'; VersionRange = '[1.5.0, )' })
                    }
                }
                $r = & $script:MMLookupScript -Names 'mmthing' -Repository 'PSGallery' -Prerelease $true -Backend 'PSResourceGet'
                $r.Status | Should -Be 'Found'
                $r.RequestedName | Should -Be 'mmthing'
                $r.Name | Should -Be 'MMThing'
                $r.Version | Should -Be '2.0.0-beta1'
                $r.ModuleVersion | Should -Be ([version]'2.0.0')
                $r.PrereleaseLabel | Should -Be 'beta1'
                $r.Dependencies | Should -Be @('MMCore|[1.5.0, )')
                Should -Invoke Find-PSResource -Times 1 -ParameterFilter { $Name -eq 'mmthing' -and $Repository -eq 'PSGallery' -and $Prerelease }
            }
        }

        It 'Reports <Status> when the search fails with "<Message>"' -ForEach @(
            @{ Message = "Package 'MMThing' could not be found"; Status = 'NotFound' }
            @{ Message = 'The remote server returned an error: (503)'; Status = 'Error' }
        ) {
            InModuleScope ModuleManager -Parameters $_ {
                Mock Find-PSResource ([scriptblock]::Create("throw '$($Message.Replace("'", "''"))'"))
                $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PSResourceGet'
                $r.Status | Should -Be $Status
                $r.Error | Should -Be $Message
                $r.Version | Should -BeNullOrEmpty
                $r.Dependencies.Count | Should -Be 0
            }
        }

        It 'Works with PowerShellGet 1.x, which has no -AllowPrerelease' {
            InModuleScope ModuleManager {
                # How Windows PowerShell's built-in PowerShellGet 1.0.0.1 looks: no -AllowPrerelease.
                Mock Get-Command { [pscustomobject]@{ Parameters = @{ Name = $null; Repository = $null } } } -ParameterFilter { $Name -eq 'PowerShellGet\Find-Module' }
                Mock Find-Module { [pscustomobject]@{ Name = 'MMThing'; Version = '1.5'; PublishedDate = $null; Dependencies = @() } }

                $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PowerShellGet'
                $r.Status | Should -Be 'Found'
                Should -Invoke Find-Module -Times 1 -Exactly -ParameterFilter { -not $PSBoundParameters.ContainsKey('AllowPrerelease') }

                $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $true -Backend 'PowerShellGet'
                $r.Status | Should -Be 'Error'
                $r.Error | Should -Match "can't find prerelease versions"
            }
        }

        It 'Explains what to do when PowerShellGet wants to install the NuGet provider' {
            InModuleScope ModuleManager {
                Mock Find-Module { throw 'Exception calling "ShouldContinue" with "2" argument(s): "... This version of PowerShellGet requires minimum version ''2.8.5.201'' of NuGet provider ..."' }
                $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PowerShellGet'
                $r.Status | Should -Be 'Error'
                $r.Error | Should -BeLike 'PowerShellGet needs the NuGet package provider. Install it with ''Install-PackageProvider -Name NuGet*'
            }
        }

        It 'Reports NotFound when the search returns nothing' {
            InModuleScope ModuleManager {
                Mock Find-PSResource { }
                (& $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PSResourceGet').Status | Should -Be 'NotFound'
            }
        }

        It 'Reports Unlisted when only the installed version can be found' {
            InModuleScope ModuleManager {
                # Unlisted packages are hidden from a search by name, but found by exact version.
                Mock Find-PSResource { }
                Mock Find-PSResource {
                    [pscustomobject]@{ Name = 'MMThing'; Version = [version]'1.1.0'; Prerelease = ''; PublishedDate = [datetime]'1900-01-01'; Dependencies = @() }
                } -ParameterFilter { $Version -eq '1.1.0' }
                $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PSResourceGet' -Installed @{ MMThing = '1.1.0' }
                $r.Status | Should -Be 'Unlisted'
                $r.Version | Should -BeNullOrEmpty
                $r.Error | Should -BeNullOrEmpty
                Should -Invoke Find-PSResource -Times 1 -Exactly -ParameterFilter { $Version -eq '1.1.0' -and $Repository -eq 'PSGallery' }
            }
        }

        It 'Reports NotFound when the installed version is not in the repository either' {
            InModuleScope ModuleManager {
                Mock Find-PSResource { throw "Package 'MMThing' could not be found" }
                $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PSResourceGet' -Installed @{ MMThing = '1.1.0' }
                $r.Status | Should -Be 'NotFound'
                Should -Invoke Find-PSResource -Times 2 -Exactly
            }
        }

        It "Doesn't look for the installed version when the search failed" {
            InModuleScope ModuleManager {
                Mock Find-PSResource { throw 'The remote server returned an error: (503)' }
                $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PSResourceGet' -Installed @{ MMThing = '1.1.0' }
                $r.Status | Should -Be 'Error'
                Should -Invoke Find-PSResource -Times 1 -Exactly
            }
        }
    }

    Context 'With PowerShellGet' {

        It 'Parses <Version> and each form of dependency' -ForEach @(
            @{ Version = '2.1.0-beta1'; Expected = '2.1.0-beta1'; Label = 'beta1' }
            @{ Version = '3'; Expected = '3.0'; Label = $null }
        ) {
            InModuleScope ModuleManager -Parameters $_ {
                Mock Find-Module {
                    [pscustomobject]@{
                        Name = 'MMThing'; Version = $Version; PublishedDate = $null
                        Dependencies = @(
                            @{ Name = 'MMExact'; RequiredVersion = '1.0.0' }
                            @{ Name = 'MMRange'; MinimumVersion = '1.0'; MaximumVersion = '2.0' }
                            @{ Name = 'MMMin'; MinimumVersion = '1.5' }
                            @{ Name = 'MMMax'; MaximumVersion = '4.0' }
                            @{ Name = 'MMAny' }
                        )
                    }
                }
                $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PowerShellGet'
                $r.Status | Should -Be 'Found'
                $r.Version | Should -Be $Expected
                $r.PrereleaseLabel | Should -Be $Label
                $r.Dependencies | Should -Be @('MMExact|[1.0.0]', 'MMRange|[1.0, 2.0]', 'MMMin|[1.5, )', 'MMMax|(, 4.0]', 'MMAny|')
            }
        }

        It 'Reports Unlisted when only the installed version can be found' {
            InModuleScope ModuleManager {
                Mock Find-Module { throw "No match was found for the specified search criteria and module name 'MMThing'." }
                Mock Find-Module {
                    [pscustomobject]@{ Name = 'MMThing'; Version = '1.1.0'; PublishedDate = [datetime]'1900-01-01'; Dependencies = @() }
                } -ParameterFilter { $RequiredVersion -eq '1.1.0' }
                $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PowerShellGet' -Installed @{ MMThing = '1.1.0' }
                $r.Status | Should -Be 'Unlisted'
                $r.Error | Should -BeNullOrEmpty
            }
        }

        It 'Runs Find-Module holding the lock, and releases it even when the search fails' {
            InModuleScope ModuleManager {
                $script:MMTestLock = [System.Threading.SemaphoreSlim]::new(1, 1)
                $script:MMTestHeld = @()
                Mock Find-Module { $script:MMTestHeld += $script:MMTestLock.CurrentCount; [pscustomobject]@{ Name = 'MMThing'; Version = '1.0'; PublishedDate = $null; Dependencies = @() } }
                $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PowerShellGet' -Lock $script:MMTestLock
                $r.Status | Should -Be 'Found'
                $script:MMTestHeld | Should -Be @(0)
                $script:MMTestLock.CurrentCount | Should -Be 1

                Mock Find-Module { throw 'The remote server returned an error: (503)' }
                $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PowerShellGet' -Lock $script:MMTestLock
                $r.Status | Should -Be 'Error'
                $script:MMTestLock.CurrentCount | Should -Be 1
            }
        }

        It "Doesn't take the lock with PSResourceGet" {
            InModuleScope ModuleManager {
                if (-not (Get-Command -Name Find-PSResource -ErrorAction Ignore)) { Set-ItResult -Skipped -Because 'PSResourceGet is not installed'; return }
                $script:MMTestLock = [System.Threading.SemaphoreSlim]::new(1, 1)
                $script:MMTestHeld = @()
                Mock Find-PSResource { $script:MMTestHeld += $script:MMTestLock.CurrentCount }
                $null = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PSResourceGet' -Lock $script:MMTestLock
                $script:MMTestHeld | Should -Be @(1)
            }
        }
    }

    Context 'With a NuGet v2 feed' {

        BeforeAll {
            InModuleScope ModuleManager {
                # Feed entries as Invoke-RestMethod returns them.
                $script:MMTestFeed = @'
<feed xmlns="http://www.w3.org/2005/Atom" xmlns:d="http://schemas.microsoft.com/ado/2007/08/dataservices" xmlns:m="http://schemas.microsoft.com/ado/2007/08/dataservices/metadata">
  <entry><m:properties>
    <d:Id>MMThing</d:Id><d:Version>2.0.0-beta1</d:Version>
    <d:Published m:type="Edm.DateTime">2025-06-01T10:30:00.123</d:Published>
    <d:Dependencies>MMCore:[1.5.0, ):|MMAny::|</d:Dependencies>
    <d:GUID>b06963f5-6381-4324-9743-7a831548a71a</d:GUID>
  </m:properties></entry>
  <entry><m:properties>
    <d:Id>MMOther</d:Id><d:Version>3</d:Version>
    <d:Published m:type="Edm.DateTime">2025-01-01T00:00:00</d:Published>
    <d:Dependencies></d:Dependencies>
    <d:GUID m:null="true" />
  </m:properties></entry>
</feed>
'@
            }
        }

        It 'Looks the whole batch up in one request' -ForEach @(
            @{ Prerelease = $false; Filter = 'IsLatestVersion and ' }
            @{ Prerelease = $true; Filter = 'IsAbsoluteLatestVersion and ' }
        ) {
            InModuleScope ModuleManager -Parameters $_ {
                Mock Invoke-RestMethod { ([xml]$script:MMTestFeed).feed.entry }
                Mock Find-Module { }
                $r = @(& $script:MMLookupScript -Names 'mmthing', 'MMOther', 'MMMissing' -Repository 'PSGallery' -Prerelease $Prerelease `
                        -Backend 'PowerShellGet' -ApiUrl 'https://feed.invalid/api/v2')
                $r.Count | Should -Be 3

                $r[0].Status | Should -Be 'Found'
                $r[0].RequestedName | Should -Be 'mmthing'
                $r[0].Name | Should -Be 'MMThing'
                $r[0].Version | Should -Be '2.0.0-beta1'
                $r[0].ModuleVersion | Should -Be ([version]'2.0.0')
                $r[0].PrereleaseLabel | Should -Be 'beta1'
                $r[0].PublishedDate | Should -Be ([datetime]'2025-06-01T10:30:00.123')
                $r[0].Dependencies | Should -Be @('MMCore|[1.5.0, )', 'MMAny|')
                $r[0].Prerelease | Should -Be $Prerelease
                $r[0].Guid | Should -Be 'b06963f5-6381-4324-9743-7a831548a71a'

                $r[1].Version | Should -Be '3.0'
                $r[1].Dependencies.Count | Should -Be 0
                $r[1].Guid | Should -BeNullOrEmpty
                $r[2].Guid | Should -BeNullOrEmpty
                $r[2].Status | Should -Be 'NotFound'
                $r[2].Error | Should -BeNullOrEmpty

                Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                    $q = [uri]::UnescapeDataString($Uri)
                    $q.StartsWith('https://feed.invalid/api/v2/Packages()?$filter=' + $Filter) -and
                    $q -match "\(Id eq 'mmthing' or Id eq 'MMOther' or Id eq 'MMMissing'\)" -and $q -match '\$select=[^&]*\bGUID\b'
                }
                Should -Invoke Find-Module -Times 0 -Exactly
            }
        }

        It 'Reports <Status> when the installed version <Answer>' -ForEach @(
            @{ Answer = 'is found by exact version'; Status = 'Unlisted'; Exact = $true }
            @{ Answer = 'is missing too (404)'; Status = 'NotFound'; Exact = $false }
        ) {
            InModuleScope ModuleManager -Parameters $_ {
                $script:MMTestExact = $Exact
                Mock Invoke-RestMethod { }
                Mock Invoke-RestMethod {
                    if (-not $script:MMTestExact) { throw 'The remote server returned an error: (404) Not Found.' }
                    [xml]'<entry xmlns="http://www.w3.org/2005/Atom"><id>x</id></entry>'
                } -ParameterFilter { $Uri -like '*Packages(Id=*' }
                $r = & $script:MMLookupScript -Names "MM'Thing" -Repository 'PSGallery' -Prerelease $false -Backend 'PowerShellGet' `
                    -ApiUrl 'https://feed.invalid/api/v2' -Installed @{ "MM'Thing" = '1.1.0' }
                $r.Status | Should -Be $Status
                $r.Error | Should -BeNullOrEmpty
                Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter { [uri]::UnescapeDataString($Uri) -eq "https://feed.invalid/api/v2/Packages(Id='MM''Thing',Version='1.1.0')" }
            }
        }

        It 'Finds which installed versions are unlisted, asking for them by exact (normalized) version' {
            InModuleScope ModuleManager {
                Mock Invoke-RestMethod { ([xml]$script:MMTestFeed).feed.entry }
                Mock Invoke-RestMethod {
                    ([xml]@'
<feed xmlns="http://www.w3.org/2005/Atom" xmlns:d="http://schemas.microsoft.com/ado/2007/08/dataservices" xmlns:m="http://schemas.microsoft.com/ado/2007/08/dataservices/metadata">
  <entry><m:properties><d:Id>MMThing</d:Id><d:NormalizedVersion>1.0.0</d:NormalizedVersion><d:Published m:type="Edm.DateTime">1900-01-01T00:00:00</d:Published></m:properties></entry>
  <entry><m:properties><d:Id>MMThing</d:Id><d:NormalizedVersion>2.0.0-beta1</d:NormalizedVersion><d:Published m:type="Edm.DateTime">2025-06-01T10:30:00</d:Published></m:properties></entry>
  <entry><m:properties><d:Id>MMOther</d:Id><d:NormalizedVersion>3.0.0</d:NormalizedVersion><d:Published m:type="Edm.DateTime">2025-01-01T00:00:00</d:Published></m:properties></entry>
</feed>
'@).feed.entry
                } -ParameterFilter { [uri]::UnescapeDataString($Uri) -match 'NormalizedVersion eq' }
                $r = @(& $script:MMLookupScript -Names 'MMThing', 'MMOther' -Repository 'PSGallery' -Prerelease $true -Backend 'PowerShellGet' `
                        -ApiUrl 'https://feed.invalid/api/v2' -InstalledVersions @{ MMThing = @('2.0.0-beta1', '1.0'); MMOther = @('3.0') })
                $r[0].Status | Should -Be 'Found'
                $r[0].UnlistedVersions | Should -Be @('1.0')      # as installed, not as the feed normalizes it
                $r[1].UnlistedVersions.Count | Should -Be 0       # checked: none unlisted
                ($null -ne $r[1].UnlistedVersions) | Should -BeTrue
                Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
                    $q = [uri]::UnescapeDataString($Uri)
                    $q -match [regex]::Escape("(Id eq 'MMThing' and NormalizedVersion eq '1.0.0')") -and
                    $q -match [regex]::Escape("(Id eq 'MMOther' and NormalizedVersion eq '3.0.0')")
                }
            }
        }

        It 'Asks about at most 20 versions per request, as the PowerShell Gallery refuses more' {
            InModuleScope ModuleManager {
                Mock Invoke-RestMethod { ([xml]$script:MMTestFeed).feed.entry }
                Mock Invoke-RestMethod { } -ParameterFilter { [uri]::UnescapeDataString($Uri) -match 'NormalizedVersion eq' }
                $versions = @(1..45 | ForEach-Object { "1.$_.0" })
                $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $true -Backend 'PowerShellGet' `
                    -ApiUrl 'https://feed.invalid/api/v2' -InstalledVersions @{ MMThing = $versions }
                $r.UnlistedVersions.Count | Should -Be 0
                Should -Invoke Invoke-RestMethod -Times 3 -Exactly -ParameterFilter { [uri]::UnescapeDataString($Uri) -match 'NormalizedVersion eq' }
                Should -Invoke Invoke-RestMethod -Times 0 -Exactly -ParameterFilter {
                    ([regex]::Matches([uri]::UnescapeDataString($Uri), 'NormalizedVersion eq')).Count -gt 20
                }
            }
        }

        It "Leaves unlisted versions unknown when that request fails, and the rest of the lookup isn't affected" {
            InModuleScope ModuleManager {
                Mock Invoke-RestMethod { ([xml]$script:MMTestFeed).feed.entry }
                Mock Invoke-RestMethod { throw 'The remote server returned an error: (414) Request-URI Too Long.' } -ParameterFilter { [uri]::UnescapeDataString($Uri) -match 'NormalizedVersion eq' }
                $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $true -Backend 'PowerShellGet' `
                    -ApiUrl 'https://feed.invalid/api/v2' -InstalledVersions @{ MMThing = @('1.0') }
                $r.Status | Should -Be 'Found'
                $r.Version | Should -Be '2.0.0-beta1'
                $r.UnlistedVersions | Should -Be $null
            }
        }

        It 'Reports Unlisted from the version check, without asking for the installed version again' {
            InModuleScope ModuleManager {
                Mock Invoke-RestMethod { }
                Mock Invoke-RestMethod {
                    ([xml]'<feed xmlns="http://www.w3.org/2005/Atom" xmlns:d="http://schemas.microsoft.com/ado/2007/08/dataservices" xmlns:m="http://schemas.microsoft.com/ado/2007/08/dataservices/metadata"><entry><m:properties><d:Id>MMThing</d:Id><d:NormalizedVersion>1.1.0</d:NormalizedVersion><d:Published m:type="Edm.DateTime">1900-01-01T00:00:00</d:Published></m:properties></entry></feed>').feed.entry
                } -ParameterFilter { [uri]::UnescapeDataString($Uri) -match 'NormalizedVersion eq' }
                $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PowerShellGet' `
                    -ApiUrl 'https://feed.invalid/api/v2' -Installed @{ MMThing = '1.1.0' } -InstalledVersions @{ MMThing = @('1.1.0') }
                $r.Status | Should -Be 'Unlisted'
                $r.UnlistedVersions | Should -Be @('1.1.0')
                Should -Invoke Invoke-RestMethod -Times 0 -Exactly -ParameterFilter { $Uri -like '*Packages(Id=*' }
            }
        }

        It 'Falls back to the package manager when the feed <Problem>' -ForEach @(
            @{ Problem = 'cannot be reached'; Response = { throw 'The remote name could not be resolved' } }
            @{ Problem = 'returns something else, such as a proxy''s web page'; Response = { '<html>Sign in</html>' } }
        ) {
            InModuleScope ModuleManager -Parameters $_ {
                Mock Invoke-RestMethod $Response
                Mock Find-Module { [pscustomobject]@{ Name = 'MMThing'; Version = '1.0.0'; PublishedDate = $null; Dependencies = @() } }
                $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PowerShellGet' -ApiUrl 'https://feed.invalid/api/v2'
                $r.Status | Should -Be 'Found'
                $r.Version | Should -Be '1.0.0'
                Should -Invoke Find-Module -Times 1 -Exactly
            }
        }
    }
}

Describe 'Start-MMGalleryLookup, Receive-MMGalleryLookup and Wait-MMGalleryLookup' {

    BeforeEach {
        InModuleScope ModuleManager { $script:MMGalleryCache = @{} }
    }

    It 'Returns cached results straight away, unless -Refresh is used' {
        InModuleScope ModuleManager {
            $cached = [pscustomobject]@{ RequestedName = 'MMAlpha'; Status = 'Found'; Version = '9.0'; CachedAt = [datetime]::UtcNow }
            $script:MMGalleryCache[(Get-MMCacheKey 'MMAlpha' 'PSGallery' $false)] = $cached
            $request = [pscustomobject]@{ Name = 'MMAlpha'; Repository = 'PSGallery'; Prerelease = $false }

            $job = Start-MMGalleryLookup -Request $request
            $job.Done | Should -Be 1
            $job.Tasks.Count | Should -Be 0
            $job.Results[0].Version | Should -Be '9.0'

            Mock Get-MMBackend { 'None' }
            $job = Start-MMGalleryLookup -Request $request -Refresh
            $job.Results[0].Status | Should -Be 'Error'
            $job.Results[0].Error | Should -Match 'Neither'
        }
    }

    It 'Ignores expired cache entries' {
        InModuleScope ModuleManager {
            $script:MMGalleryCache[(Get-MMCacheKey 'MMAlpha' 'PSGallery' $false)] = [pscustomobject]@{ Status = 'Found'; CachedAt = [datetime]::UtcNow.AddHours(-2) }
            Get-MMCachedResult ([pscustomobject]@{ Name = 'MMAlpha'; Repository = 'PSGallery'; Prerelease = $false }) | Should -BeNullOrEmpty
        }
    }

    It 'Ignores a cached result looked up when other versions were installed' {
        InModuleScope ModuleManager {
            $request = [pscustomobject]@{ Name = 'MMAlpha'; Repository = 'PSGallery'; Prerelease = $false; InstalledVersion = '2.0'; InstalledVersions = @('2.0', '1.0') }
            $script:MMGalleryCache[(Get-MMCacheKey 'MMAlpha' 'PSGallery' $false)] = [pscustomobject]@{
                Status = 'Found'; CachedAt = [datetime]::UtcNow; Installed = Get-MMInstalledKey $request
            }
            Get-MMCachedResult $request | Should -Not -BeNullOrEmpty
            # The same versions in another order, or case, are the same.
            Get-MMCachedResult ([pscustomobject]@{ Name = 'MMAlpha'; Repository = 'PSGallery'; Prerelease = $false; InstalledVersion = '2.0'; InstalledVersions = @('1.0', '2.0', '1.0') }) |
                Should -Not -BeNullOrEmpty
            # A version installed, or removed, since.
            Get-MMCachedResult ([pscustomobject]@{ Name = 'MMAlpha'; Repository = 'PSGallery'; Prerelease = $false; InstalledVersion = '3.0'; InstalledVersions = @('3.0', '2.0', '1.0') }) |
                Should -BeNullOrEmpty
            Get-MMCachedResult ([pscustomobject]@{ Name = 'MMAlpha'; Repository = 'PSGallery'; Prerelease = $false; InstalledVersion = '2.0'; InstalledVersions = @('2.0') }) |
                Should -BeNullOrEmpty
            # A result that doesn't say what was installed is used for any request.
            $script:MMGalleryCache[(Get-MMCacheKey 'MMAlpha' 'PSGallery' $false)] = [pscustomobject]@{ Status = 'Found'; CachedAt = [datetime]::UtcNow }
            Get-MMCachedResult ([pscustomobject]@{ Name = 'MMAlpha'; Repository = 'PSGallery'; Prerelease = $false; InstalledVersion = '3.0' }) | Should -Not -BeNullOrEmpty
        }
    }

    It 'Records on each result which versions were installed, and disposes the lock when done' {
        InModuleScope ModuleManager {
            $ps = [powershell]::Create()
            [void]$ps.AddScript({
                    [pscustomobject]@{
                        RequestedName = 'MMOne'; Name = 'MMOne'; Repository = 'PSGallery'; Prerelease = $false; Status = 'Found'
                        Version = '1.0'; ModuleVersion = [version]'1.0'; PrereleaseLabel = $null; PublishedDate = $null; Error = $null; Dependencies = @()
                    }
                })
            $pool = [runspacefactory]::CreateRunspacePool(1, 1); $pool.Open(); $ps.RunspacePool = $pool
            $lock = [System.Threading.SemaphoreSlim]::new(1, 1)
            $request = [pscustomobject]@{ Name = 'MMOne'; InstalledVersion = '1.0'; InstalledVersions = @('1.0', '0.9') }
            $task = [pscustomobject]@{ PowerShell = $ps; Handle = $ps.BeginInvoke(); Names = @('MMOne'); Repository = 'PSGallery'; Prerelease = $false; Collected = $false
                Installed = @{ MMOne = Get-MMInstalledKey $request } }
            $job = [pscustomobject]@{ Tasks = @($task); Results = [System.Collections.Generic.List[object]]::new(); Pool = $pool; Lock = $lock; Total = 1; Done = 0 }
            while (-not $task.Handle.IsCompleted) { Start-Sleep -Milliseconds 20 }

            (Receive-MMGalleryLookup -Job $job).Installed | Should -Be '1.0|0.9,1.0'
            $job.Pool | Should -BeNullOrEmpty
            $job.Lock | Should -BeNullOrEmpty
            { $lock.Wait(0) } | Should -Throw   # disposed
        }
    }

    It 'Looks modules up in parallel and collects every result' {
        # A repository that isn't registered fails at once, without going to the network.
        InModuleScope ModuleManager {
            Mock Write-Progress { }
            $requests = foreach ($n in 'MMOne', 'MMTwo', 'MMThree') { [pscustomobject]@{ Name = $n; Repository = 'MMNoSuchRepository'; Prerelease = $false } }
            $job = Start-MMGalleryLookup -Request $requests -ThrottleLimit 2 -BatchSize 2
            $job.Tasks.Count | Should -Be 2
            $job.Tasks[0].Installed['MMOne'] | Should -Be '|'
            $job.Lock | Should -Not -BeNullOrEmpty
            $results = @(Wait-MMGalleryLookup -Job $job)
            $results.Count | Should -Be 3
            @($results | ForEach-Object { $_.RequestedName } | Sort-Object) | Should -Be @('MMOne', 'MMThree', 'MMTwo')
            $results | ForEach-Object { $_.Status | Should -BeIn 'NotFound', 'Error' }
            $job.Pool | Should -BeNullOrEmpty
            Test-MMGalleryLookupComplete -Job $job | Should -BeTrue
        }
    }

    It 'Batches lookups by whether the repository is a v2 feed, and gives every batch the same lock' {
        InModuleScope ModuleManager {
            Mock Write-Progress { }
            Mock Get-MMRepositoryApi { 'https://feed.invalid/api/v2' } -ParameterFilter { $Name -eq 'MMFeed' }
            Mock Get-MMRepositoryApi { $null } -ParameterFilter { $Name -ne 'MMFeed' }
            $requests = @(
                foreach ($i in 1..35) { [pscustomobject]@{ Name = "MMFeed$i"; Repository = 'MMFeed'; Prerelease = $false } }
                foreach ($i in 1..7) { [pscustomobject]@{ Name = "MMShare$i"; Repository = 'MMNoSuchRepository'; Prerelease = $false } }
            )
            $job = Start-MMGalleryLookup -Request $requests -ThrottleLimit 4 -Refresh
            try {
                $job.Pool.GetMaxRunspaces() | Should -Be 4
                @($job.Tasks | ForEach-Object { "$($_.Repository) $($_.Names.Count)" }) |
                    Should -Be @('MMFeed 30', 'MMFeed 5', 'MMNoSuchRepository 6', 'MMNoSuchRepository 1')
                $arguments = @($job.Tasks | ForEach-Object { , $_.PowerShell.Commands.Commands[0].Parameters })
                $arguments[0][5].Value | Should -Be 'https://feed.invalid/api/v2'
                $arguments[2][5].Value | Should -BeNullOrEmpty
                $arguments[0][6].Value | Should -BeOfType [System.Threading.SemaphoreSlim]
                foreach ($a in $arguments) { [object]::ReferenceEquals($a[6].Value, $arguments[0][6].Value) | Should -BeTrue }
            }
            finally { $null = Wait-MMGalleryLookup -Job $job }
        }
    }

    It 'Passes each module''s installed version to the lookup' {
        InModuleScope ModuleManager {
            $requests = @(
                [pscustomobject]@{ Name = 'MMOne'; Repository = 'MMNoSuchRepository'; Prerelease = $false; InstalledVersion = '1.1.0' }
                [pscustomobject]@{ Name = 'MMTwo'; Repository = 'MMNoSuchRepository'; Prerelease = $false }
            )
            $job = Start-MMGalleryLookup -Request $requests
            try {
                $installed = $job.Tasks[0].PowerShell.Commands.Commands[0].Parameters[4].Value
                $installed['MMOne'] | Should -Be '1.1.0'
                $installed.ContainsKey('MMTwo') | Should -BeFalse
            }
            finally { $null = Wait-MMGalleryLookup -Job $job }
        }
    }

    It 'Reports every module in a batch as an error when the batch itself fails' {
        InModuleScope ModuleManager {
            $ps = [powershell]::Create()
            [void]$ps.AddScript({ throw 'runspace broke' })
            $task = [pscustomobject]@{ PowerShell = $ps; Handle = $ps.BeginInvoke(); Names = @('MMOne', 'MMTwo'); Repository = 'PSGallery'; Prerelease = $false; Collected = $false }
            $job = [pscustomobject]@{ Tasks = @($task); Results = [System.Collections.Generic.List[object]]::new(); Pool = $null; Total = 2; Done = 0 }
            while (-not $task.Handle.IsCompleted) { Start-Sleep -Milliseconds 20 }

            $results = @(Receive-MMGalleryLookup -Job $job)
            $results.Count | Should -Be 2
            $results | ForEach-Object { $_.Status | Should -Be 'Error'; $_.Error | Should -Match 'runspace broke' }
            $job.Done | Should -Be 2
            $script:MMGalleryCache.Count | Should -Be 0   # errors aren't cached
        }
    }

    It 'Converts dependency strings, and caches what it finds' {
        InModuleScope ModuleManager {
            $ps = [powershell]::Create()
            [void]$ps.AddScript({
                    [pscustomobject]@{
                        RequestedName = 'MMOne'; Name = 'MMOne'; Repository = 'PSGallery'; Prerelease = $false; Status = 'Found'
                        Version = '1.0'; ModuleVersion = [version]'1.0'; PrereleaseLabel = $null; PublishedDate = $null; Error = $null
                        Dependencies = @('MMCore|[1.0, )', 'MMAny', '')
                    }
                    $null
                })
            $task = [pscustomobject]@{ PowerShell = $ps; Handle = $ps.BeginInvoke(); Names = @('MMOne'); Repository = 'PSGallery'; Prerelease = $false; Collected = $false }
            $job = [pscustomobject]@{ Tasks = @($task); Results = [System.Collections.Generic.List[object]]::new(); Pool = $null; Total = 1; Done = 0 }
            while (-not $task.Handle.IsCompleted) { Start-Sleep -Milliseconds 20 }

            $r = Receive-MMGalleryLookup -Job $job
            @($r.Dependencies | ForEach-Object { "$($_.Name)|$($_.VersionRange)" }) | Should -Be @('MMCore|[1.0, )', 'MMAny|')
            $script:MMGalleryCache[(Get-MMCacheKey 'MMOne' 'PSGallery' $false)] | Should -Not -BeNullOrEmpty
            @(Receive-MMGalleryLookup -Job $job).Count | Should -Be 0   # already collected
        }
    }

    It 'Stops lookups that are still running' {
        InModuleScope ModuleManager {
            $pool = [runspacefactory]::CreateRunspacePool(1, 1)
            $pool.Open()
            $ps = [powershell]::Create()
            $ps.RunspacePool = $pool
            [void]$ps.AddScript({ Start-Sleep -Seconds 30 })
            $task = [pscustomobject]@{ PowerShell = $ps; Handle = $ps.BeginInvoke(); Collected = $false }
            $job = [pscustomobject]@{ Tasks = @($task); Pool = $pool }

            Stop-MMGalleryLookup -Job $job
            $task.Collected | Should -BeTrue
            $job.Pool | Should -BeNullOrEmpty
            { Stop-MMGalleryLookup -Job $null } | Should -Not -Throw
        }
    }
}

Describe 'Package manager detection' {

    AfterEach {
        InModuleScope ModuleManager { $script:MMBackend = $null; $script:MMRepositoryApi = @{} }
    }

    It 'Finds the v2 API address of <Repository> with <Backend>' -ForEach @(
        @{ Backend = 'PSResourceGet'; Repository = 'PSGallery'; Expected = 'https://www.powershellgallery.com/api/v2' }
        @{ Backend = 'PSResourceGet'; Repository = 'V3Feed'; Expected = $null }
        @{ Backend = 'PSResourceGet'; Repository = 'Private'; Expected = $null }
        @{ Backend = 'PSResourceGet'; Repository = 'Missing'; Expected = $null }
        @{ Backend = 'PowerShellGet'; Repository = 'PSGallery'; Expected = 'https://www.powershellgallery.com/api/v2' }
        @{ Backend = 'PowerShellGet'; Repository = 'Share'; Expected = $null }
        @{ Backend = 'None'; Repository = 'PSGallery'; Expected = $null }
    ) {
        InModuleScope ModuleManager -Parameters $_ {
            $script:MMRepositoryApi = @{}
            $hasPSResourceGet = [bool](Get-Command -Name Get-PSResourceRepository -ErrorAction Ignore)
            if ($Backend -eq 'PSResourceGet' -and -not $hasPSResourceGet) { Set-ItResult -Skipped -Because 'PSResourceGet is not installed'; return }
            Mock Get-MMBackend { $Backend }
            if ($hasPSResourceGet) {
                Mock Get-PSResourceRepository {
                    switch ($Name) {
                        'PSGallery' { [pscustomobject]@{ Name = 'PSGallery'; Uri = [uri]'https://www.powershellgallery.com/api/v2/'; ApiVersion = 'V2'; CredentialInfo = $null } }
                        'V3Feed' { [pscustomobject]@{ Name = 'V3Feed'; Uri = [uri]'https://api.nuget.org/v3/index.json'; ApiVersion = 'V3'; CredentialInfo = $null } }
                        'Private' { [pscustomobject]@{ Name = 'Private'; Uri = [uri]'https://feed.invalid/api/v2'; ApiVersion = 'V2'; CredentialInfo = [pscustomobject]@{ VaultName = 'Vault' } } }
                        default { throw "Unable to find repository '$Name'." }
                    }
                }
            }
            Mock Get-PSRepository {
                switch ($Name) {
                    'PSGallery' { [pscustomobject]@{ Name = 'PSGallery'; SourceLocation = 'https://www.powershellgallery.com/api/v2' } }
                    'Share' { [pscustomobject]@{ Name = 'Share'; SourceLocation = '\\server\modules' } }
                }
            }
            Get-MMRepositoryApi -Name $Repository | Should -Be $Expected
            Get-MMRepositoryApi -Name $Repository | Should -Be $Expected
            if ($hasPSResourceGet) { Should -Invoke Get-PSResourceRepository -Times ([int]($Backend -eq 'PSResourceGet')) -Exactly }   # then cached
            Should -Invoke Get-PSRepository -Times ([int]($Backend -eq 'PowerShellGet')) -Exactly
        }
    }

    It 'Picks <Expected> when <Available> is available' -ForEach @(
        @{ Available = 'Find-PSResource'; Expected = 'PSResourceGet' }
        @{ Available = 'Find-Module'; Expected = 'PowerShellGet' }
        @{ Available = 'nothing'; Expected = 'None' }
    ) {
        InModuleScope ModuleManager -Parameters $_ {
            $script:MMBackend = $null
            Mock Get-Command { if ($Name -eq $Available) { [pscustomobject]@{ Name = $Name } } }
            Get-MMBackend | Should -Be $Expected
            Get-MMBackend | Should -Be $Expected
            Should -Invoke Get-Command -ParameterFilter { $Name -eq 'Find-PSResource' } -Times 1 -Exactly   # then cached
        }
    }

    It 'Lists registered repositories with <Backend>' -ForEach @(
        @{ Backend = 'PSResourceGet' }
        @{ Backend = 'PowerShellGet' }
        @{ Backend = 'None' }
    ) {
        InModuleScope ModuleManager -Parameters $_ {
            Mock Get-MMBackend { $Backend }
            Mock Get-PSResourceRepository { [pscustomobject]@{ Name = 'PSGallery'; Trusted = $false }, [pscustomobject]@{ Name = 'Internal'; Trusted = $true } }
            Mock Get-PSRepository { [pscustomobject]@{ Name = 'PSGallery'; InstallationPolicy = 'Untrusted' }, [pscustomobject]@{ Name = 'Internal'; InstallationPolicy = 'Trusted' } }
            $expected = @('PSGallery', 'Internal')
            if ($Backend -eq 'None') { $expected = @() }
            @(Get-MMRegisteredRepository) | Should -Be $expected
            @(Get-MMUntrustedRepository -Name 'PSGallery', 'Internal', '', 'PSGallery') | Should -Be @($expected | Select-Object -First 1)
        }
    }

    It "Counts a repository as untrusted when either package manager doesn't trust it" {
        if (-not (Get-Command -Name Get-PSResourceRepository -ErrorAction Ignore)) { Set-ItResult -Skipped -Because 'PSResourceGet is not installed'; return }
        InModuleScope ModuleManager {
            Mock Get-MMBackend { 'PSResourceGet' }
            # Updates use whichever package manager installed the module, and each has its own trust settings.
            Mock Get-PSResourceRepository { [pscustomobject]@{ Name = 'PSGallery'; Trusted = $true }, [pscustomobject]@{ Name = 'Internal'; Trusted = $false } }
            Mock Get-PSRepository { [pscustomobject]@{ Name = 'PSGallery'; InstallationPolicy = 'Untrusted' }, [pscustomobject]@{ Name = 'Other'; InstallationPolicy = 'Untrusted' } }
            @(Get-MMUntrustedRepository -Name 'PSGallery', 'Internal') | Should -Be @('Internal', 'PSGallery')
            # One it can't check doesn't stop it checking the other.
            Mock Get-PSResourceRepository { throw 'repository store is corrupt' }
            @(Get-MMUntrustedRepository -Name 'PSGallery', 'Internal') | Should -Be @('PSGallery')
        }
    }

    It 'Notices repositories registered, changed or fixed during the session' {
        if (-not (Get-Command -Name Get-PSResourceRepository -ErrorAction Ignore)) { Set-ItResult -Skipped -Because 'PSResourceGet is not installed'; return }
        InModuleScope ModuleManager {
            Mock Get-MMBackend { 'PSResourceGet' }
            $module = [pscustomobject]@{ Name = 'MMOne'; Repository = 'Internal'; Prerelease = $null }
            Mock Get-PSResourceRepository { if ($Name) { throw 'Not registered' }; [pscustomobject]@{ Name = 'PSGallery' } }
            (New-MMLookupRequest -ModuleInfo $module).Repository | Should -Be 'PSGallery'
            Get-MMRepositoryApi -Name 'Internal' | Should -BeNullOrEmpty

            # Now it's registered.
            Mock Get-PSResourceRepository { [pscustomobject]@{ Name = 'Internal'; Uri = [uri]'https://one.invalid/api/v2'; ApiVersion = 'V2'; CredentialInfo = $null } }
            (New-MMLookupRequest -ModuleInfo $module).Repository | Should -Be 'Internal'
            Get-MMRepositoryApi -Name 'Internal' | Should -Be 'https://one.invalid/api/v2'

            # A new address is used from the next lookup.
            Mock Get-PSResourceRepository { [pscustomobject]@{ Name = 'Internal'; Uri = [uri]'https://two.invalid/api/v2'; ApiVersion = 'V2'; CredentialInfo = $null } }
            $null = New-MMLookupRequest -ModuleInfo $module
            Get-MMRepositoryApi -Name 'Internal' | Should -Be 'https://two.invalid/api/v2'
        }
    }

    It 'Copes when repositories cannot be listed' {
        InModuleScope ModuleManager {
            Mock Get-MMBackend { 'PSResourceGet' }
            Mock Get-PSResourceRepository { throw 'repository store is corrupt' }
            Mock Get-PSRepository { throw 'repository store is corrupt' }
            @(Get-MMRegisteredRepository).Count | Should -Be 0
            @(Get-MMUntrustedRepository -Name 'PSGallery').Count | Should -Be 0
            @(Get-MMUntrustedRepository -Name @()).Count | Should -Be 0
        }
    }

    It 'Uses the repository each module came from, if it is registered' {
        InModuleScope ModuleManager {
            Mock Get-MMRegisteredRepository { 'PSGallery', 'Internal' }
            $modules = @(
                [pscustomobject]@{ Name = 'MMOne'; Repository = 'Internal'; Prerelease = $null; Version = '1.0.0' }
                [pscustomobject]@{ Name = 'MMTwo'; Repository = 'Gone'; Prerelease = 'beta'; Version = '2.0.0-beta' }
                [pscustomobject]@{ Name = 'MMThree'; Repository = $null; Prerelease = $null }
            )
            $r = @(New-MMLookupRequest -ModuleInfo $modules)
            @($r | ForEach-Object { "$($_.Name) $($_.Repository) $($_.Prerelease) $($_.InstalledVersion)" }) |
                Should -Be @('MMOne Internal False 1.0.0', 'MMTwo PSGallery True 2.0.0-beta', 'MMThree PSGallery False ')
            (New-MMLookupRequest -ModuleInfo $modules[0] -Repository 'Other' -IncludePrerelease).Repository | Should -Be 'Other'
        }
    }
}

Describe 'Invoke-MMInstall' {

    It 'Installs with PSResourceGet' {
        InModuleScope ModuleManager {
            Mock Get-MMBackend { 'PSResourceGet' }
            Mock Install-PSResource { }
            Invoke-MMInstall -Name 'MMOne' -Version '2.0.0-beta1' -Prerelease $true -Repository 'PSGallery' -Scope CurrentUser -TrustRepository
            Should -Invoke Install-PSResource -Times 1 -ParameterFilter {
                $Name -eq 'MMOne' -and $Version -eq '[2.0.0-beta1]' -and $Prerelease -and $TrustRepository -and $Scope -eq 'CurrentUser'
            }
        }
    }

    It 'Installs with PowerShellGet' {
        InModuleScope ModuleManager {
            Mock Get-MMBackend { 'PowerShellGet' }
            Mock Install-Module { }
            Invoke-MMInstall -Name 'MMOne' -Version '2.0.0' -Prerelease $true -Repository 'PSGallery' -Scope AllUsers -TrustRepository
            Should -Invoke Install-Module -Times 1 -ParameterFilter {
                $Name -eq 'MMOne' -and $RequiredVersion -eq '2.0.0' -and $AllowPrerelease -and $Force -and $Scope -eq 'AllUsers'
            }
        }
    }

    It 'Installs with PowerShellGet 1.x, which has no -AllowClobber or -AllowPrerelease' {
        InModuleScope ModuleManager {
            Mock Get-MMBackend { 'PowerShellGet' }
            Mock Get-Command { [pscustomobject]@{ Parameters = @{ Name = $null; RequiredVersion = $null } } } -ParameterFilter { $Name -eq 'PowerShellGet\Install-Module' }
            Mock Get-Command { } -ParameterFilter { $Name -eq 'Microsoft.PowerShell.PSResourceGet\Install-PSResource' }    # as in Windows PowerShell
            Mock Install-Module { }
            Invoke-MMInstall -Name 'MMOne' -Version '2.0.0' -Repository 'PSGallery' -Scope CurrentUser
            Should -Invoke Install-Module -Times 1 -Exactly -ParameterFilter {
                -not $PSBoundParameters.ContainsKey('AllowClobber') -and -not $PSBoundParameters.ContainsKey('AllowPrerelease')
            }
            { Invoke-MMInstall -Name 'MMOne' -Version '2.0.0-beta1' -Prerelease $true -Repository 'PSGallery' -Scope CurrentUser } |
                Should -Throw "*can't install prerelease versions*"
        }
    }

    It 'Fails clearly with no package manager' {
        InModuleScope ModuleManager {
            Mock Get-MMBackend { 'None' }
            { Invoke-MMInstall -Name 'MMOne' -Version '1.0' -Repository 'PSGallery' -Scope CurrentUser } | Should -Throw '*Neither*'
        }
    }
}

Describe 'Test-MMIsAdmin' {

    It 'Returns a boolean on <Platform>' -ForEach @(@{ Platform = 'this platform'; Windows = $null }, @{ Platform = 'a non-Windows platform'; Windows = $false }) {
        InModuleScope ModuleManager -Parameters $_ {
            $saved = $script:MMIsWindows
            try {
                if ($null -ne $Windows) { $script:MMIsWindows = $Windows }
                Test-MMIsAdmin | Should -BeOfType [bool]
            }
            finally { $script:MMIsWindows = $saved }
        }
    }
}

Describe 'The repository lookup script, inside a version range' {

    It 'With PSResourceGet, returns the newest version in the range, and the newest of all' {
        InModuleScope ModuleManager {
            Mock Find-PSResource {
                foreach ($v in '1.0.0', '1.4.0', '2.1.0') {
                    [pscustomobject]@{ Name = 'MMThing'; Version = [version]$v; Prerelease = ''; PublishedDate = [datetime]'2025-01-01'; Dependencies = @(); ReleaseNotes = "Notes $v" }
                }
            }
            $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PSResourceGet' -LookupRange '[1.*]'
            $r.Status | Should -Be 'Found'
            $r.Version | Should -Be '1.4.0'
            $r.NewestVersion | Should -Be '2.1.0'
            $r.VersionRange | Should -Be '[1.*]'
            $r.ReleaseNotes | Should -Be 'Notes 1.4.0'
            Should -Invoke Find-PSResource -Times 1 -Exactly -ParameterFilter { $Version -eq '*' }
        }
    }

    It 'Returns no version when none is in the range, with the newest it holds back' {
        InModuleScope ModuleManager {
            Mock Find-PSResource { [pscustomobject]@{ Name = 'MMThing'; Version = [version]'3.0.0'; Prerelease = ''; PublishedDate = $null; Dependencies = @() } }
            $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PSResourceGet' -LookupRange '[1.*]'
            $r.Status | Should -Be 'Found'
            $r.Version | Should -BeNullOrEmpty
            $r.NewestVersion | Should -Be '3.0.0'
        }
    }

    It 'From a NuGet v2 feed, lists every version, skips unlisted ones, and fetches the one picked' {
        InModuleScope ModuleManager {
            $script:MMTestVersions = @'
<feed xmlns="http://www.w3.org/2005/Atom" xmlns:d="http://schemas.microsoft.com/ado/2007/08/dataservices" xmlns:m="http://schemas.microsoft.com/ado/2007/08/dataservices/metadata">
  <entry><m:properties><d:Id>MMThing</d:Id><d:Version>1.2.0</d:Version><d:Published m:type="Edm.DateTime">2025-01-01T00:00:00</d:Published></m:properties></entry>
  <entry><m:properties><d:Id>MMThing</d:Id><d:Version>1.9.0</d:Version><d:Published m:type="Edm.DateTime">1900-01-01T00:00:00</d:Published></m:properties></entry>
  <entry><m:properties><d:Id>MMThing</d:Id><d:Version>2.0.0</d:Version><d:Published m:type="Edm.DateTime">2025-03-01T00:00:00</d:Published></m:properties></entry>
</feed>
'@
            Mock Invoke-RestMethod { }
            Mock Invoke-RestMethod { ([xml]$script:MMTestVersions).feed.entry } -ParameterFilter { $Uri -like '*FindPackagesById*' }
            Mock Invoke-RestMethod {
                [xml]@'
<entry xmlns="http://www.w3.org/2005/Atom" xmlns:d="http://schemas.microsoft.com/ado/2007/08/dataservices" xmlns:m="http://schemas.microsoft.com/ado/2007/08/dataservices/metadata"><m:properties>
  <d:Id>MMThing</d:Id><d:Version>1.2.0</d:Version><d:Published m:type="Edm.DateTime">2025-01-01T00:00:00</d:Published>
  <d:Dependencies></d:Dependencies><d:GUID m:null="true" /><d:ReleaseNotes>  Fixed things  </d:ReleaseNotes>
</m:properties></entry>
'@
            } -ParameterFilter { $Uri -like '*Packages(Id=*' }
            Mock Find-Module { }
            $r = & $script:MMLookupScript -Names 'MMThing' -Repository 'PSGallery' -Prerelease $false -Backend 'PowerShellGet' -ApiUrl 'https://feed.invalid/api/v2' -LookupRange '[1.*]'
            $r.Version | Should -Be '1.2.0'
            $r.NewestVersion | Should -Be '2.0.0'
            $r.ReleaseNotes | Should -Be 'Fixed things'
            Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter { [uri]::UnescapeDataString($Uri) -like "*/Packages(Id='MMThing',Version='1.2.0')*" }
            Should -Invoke Find-Module -Times 0 -Exactly
        }
    }
}
