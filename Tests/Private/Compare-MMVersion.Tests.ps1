BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Import-MMTestModule
}

AfterAll {
    Remove-Module ModuleManager -Force -ErrorAction SilentlyContinue
}

Describe 'Compare-MMVersion' {

    It 'Compares <A>/<PA> vs <B>/<PB> as <Expected>' -ForEach @(
        @{ A = '1.0'; PA = ''; B = '1.0.0.0'; PB = ''; Expected = 0 }
        @{ A = '1.0.1'; PA = ''; B = '1.0.0'; PB = ''; Expected = 1 }
        @{ A = '1.0.0'; PA = 'beta'; B = '1.0.0'; PB = ''; Expected = -1 }
        @{ A = '1.0.0'; PA = 'beta.2'; B = '1.0.0'; PB = 'beta.10'; Expected = -1 }
        @{ A = '1.0.0'; PA = 'beta'; B = '1.0.0'; PB = 'alpha'; Expected = 1 }
        @{ A = '2.0.0'; PA = 'preview1'; B = '1.9.9'; PB = ''; Expected = 1 }
        @{ A = '1.0.0'; PA = 'rc.1'; B = '1.0.0'; PB = 'rc.1.1'; Expected = -1 }
        @{ A = '1.0.0'; PA = 'beta10'; B = '1.0.0'; PB = 'beta9'; Expected = 1 }
        @{ A = '1.0.0'; PA = 'BETA1'; B = '1.0.0'; PB = 'beta1'; Expected = 0 }
        @{ A = '1.0.0'; PA = 'beta01'; B = '1.0.0'; PB = 'beta1'; Expected = -1 }
        @{ A = '1.0.0'; PA = '2'; B = '1.0.0'; PB = '1a'; Expected = -1 }
        @{ A = '1.0.0'; PA = 'nightly20261223120000'; B = '1.0.0'; PB = 'nightly20261222120000'; Expected = 1 }
    ) {
        InModuleScope ModuleManager -Parameters $_ {
            Compare-MMVersion $A $PA $B $PB | Should -Be $Expected
        }
    }

    It 'Puts prereleases in the same order as Get-MMSortedInstallation' {
        InModuleScope ModuleManager {
            $labels = '2', '10', '1a', 'alpha', 'beta', 'beta.2', 'beta.10', 'beta-1', 'beta1', 'beta9', 'beta10', 'beta10a', 'rc'
            $sorted = @(Get-MMSortedInstallation -Ascending @(foreach ($l in $labels | Sort-Object -Descending) { [pscustomobject]@{ ModuleVersion = [version]'1.0.0.0'; Prerelease = $l } }))
            $sorted.Prerelease | Should -Be $labels
            for ($i = 1; $i -lt $sorted.Count; $i++) { Compare-MMVersion '1.0' $sorted[$i - 1].Prerelease '1.0' $sorted[$i].Prerelease | Should -Be -1 }
        }
    }

    It 'Offers beta10 as an update to beta9, not the other way round' {
        InModuleScope ModuleManager {
            $status = {
                param($Installed, $Latest)
                Get-MMUpdateStatus ([pscustomobject]@{ Name = 'MMOne'; Version = "1.0.0-$Installed"; ModuleVersion = [version]'1.0.0'; Prerelease = $Installed; Repository = 'PSGallery' }) `
                    ([pscustomobject]@{ Status = 'Found'; Repository = 'PSGallery'; ModuleVersion = [version]'1.0.0'; PrereleaseLabel = $Latest; Version = "1.0.0-$Latest" })
            }
            & $status 'beta9' 'beta10' | Should -Be 'UpdateAvailable'
            & $status 'beta10' 'beta9' | Should -Be 'LocalNewer'
        }
    }
}
