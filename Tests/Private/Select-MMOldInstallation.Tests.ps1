BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Import-MMTestModule
}

AfterAll {
    Remove-Module ModuleManager -Force -ErrorAction SilentlyContinue
}

Describe 'Select-MMOldInstallation' {

    BeforeAll {
        $script:New = {
            param([string]$Version, [string]$Prerelease, [string]$Scope)
            [pscustomobject]@{ Version = $Version; ModuleVersion = [version]$Version; Prerelease = $Prerelease; Scope = $Scope; ModuleBase = "/$Scope/$Version$Prerelease" }
        }
    }

    It 'Returns all but the newest -Keep versions' {
        $i = @((& $New '3.0' $null 'CurrentUser'), (& $New '2.0' $null 'CurrentUser'), (& $New '1.0' $null 'CurrentUser'))
        InModuleScope ModuleManager -Parameters @{ I = $i } {
            @(Select-MMOldInstallation -Installation $I -Keep 1 | ForEach-Object Version) | Should -Be @('2.0', '1.0')
            @(Select-MMOldInstallation -Installation $I -Keep 2 | ForEach-Object Version) | Should -Be @('1.0')
            Select-MMOldInstallation -Installation $I -Keep 3 | Should -BeNullOrEmpty
        }
    }

    It 'Keeps every copy of a kept version, in any scope' {
        $i = @((& $New '2.0' $null 'CurrentUser'), (& $New '2.0.0' $null 'AllUsers'), (& $New '1.0' $null 'AllUsers'), (& $New '1.0' $null 'CurrentUser'))
        InModuleScope ModuleManager -Parameters @{ I = $i } {
            @(Select-MMOldInstallation -Installation $I -Keep 1 | ForEach-Object ModuleBase) | Should -Be @('/AllUsers/1.0', '/CurrentUser/1.0')
            Select-MMOldInstallation -Installation $I -Keep 2 | Should -BeNullOrEmpty
        }
    }

    It 'Counts a prerelease as a different version from its release' {
        $i = @((& $New '2.0' $null 'CurrentUser'), (& $New '2.0' 'beta1' 'AllUsers'), (& $New '2.0' 'BETA1' 'CurrentUser'))
        InModuleScope ModuleManager -Parameters @{ I = $i } {
            @(Select-MMOldInstallation -Installation $I -Keep 1 | ForEach-Object ModuleBase) | Should -Be @('/AllUsers/2.0beta1', '/CurrentUser/2.0BETA1')
        }
    }
}

Describe 'Get-MMInstallationIndex' {

    It 'Indexes installations by path key, keeping every installation in a folder' {
        $i = @(
            [pscustomobject]@{ Name = 'A'; ModuleBase = '/m/A/1.0/' }
            [pscustomobject]@{ Name = 'B'; ModuleBase = '/m/B/1.0' }
            [pscustomobject]@{ Name = 'A2'; ModuleBase = '/m/A/1.0' }
        )
        InModuleScope ModuleManager -Parameters @{ I = $i } {
            $index = Get-MMInstallationIndex -Installation $I
            $index.Count | Should -Be 2
            @($index[(Get-MMPathKey '/m/A/1.0')] | ForEach-Object Name) | Should -Be @('A', 'A2')
            @($index[(Get-MMPathKey '/m/B/1.0/')] | ForEach-Object Name) | Should -Be @('B')
            $index[(Get-MMPathKey '/m/C/1.0')] | Should -BeNullOrEmpty
        }
    }
}
