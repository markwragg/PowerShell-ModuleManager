BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'Set-ManagedModuleHold, Get-ManagedModuleHold and Remove-ManagedModuleHold' {

    BeforeEach {
        Reset-FakeModules
        Set-FakeGalleryCache
    }

    It 'Saves a hold, with its version and reason, and lists it' {
        Set-ManagedModuleHold MMAlpha -Version 1.* -Reason 'Needs 1.x'
        $h = @(Get-ManagedModuleHold)
        $h | Should -HaveCount 1
        $h[0].Name | Should -Be 'MMAlpha'
        $h[0].Version | Should -Be '1.*'
        $h[0].VersionRange | Should -Be '[1.*]'
        $h[0].Reason | Should -Be 'Needs 1.x'
        $h[0].Created | Should -BeOfType [datetime]
        Test-Path $env:MODULEMANAGER_SETTINGS_PATH | Should -BeTrue
        $saved = Get-Content $env:MODULEMANAGER_SETTINGS_PATH -Raw | ConvertFrom-Json
        $saved.Holds[0].Name | Should -Be 'MMAlpha'
        # Dates as ISO 8601 text in either edition.
        [string]$saved.Holds[0].Created | Should -Match '^\d{4}-\d\d-\d\dT|^\d\d?/'
    }

    It 'Replaces a hold on the same name, and removes holds by name or pattern' {
        Set-ManagedModuleHold MMAlpha -Version 1.*
        Set-ManagedModuleHold MMAlpha -Version 1.1.0
        Set-ManagedModuleHold MMBeta, MMGamma
        @(Get-ManagedModuleHold) | Should -HaveCount 3
        (Get-ManagedModuleHold MMAlpha).Version | Should -Be '1.1.0'
        (Get-ManagedModuleHold MMBeta).Version | Should -BeNullOrEmpty

        Remove-ManagedModuleHold MMAlpha
        @(Get-ManagedModuleHold).Name | Should -Be @('MMBeta', 'MMGamma')
        Get-ManagedModuleHold MMG* | Remove-ManagedModuleHold
        @(Get-ManagedModuleHold).Name | Should -Be @('MMBeta')
        Remove-ManagedModuleHold *
        @(Get-ManagedModuleHold) | Should -HaveCount 0
    }

    It 'Says when there is no hold to remove' {
        $errors = @()
        Remove-ManagedModuleHold MMNope -ErrorAction SilentlyContinue -ErrorVariable errors
        $errors[0].FullyQualifiedErrorId | Should -BeLike 'ModuleManager.NotFound*'
    }

    It 'Lists a hold on a pattern for a name it covers' {
        Set-ManagedModuleHold 'MMA*'
        (Get-ManagedModuleHold MMAlpha).Name | Should -Be 'MMA*'
    }

    It 'Refuses a version that is not a version, wildcard version or range, and saves nothing' {
        { Set-ManagedModuleHold MMAlpha -Version 'latest' -ErrorAction Stop } | Should -Throw '*isn''t a version*'
        Test-Path $env:MODULEMANAGER_SETTINGS_PATH | Should -BeFalse
    }

    It 'Saves nothing with -WhatIf' {
        Set-ManagedModuleHold MMAlpha -WhatIf
        Test-Path $env:MODULEMANAGER_SETTINGS_PATH | Should -BeFalse
    }

    It 'Treats an unreadable settings file as no holds, with a warning' {
        $null = New-Item -ItemType Directory -Path (Split-Path $env:MODULEMANAGER_SETTINGS_PATH) -Force
        Set-Content -LiteralPath $env:MODULEMANAGER_SETTINGS_PATH -Value '{ not json'
        $warnings = @()
        @(Get-ManagedModuleHold -WarningVariable warnings -WarningAction SilentlyContinue) | Should -HaveCount 0
        $warnings[0] | Should -BeLike '*Could not read*'
    }
}

Describe 'Held modules in Get-ManagedModuleUpdate and Update-ManagedModule' {

    BeforeEach {
        Reset-FakeModules
        Set-FakeGalleryCache
    }

    It 'Reports a module held with no version as Held, with the version it is kept from' {
        Set-ManagedModuleHold MMAlpha -Reason 'Testing'
        $u = Get-ManagedModuleUpdate MMAlpha
        $u.Status | Should -Be 'Held'
        $u.LatestVersion | Should -Be '2.0.0'
        $u.Hold | Should -Be '(all)'
        $u.HoldReason | Should -Be 'Testing'
        @(Get-ManagedModuleUpdate MMAlpha -Outdated) | Should -HaveCount 0
        (Get-ManagedModuleUpdate MMAlpha -IgnoreHold).Status | Should -Be 'UpdateAvailable'
    }

    It 'Holds every module a pattern covers' {
        Set-ManagedModuleHold 'MMA*'
        (Get-ManagedModuleUpdate MMAlpha).Status | Should -Be 'Held'
    }

    It 'Looks a module held at some versions up in that range, and updates it within it' {
        Set-ManagedModuleHold MMDependent -Version 1.*
        InModuleScope ModuleManager {
            # The newest 1.x is 1.5.0; the newest of all is 2.0.0.
            $now = [datetime]::UtcNow
            $script:MMGalleryCache[(Get-MMCacheKey 'MMDependent' 'PSGallery' $false '[1.*]')] = [pscustomobject]@{
                RequestedName = 'MMDependent'; Name = 'MMDependent'; Repository = 'PSGallery'; Prerelease = $false; Status = 'Found'
                Version = '1.5.0'; ModuleVersion = [version]'1.5.0'; PrereleaseLabel = $null; PublishedDate = $now; Error = $null
                CachedAt = $now; VersionRange = '[1.*]'; NewestVersion = '2.0.0'; ReleaseNotes = 'Fixes'
            }
        }
        $u = Get-ManagedModuleUpdate MMDependent
        $u.Status | Should -Be 'UpdateAvailable'
        $u.LatestVersion | Should -Be '1.5.0'
        $u.NewestVersion | Should -Be '2.0.0'
        $u.UpdateType | Should -Be 'Minor'
        $u.Hold | Should -Be '1.*'
        $u.ReleaseNotes | Should -Be 'Fixes'

        InModuleScope ModuleManager { Mock Invoke-MMInstall { } }
        Update-ManagedModule MMDependent -Confirm:$false
        InModuleScope ModuleManager { Should -Invoke Invoke-MMInstall -Times 1 -Exactly -ParameterFilter { $Name -eq 'MMDependent' -and $Version -eq '1.5.0' } }
    }

    It 'Reports Held when there is nothing newer in the range, and leaves out the details of another version' {
        Set-ManagedModuleHold MMDependent -Version 1.0.0
        InModuleScope ModuleManager {
            $now = [datetime]::UtcNow
            $script:MMGalleryCache[(Get-MMCacheKey 'MMDependent' 'PSGallery' $false '[1.0.0]')] = [pscustomobject]@{
                RequestedName = 'MMDependent'; Name = 'MMDependent'; Repository = 'PSGallery'; Prerelease = $false; Status = 'Found'
                Version = '1.0.0'; ModuleVersion = [version]'1.0.0'; PrereleaseLabel = $null; PublishedDate = $now; Error = $null
                CachedAt = $now; VersionRange = '[1.0.0]'; NewestVersion = '2.0.0'; ReleaseNotes = 'Notes for 1.0.0'
            }
        }
        $u = Get-ManagedModuleUpdate MMDependent
        $u.Status | Should -Be 'Held'
        $u.LatestVersion | Should -Be '2.0.0'
        $u.ReleaseNotes | Should -BeNullOrEmpty
    }

    It 'Skips a held module when updating, saying why, unless -IgnoreHold is used' {
        Set-ManagedModuleHold MMAlpha -Reason 'Testing'
        InModuleScope ModuleManager { Mock Invoke-MMInstall { } }
        $verbose = @(Update-ManagedModule MMAlpha -Confirm:$false -Verbose 4>&1 | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] } | ForEach-Object Message)
        $verbose | Should -Contain 'MMAlpha 2.0.0-beta1 is held at (all) (Testing), so it isn''t updated to 2.0.0; skipping. Use -IgnoreHold to update it anyway.'
        InModuleScope ModuleManager { Should -Invoke Invoke-MMInstall -Times 0 -Exactly }

        Update-ManagedModule MMAlpha -IgnoreHold -Confirm:$false
        InModuleScope ModuleManager { Should -Invoke Invoke-MMInstall -Times 1 -Exactly -ParameterFilter { $Name -eq 'MMAlpha' } }
    }
}

Describe 'Holds in a settings file that cannot all be read' {

    BeforeEach {
        $null = New-Item -ItemType Directory -Path (Split-Path $env:MODULEMANAGER_SETTINGS_PATH) -Force
        InModuleScope ModuleManager { $script:MMSettingsWarning = $null }
    }

    AfterEach { Remove-Item -LiteralPath $env:MODULEMANAGER_SETTINGS_PATH -Force -ErrorAction Ignore }

    It 'Leaves <Case> as it is rather than saving over it' -ForEach @(
        @{ Case = 'a file that is not JSON'; Text = '{ "Holds": [ { "Name": "MMAlpha" }' }
        @{ Case = 'a hold with a bad version'; Text = '{ "Holds": [ { "Name": "MMAlpha", "Version": "latest" } ] }' }
    ) {
        [IO.File]::WriteAllText($env:MODULEMANAGER_SETTINGS_PATH, $Text)
        { Set-ManagedModuleHold MMBeta } | Should -Throw '*nothing was changed*'
        { Remove-ManagedModuleHold MMAlpha } | Should -Throw '*nothing was changed*'
        [IO.File]::ReadAllText($env:MODULEMANAGER_SETTINGS_PATH) | Should -Be $Text
    }

    It 'Leaves out only the hold it cannot read, with a warning' {
        Set-Content -LiteralPath $env:MODULEMANAGER_SETTINGS_PATH -Value '{ "Holds": [ { "Name": "A", "Version": "1.*" }, { "Name": "B", "Version": "latest" }, { "Name": "C" } ] }'
        $holds = @(Get-ManagedModuleHold -WarningVariable warnings -WarningAction SilentlyContinue)
        $holds.Name | Should -Be @('A', 'C')
        "$($warnings[0])" | Should -BeLike "*B ('latest' isn't a version*"
    }
}
