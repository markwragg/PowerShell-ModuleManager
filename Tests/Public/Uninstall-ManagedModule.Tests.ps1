BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'Uninstall-ManagedModule' {

    BeforeEach {
        Reset-FakeModules
        # Temp folders may not be classified as CurrentUser on every OS; make removals allowed.
        Mock -ModuleName ModuleManager Get-MMScope { 'CurrentUser' }
    }

    It 'Removes only the piped version when given Get-ManagedModuleLocation output' {
        Get-ManagedModuleLocation MMAlpha | Where-Object Version -EQ '1.0.0' | Uninstall-ManagedModule -Confirm:$false
        (Get-ManagedModule MMAlpha).Versions | Should -Be @('2.0.0-beta1', '1.1.0', '0.9')
    }

    It 'Removes each of several piped versions, and reports a path that is not installed' {
        $paths = @(Get-ManagedModuleLocation MMAlpha | Where-Object Version -Like '1.*' | ForEach-Object ModuleBase)
        $paths += Join-Path $script:UserRoot 'NotThere'
        $removed = @($paths | ForEach-Object { [pscustomobject]@{ ModuleBase = $_ } } |
                Uninstall-ManagedModule -Confirm:$false -PassThru -ErrorVariable err -ErrorAction SilentlyContinue)
        @($removed | ForEach-Object { $_.Version } | Sort-Object) | Should -Be @('1.0.0', '1.1.0')
        @($err | Where-Object { $_.FullyQualifiedErrorId -like 'ModuleManager.NotFound*' }).Count | Should -Be 1
        (Get-ManagedModule MMAlpha).Versions | Should -Be @('2.0.0-beta1', '0.9')
    }

    It 'Removes all versions when piped Get-ManagedModule output' {
        Get-ManagedModule MMAlpha | Uninstall-ManagedModule -Confirm:$false
        Get-ManagedModule MMAlpha -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }

    It 'Outputs the removed versions with -PassThru, and nothing without it' {
        $removed = @(Uninstall-ManagedModule MMAlpha -Version 1.* -Confirm:$false -PassThru)
        @($removed | ForEach-Object { $_.Version } | Sort-Object) | Should -Be @('1.0.0', '1.1.0')
        Uninstall-ManagedModule MMBeta -Confirm:$false | Should -BeNullOrEmpty
        Get-ManagedModule MMBeta -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }

    It 'Removes specific versions by -Version wildcard' {
        Uninstall-ManagedModule MMAlpha -Version '1.*' -Confirm:$false
        (Get-ManagedModule MMAlpha).Versions | Should -Be @('2.0.0-beta1', '0.9')
    }

    It 'Does nothing with -WhatIf' {
        Uninstall-ManagedModule MMAlpha -WhatIf
        (Get-ManagedModule MMAlpha).VersionCount | Should -Be 4
    }

    It 'Refuses to remove a module other modules depend on' {
        { Uninstall-ManagedModule MMGamma -Confirm:$false -ErrorAction Stop } | Should -Throw '*required by: MMDependent*'
        Get-ManagedModule MMGamma | Should -Not -BeNullOrEmpty
    }

    It 'Allows removing a dependency together with its dependents' {
        Uninstall-ManagedModule MMGamma, MMDependent -Confirm:$false
        Get-ManagedModule MMGamma, MMDependent -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }

    It 'Removes a dependency with -Force' {
        Uninstall-ManagedModule MMGamma -Force -Confirm:$false
        Get-ManagedModule MMGamma -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }

    It 'Refuses to remove System modules' {
        Mock -ModuleName ModuleManager Get-MMScope { 'System' }
        { Uninstall-ManagedModule MMBeta -Confirm:$false -ErrorAction Stop } | Should -Throw '*ships with PowerShell*'
    }

    It 'Errors for unknown modules' {
        { Uninstall-ManagedModule DoesNotExist -Confirm:$false -ErrorAction Stop } | Should -Throw '*No installed module*'
    }

    Context 'Version-aware dependencies' {

        BeforeEach { Add-FakeFamily }

        It 'Refuses to remove an exact version another module pins' {
            { Uninstall-ManagedModule MMRoll.Core -Version 2.0.0 -Confirm:$false -ErrorAction Stop } |
                Should -Throw '*MMRoll.Core 2.0.0*required by: MMRoll 2.0.0 needs `[2.0.0`]*'
            (Get-ManagedModule MMRoll.Core).Versions | Should -Contain '2.0.0'
        }

        It 'Removes a version no remaining module needs' {
            Uninstall-ManagedModule MMRoll.Core -Version 3.0.0 -Confirm:$false
            (Get-ManagedModule MMRoll.Core).Versions | Should -Be @('2.0.0', '1.0.0')
        }

        It 'Removes a whole family together' {
            Uninstall-ManagedModule MMRoll, MMRoll.* -Confirm:$false
            Get-ManagedModule MMRoll* | Should -BeNullOrEmpty
        }
    }
}

Describe 'Uninstall-ManagedModule with versions it will not remove' {

    BeforeEach { Reset-FakeModules }

    It 'Keeps what a loaded module depends on when both are named' {
        Mock -ModuleName ModuleManager Get-MMScope { 'CurrentUser' }
        $base = Join-Path $script:UserRoot 'MMDependent' | Join-Path -ChildPath '1.0.0'
        InModuleScope ModuleManager -Parameters @{ Base = $base } {
            $script:MMLoadedModule = @([pscustomobject]@{ Name = 'MMDependent'; Version = [version]'1.0.0'; ModuleBase = $Base; PrivateData = $null })
        }
        try {
            Uninstall-ManagedModule MMDependent, MMGamma -Confirm:$false -ErrorAction SilentlyContinue -ErrorVariable errs
            (Get-ManagedModule MMDependent, MMGamma).Name | Should -Be @('MMDependent', 'MMGamma')
            @($errs | Where-Object { $_.FullyQualifiedErrorId -like 'ModuleManager.HasDependents*' }).Count | Should -Be 1
        }
        finally { InModuleScope ModuleManager { $script:MMLoadedModule = $null } }
    }

    It 'Keeps what a version installed for all users depends on when not elevated' {
        # MMRoll 1.0.0, for all users, needs MMRoll.Core 1.0.0, for the current user.
        New-FakeModule $script:OtherRoot 'MMRoll' '1.0.0' -Repository PSGallery -Dependency 'MMRoll.Core|[1.0.0]' | Out-Null
        New-FakeModule $script:OtherRoot 'MMRoll' '2.0.0' -Repository PSGallery -Dependency @() | Out-Null
        foreach ($v in '1.0.0', '2.0.0') { New-FakeModule $script:UserRoot 'MMRoll.Core' $v -Repository PSGallery -Dependency @() | Out-Null }
        Mock -ModuleName ModuleManager Get-MMScope { if ($Path -like '*other*') { 'AllUsers' } else { 'CurrentUser' } }
        Mock -ModuleName ModuleManager Test-MMIsAdmin { $false }
        Mock -ModuleName ModuleManager Test-MMWindowsOwned { $false }

        Uninstall-ManagedModule MMRoll*, MMRoll.Core -Version 1.0.0 -Confirm:$false -ErrorAction SilentlyContinue
        (Get-ManagedModule MMRoll.Core).Versions | Should -Be @('2.0.0', '1.0.0')
        Uninstall-ManagedModule MMRoll* -OldVersions -Confirm:$false -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
        (Get-ManagedModule MMRoll.Core).Versions | Should -Be @('2.0.0', '1.0.0')

        # Elevated, both go.
        Mock -ModuleName ModuleManager Test-MMIsAdmin { $true }
        Uninstall-ManagedModule MMRoll* -OldVersions -Confirm:$false
        (Get-ManagedModule MMRoll.Core).Versions | Should -Be @('2.0.0')
    }

    It 'Removes nothing with -OldVersions when nothing is piped to it' {
        Mock -ModuleName ModuleManager Get-MMScope { 'CurrentUser' }
        @() | Uninstall-ManagedModule -OldVersions -Confirm:$false
        (Get-ManagedModule MMAlpha).VersionCount | Should -Be 4
    }
}
