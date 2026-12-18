BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'Names that match nothing installed' {

    BeforeEach {
        Reset-FakeModules
        Set-FakeGalleryCache
    }

    It '<Command> reports a name that is not installed, and still outputs the rest' -ForEach @(
        @{ Command = 'Get-ManagedModule' }
        @{ Command = 'Get-ManagedModuleLocation' }
        @{ Command = 'Get-ManagedModuleUpdate' }
        @{ Command = 'Test-ManagedModule' }
        @{ Command = 'Export-ManagedModule' }
    ) {
        $errors = @()
        $out = @(& $Command -Name 'MMGamma', 'MMNope' -ErrorAction SilentlyContinue -ErrorVariable errors)
        $own = @($errors | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] -and $_.FullyQualifiedErrorId -like 'ModuleManager.NotFound*' })
        $own | Should -HaveCount 1
        $own[0].Exception.Message | Should -Be "No installed module named 'MMNope' was found."
        if ($Command -ne 'Test-ManagedModule') { @($out | Where-Object Name -EQ 'MMGamma').Count | Should -BeGreaterThan 0 }
    }

    It 'Says nothing about a wildcard pattern that matches nothing' {
        $errors = @()
        $null = Get-ManagedModule 'MMNope*' -ErrorVariable errors
        $errors | Should -BeNullOrEmpty
    }

    It 'Says why when a module is only left out by -Scope' {
        # The fake module folder is CurrentUser on Windows, and Other elsewhere.
        $scope = (Get-ManagedModule MMBeta).Scope
        $errors = @()
        $null = Get-ManagedModule MMBeta -Scope AllUsers -ErrorAction SilentlyContinue -ErrorVariable errors
        $errors[0].Exception.Message | Should -Be "No installed module named 'MMBeta' was found: it's installed for $scope, not AllUsers."
    }

    It 'Update-ManagedModule reports a mistyped name, rather than doing nothing' {
        InModuleScope ModuleManager { Mock Invoke-MMInstall { } }
        $errors = @()
        Update-ManagedModule MMAlpah -Confirm:$false -ErrorAction SilentlyContinue -ErrorVariable errors
        @($errors | Where-Object { $_.FullyQualifiedErrorId -like 'ModuleManager.NotFound*' }) | Should -HaveCount 1
        InModuleScope ModuleManager { Should -Invoke Invoke-MMInstall -Times 0 -Exactly }
    }

    It 'Does not report a name that -Exclude leaves out' {
        $errors = @()
        $null = Get-ManagedModule MMAlpha, MMGamma -Exclude MMAlpha -ErrorVariable errors
        $errors | Should -BeNullOrEmpty
    }
}

Describe '-Exclude' {

    BeforeEach {
        Reset-FakeModules
        Set-FakeGalleryCache
    }

    It '<Command> leaves out the excluded modules' -ForEach @(
        @{ Command = 'Get-ManagedModule' }
        @{ Command = 'Get-ManagedModuleLocation' }
        @{ Command = 'Get-ManagedModuleUpdate' }
        @{ Command = 'Export-ManagedModule' }
    ) {
        $names = @(& $Command -Exclude 'MMA*', 'MMGamma' | ForEach-Object Name | Select-Object -Unique)
        $names | Should -Not -Contain 'MMAlpha'
        $names | Should -Not -Contain 'MMGamma'
        $names | Should -Contain 'MMDependent'
    }

    It 'Update-ManagedModule leaves out the excluded modules' {
        InModuleScope ModuleManager { Mock Invoke-MMInstall { } }
        Update-ManagedModule * -Exclude MMAlpha -Confirm:$false
        InModuleScope ModuleManager { Should -Invoke Invoke-MMInstall -Times 0 -Exactly -ParameterFilter { $Name -eq 'MMAlpha' } }
    }

    It 'Uninstall-ManagedModule leaves out the excluded modules, by name and with -OldVersions' {
        Uninstall-ManagedModule 'MM*' -Exclude 'MMAlpha', 'MMBeta', 'MMDependent' -Force -Confirm:$false
        (Get-ManagedModule).Name | Should -Be @('MMAlpha', 'MMBeta', 'MMDependent')

        Reset-FakeModules
        Uninstall-ManagedModule -OldVersions -Exclude MMAlpha -Confirm:$false
        (Get-ManagedModule MMAlpha).VersionCount | Should -Be 4
    }

    It 'Move-ManagedModule leaves out the excluded modules' {
        # The fake tree has no AllUsers folder, so each module that isn't excluded reports that instead of moving
        $errors = @()
        Move-ManagedModule 'MM*' -Exclude 'MMA*', 'MMBeta', 'MMDependent' -Destination AllUsers -Confirm:$false -ErrorAction SilentlyContinue -ErrorVariable errors
        $errors | Should -HaveCount 1
        $errors[0].Exception.Message | Should -BeLike '*MMGamma*'
    }
}

Describe 'Update types and -NoMajor' {

    BeforeEach {
        Reset-FakeModules
        Set-FakeGalleryCache
    }

    It 'Calls going from <From> to <To> a <Expected> update' -ForEach @(
        @{ From = '1.0.0'; To = '2.0.0'; Expected = 'Major' }
        @{ From = '1.9.9'; To = '1.10.0'; Expected = 'Minor' }
        @{ From = '1.2.3'; To = '1.2.4'; Expected = 'Patch' }
        @{ From = '1.2.3.4'; To = '1.2.3.5'; Expected = 'Patch' }
        @{ From = '2.0.0-beta1'; To = '2.0.0'; Expected = 'Patch' }
        @{ From = '2.0.0'; To = '2.0.0'; Expected = $null }
        @{ From = '2.0.0'; To = '1.0.0'; Expected = $null }
    ) {
        InModuleScope ModuleManager -Parameters $_ {
            Get-MMUpdateType $From $To | Should -Be $Expected
        }
    }

    It 'Says which kind of update each module has' {
        InModuleScope ModuleManager {
            $script:MMGalleryCache[(Get-MMCacheKey 'MMDependent' 'PSGallery' $false)].Version = '2.1.0'
            $script:MMGalleryCache[(Get-MMCacheKey 'MMDependent' 'PSGallery' $false)].ModuleVersion = [version]'2.1.0'
        }
        $u = Get-ManagedModuleUpdate
        ($u | Where-Object Name -EQ 'MMDependent').UpdateType | Should -Be 'Major'
        ($u | Where-Object Name -EQ 'MMAlpha').UpdateType | Should -Be 'Patch'
        ($u | Where-Object Name -EQ 'MMGamma').UpdateType | Should -BeNullOrEmpty
    }

    It 'With -NoMajor, looks for the newest version of the major version installed' {
        InModuleScope ModuleManager {
            $now = [datetime]::UtcNow
            $script:MMGalleryCache[(Get-MMCacheKey 'MMDependent' 'PSGallery' $false)].Version = '2.1.0'
            $script:MMGalleryCache[(Get-MMCacheKey 'MMDependent' 'PSGallery' $false)].ModuleVersion = [version]'2.1.0'
            $script:MMGalleryCache[(Get-MMCacheKey 'MMDependent' 'PSGallery' $false '[1.*]')] = [pscustomobject]@{
                RequestedName = 'MMDependent'; Name = 'MMDependent'; Repository = 'PSGallery'; Prerelease = $false; Status = 'Found'
                Version = '1.4.0'; ModuleVersion = [version]'1.4.0'; PrereleaseLabel = $null; PublishedDate = $now; Error = $null
                CachedAt = $now; VersionRange = '[1.*]'; NewestVersion = '2.1.0'
            }
        }
        $u = Get-ManagedModuleUpdate MMDependent -NoMajor
        $u.Status | Should -Be 'UpdateAvailable'
        $u.LatestVersion | Should -Be '1.4.0'
        $u.NewestVersion | Should -Be '2.1.0'
        $u.UpdateType | Should -Be 'Minor'
        $u.Hold | Should -Be '1.*'
        $u.HoldReason | Should -Be '-NoMajor'

        InModuleScope ModuleManager { Mock Invoke-MMInstall { } }
        Update-ManagedModule MMDependent -NoMajor -Confirm:$false
        InModuleScope ModuleManager { Should -Invoke Invoke-MMInstall -Times 1 -Exactly -ParameterFilter { $Version -eq '1.4.0' } }
    }

    It 'With -NoMajor, reports Held when only a new major version is newer, and Update-ManagedModule skips it' {
        InModuleScope ModuleManager {
            $now = [datetime]::UtcNow
            $script:MMGalleryCache[(Get-MMCacheKey 'MMDependent' 'PSGallery' $false)].Version = '2.1.0'
            $script:MMGalleryCache[(Get-MMCacheKey 'MMDependent' 'PSGallery' $false)].ModuleVersion = [version]'2.1.0'
            $script:MMGalleryCache[(Get-MMCacheKey 'MMDependent' 'PSGallery' $false '[1.*]')] = [pscustomobject]@{
                RequestedName = 'MMDependent'; Name = 'MMDependent'; Repository = 'PSGallery'; Prerelease = $false; Status = 'Found'
                Version = '1.0.0'; ModuleVersion = [version]'1.0.0'; PrereleaseLabel = $null; PublishedDate = $now; Error = $null
                CachedAt = $now; VersionRange = '[1.*]'; NewestVersion = '2.1.0'
            }
            Mock Invoke-MMInstall { }
        }
        $u = Get-ManagedModuleUpdate MMDependent -NoMajor
        $u.Status | Should -Be 'Held'
        $u.LatestVersion | Should -Be '2.1.0'
        Update-ManagedModule MMDependent -NoMajor -Confirm:$false
        InModuleScope ModuleManager { Should -Invoke Invoke-MMInstall -Times 0 -Exactly }
    }
}
