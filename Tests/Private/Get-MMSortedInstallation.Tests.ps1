BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Import-MMTestModule
}

AfterAll {
    Remove-Module ModuleManager -Force -ErrorAction SilentlyContinue
}

Describe 'Get-MMSortedInstallation' {

    It 'Sorts installations newest first, with prerelease below its release' {
        InModuleScope ModuleManager {
            $items = @(
                [pscustomobject]@{ ModuleVersion = [version]'1.0.0'; Prerelease = $null; Version = '1.0.0' }
                [pscustomobject]@{ ModuleVersion = [version]'2.0.0'; Prerelease = 'preview9'; Version = '2.0.0-preview9' }
                [pscustomobject]@{ ModuleVersion = [version]'2.0.0'; Prerelease = $null; Version = '2.0.0' }
                [pscustomobject]@{ ModuleVersion = [version]'2.0.0'; Prerelease = 'preview10'; Version = '2.0.0-preview10' }
            )
            (Get-MMSortedInstallation $items).Version | Should -Be @('2.0.0', '2.0.0-preview10', '2.0.0-preview9', '1.0.0')
            (Get-MMSortedInstallation $items -Ascending).Version | Should -Be @('1.0.0', '2.0.0-preview9', '2.0.0-preview10', '2.0.0')
        }
    }

    It 'Keeps the input order of versions that are the same (such as copies in two scopes), either way' {
        InModuleScope ModuleManager {
            $items = @(
                [pscustomobject]@{ ModuleVersion = [version]'2.0'; Prerelease = $null; Version = 'a' }
                [pscustomobject]@{ ModuleVersion = [version]'10.0'; Prerelease = $null; Version = 'newest' }
                [pscustomobject]@{ ModuleVersion = [version]'2.0.0.0'; Prerelease = $null; Version = 'b' }
                [pscustomobject]@{ ModuleVersion = [version]'2.0.0'; Prerelease = 'RC1'; Version = 'c' }
                [pscustomobject]@{ ModuleVersion = [version]'2.0.0'; Prerelease = 'rc1'; Version = 'd' }
            )
            (Get-MMSortedInstallation $items).Version | Should -Be @('newest', 'a', 'b', 'c', 'd')
            (Get-MMSortedInstallation $items -Ascending).Version | Should -Be @('c', 'd', 'a', 'b', 'newest')
        }
    }
}
