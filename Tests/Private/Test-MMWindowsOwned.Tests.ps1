BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'Test-MMWindowsOwned' {

    It 'Is true for a folder TrustedInstaller owns, and false for one you own' -Skip:(-not ($PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows)) {
        InModuleScope ModuleManager {
            Test-MMWindowsOwned -Path (Join-Path $env:windir 'System32') | Should -BeTrue
            Test-MMWindowsOwned -Path $HOME | Should -BeFalse
        }
    }

    It 'Is false for a folder that does not exist, or with no path' {
        InModuleScope ModuleManager {
            Test-MMWindowsOwned -Path (Join-Path ([IO.Path]::GetTempPath()) "MMNoSuchFolder_$([guid]::NewGuid().ToString('N'))") | Should -BeFalse
            Test-MMWindowsOwned -Path '' | Should -BeFalse
        }
    }
}

Describe 'Modules Windows installs in the all users folder' {

    BeforeEach {
        Reset-FakeModules
        # 'other' stands in for the all users folder, where Windows installs Pester 3.4.0.
        New-FakeModule $script:OtherRoot 'MMGamma' '1.0.0' | Out-Null
        InModuleScope ModuleManager { $script:MMScanCache = @{} }
        Mock -ModuleName ModuleManager Get-MMScope { if ($Path -match 'MMTests_\w+[\\/]other([\\/]|$)') { 'AllUsers' } else { 'CurrentUser' } }
        Mock -ModuleName ModuleManager Test-MMWindowsOwned { $Path -match '[\\/]MMGamma[\\/]1\.0\.0$' }
        Mock -ModuleName ModuleManager Test-MMIsAdmin { $true }
    }

    It 'Counts them as shipping with Windows (System), hidden unless asked for' {
        @(Get-ManagedModuleLocation MMGamma | ForEach-Object Version) | Should -Be @('3.0.0')
        $all = @(Get-ManagedModuleLocation MMGamma -IncludeSystem)
        @($all | ForEach-Object { "$($_.Version) $($_.Scope)" }) | Should -Be @('3.0.0 CurrentUser', '1.0.0 System')
        @(Get-ManagedModuleLocation MMGamma -Scope System | ForEach-Object Version) | Should -Be @('1.0.0')
        @(Get-ManagedModuleLocation -Scope AllUsers | ForEach-Object { "$($_.Name) $($_.Version)" }) | Should -Be @('MMAlpha 0.9')
    }

    It 'Never removes them, and says nothing about them when removing old versions' {
        Uninstall-ManagedModule MMGamma -OldVersions -Confirm:$false -ErrorVariable err -WarningVariable warn
        $err | Should -BeNullOrEmpty
        $warn | Should -BeNullOrEmpty
        Test-Path ([IO.Path]::Combine($script:OtherRoot, 'MMGamma', '1.0.0')) | Should -BeTrue
        Uninstall-ManagedModule MMGamma -Version 1.0.0 -Confirm:$false -ErrorAction SilentlyContinue -ErrorVariable err
        ($err | Where-Object { $_.FullyQualifiedErrorId -like 'ModuleManager.SystemModule*' }) | Should -Not -BeNullOrEmpty
        Test-Path ([IO.Path]::Combine($script:OtherRoot, 'MMGamma', '1.0.0')) | Should -BeTrue
    }
}
