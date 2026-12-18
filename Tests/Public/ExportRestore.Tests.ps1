BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'Export-ManagedModule' {

    BeforeEach {
        Reset-FakeModules
    }

    It 'Lists the newest version of each module, and warns about those copied in by hand' {
        $list = @(Export-ManagedModule -WarningVariable warnings -WarningAction SilentlyContinue)
        ($list | Where-Object Name -EQ 'MMAlpha').Version | Should -Be '2.0.0-beta1'
        ($list | Where-Object Name -EQ 'MMGamma').Repository | Should -Be 'PSGallery'
        $warnings | Should -HaveCount 1
        "$warnings" | Should -BeLike '*MMBeta 0.5.0*'
    }

    It 'Lists every version with -AllVersions' {
        $alpha = @(Export-ManagedModule -Name MMAlpha -AllVersions | ForEach-Object Version)
        $alpha | Should -Contain '1.0.0'
        $alpha | Should -Contain '1.1.0'
        $alpha | Should -Contain '2.0.0-beta1'
    }

    It 'Saves the list to a file that Restore-ManagedModule reads' {
        $file = Join-Path $TestRoot 'modules.json'
        Export-ManagedModule $file -WarningAction SilentlyContinue | Should -BeNullOrEmpty
        $data = Get-Content $file -Raw | ConvertFrom-Json
        $data.ModuleManagerExport | Should -Be 1
        @($data.Modules).Count | Should -Be 4
        ($data.Modules | Where-Object Name -EQ 'MMGamma').Version | Should -Be '3.0.0'
    }
}

Describe 'Restore-ManagedModule' {

    BeforeEach {
        Reset-FakeModules
        InModuleScope ModuleManager {
            Mock Get-MMRegisteredRepository { 'PSGallery' }
            Mock Invoke-MMInstall { }
        }
        $script:File = Join-Path $TestRoot 'modules.json'
        @{
            ModuleManagerExport = 1
            Modules             = @(
                @{ Name = 'MMGamma'; Version = '3.0.0'; Repository = 'PSGallery'; Scope = 'CurrentUser'; InstalledBy = 'PSResourceGet' }
                @{ Name = 'MMNew'; Version = '1.2.0'; Repository = 'PSGallery'; Scope = 'CurrentUser'; InstalledBy = 'PowerShellGet' }
                @{ Name = 'MMPre'; Version = '2.0.0-rc1'; Repository = 'PSGallery'; Scope = 'CurrentUser'; InstalledBy = '' }
                @{ Name = 'MMHand'; Version = '1.0.0'; Repository = $null; Scope = 'CurrentUser'; InstalledBy = '' }
                @{ Name = 'MMElsewhere'; Version = '1.0.0'; Repository = 'Private'; Scope = 'CurrentUser'; InstalledBy = '' }
            )
        } | ConvertTo-Json -Depth 4 | Set-Content $script:File
    }

    It 'Installs what is missing, as it was installed, and skips what is not possible' {
        $errors = @()
        Restore-ManagedModule $File -Confirm:$false -WarningVariable warnings -WarningAction SilentlyContinue -ErrorAction SilentlyContinue -ErrorVariable errors -InformationVariable info -InformationAction SilentlyContinue
        InModuleScope ModuleManager {
            Should -Invoke Invoke-MMInstall -Times 2 -Exactly
            Should -Invoke Invoke-MMInstall -Times 1 -Exactly -ParameterFilter { $Name -eq 'MMNew' -and $Version -eq '1.2.0' -and $InstalledBy -eq 'PowerShellGet' -and $Scope -eq 'CurrentUser' -and -not $Prerelease }
            Should -Invoke Invoke-MMInstall -Times 1 -Exactly -ParameterFilter { $Name -eq 'MMPre' -and $Prerelease }
        }
        "$warnings" | Should -BeLike '*MMHand*copied in by hand*'
        @($errors | Where-Object { $_.FullyQualifiedErrorId -like 'ModuleManager.RepositoryNotRegistered*' }) | Should -HaveCount 1
        "$info" | Should -Be 'Installed 2 module version(s); 1 were already installed.'
    }

    It 'Installs from another repository with -Repository' {
        Restore-ManagedModule $File -Name MMElsewhere -Repository PSGallery -Confirm:$false -InformationAction SilentlyContinue
        InModuleScope ModuleManager { Should -Invoke Invoke-MMInstall -Times 1 -Exactly -ParameterFilter { $Name -eq 'MMElsewhere' -and $Repository -eq 'PSGallery' } }
    }

    It 'Takes modules from the pipeline, and honours -Exclude and -WhatIf' {
        [pscustomobject]@{ Name = 'MMNew'; Version = '1.2.0'; Repository = 'PSGallery' },
        [pscustomobject]@{ Name = 'MMOther'; Version = '1.0.0'; Repository = 'PSGallery' } |
            Restore-ManagedModule -Exclude MMOther -Confirm:$false -InformationAction SilentlyContinue
        InModuleScope ModuleManager { Should -Invoke Invoke-MMInstall -Times 1 -Exactly -ParameterFilter { $Name -eq 'MMNew' } }

        Restore-ManagedModule $File -Name MMNew -WhatIf
        InModuleScope ModuleManager { Should -Invoke Invoke-MMInstall -Times 1 -Exactly }
    }

    It 'Refuses a file that is not an export' {
        Set-Content $File '{"Something": 1}'
        { Restore-ManagedModule $File -Confirm:$false } | Should -Throw '*isn''t a list of modules saved by Export-ManagedModule*'
    }
}
