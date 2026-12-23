BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
    Reset-FakeModules
    Set-FakeGalleryCache
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'Update-ManagedModule' {

    BeforeEach {
        Mock -ModuleName ModuleManager Invoke-MMInstall {}
        Mock -ModuleName ModuleManager Get-MMScope { 'CurrentUser' }
    }

    It 'Installs updates into the existing scope via the package manager' {
        Update-ManagedModule MMAlpha, MMDependent -Confirm:$false
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'MMAlpha' -and $Version -eq '2.0.0' -and $Scope -eq 'CurrentUser' -and $Repository -eq 'PSGallery' -and -not $Prerelease
        }
    }

    It 'Updates with the package manager that installed the module: <InstalledBy>' -ForEach @(
        @{ InstalledBy = 'PowerShellGet' }
        @{ InstalledBy = 'PSResourceGet' }
    ) {
        # The newest version (2.0.0-beta1) has a record that doesn't say, so the next one down decides.
        New-FakeModule $script:UserRoot 'MMAlpha' '1.1.0' -Repository PSGallery -InstalledBy $InstalledBy | Out-Null
        InModuleScope ModuleManager { $script:MMScanCache = @{} }
        $expected = $InstalledBy   # the mock's own -InstalledBy hides the test's variable in the filter
        try {
            Update-ManagedModule MMAlpha -Confirm:$false
            Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 1 -Exactly -ParameterFilter {
                $Name -eq 'MMAlpha' -and $InstalledBy -eq $expected
            }
        }
        finally {
            New-FakeModule $script:UserRoot 'MMAlpha' '1.1.0' -Repository PSGallery | Out-Null
            InModuleScope ModuleManager { $script:MMScanCache = @{} }
        }
    }

    It "Leaves the choice to the default when no install record says which package manager to use" {
        Update-ManagedModule MMAlpha -Confirm:$false
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 1 -Exactly -ParameterFilter { -not $InstalledBy }
    }

    It 'Shows a progress bar while updating and clears it afterwards' {
        Mock -ModuleName ModuleManager Write-Progress {}
        Update-ManagedModule MMAlpha -Confirm:$false
        Should -Invoke -ModuleName ModuleManager Write-Progress -ParameterFilter {
            $Activity -eq 'Updating modules' -and $Status -like '1 of 1: MMAlpha*'
        }
        Should -Invoke -ModuleName ModuleManager Write-Progress -ParameterFilter {
            $Activity -eq 'Updating modules' -and $Completed
        }
    }

    It 'Reports a failed install as an error and carries on' {
        Mock -ModuleName ModuleManager Invoke-MMInstall { throw 'network down' }
        { Update-ManagedModule MMAlpha -Confirm:$false -ErrorAction Stop } | Should -Throw '*Failed to update MMAlpha*network down*'
    }

    It 'Does nothing with -WhatIf' {
        Get-ManagedModuleUpdate -Outdated | Update-ManagedModule -WhatIf
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 0 -Exactly
    }

    It 'With -RemoveOldVersions -WhatIf, also says which old versions it would remove, including the one installed now' {
        Mock -ModuleName ModuleManager Test-MMShouldProcess { $false }
        $before = @(Get-ManagedModule MMAlpha -AllVersions).Count
        Update-ManagedModule MMAlpha -RemoveOldVersions -WhatIf -InformationVariable info
        Should -Invoke -ModuleName ModuleManager Test-MMShouldProcess -Times 1 -Exactly -ParameterFilter { $Action -eq 'Update module' -and $Target -like 'MMAlpha * -> 2.0.0 *' }
        foreach ($v in '2.0.0-beta1', '1.1.0', '1.0.0') {
            Should -Invoke -ModuleName ModuleManager Test-MMShouldProcess -Times 1 -Exactly -ParameterFilter { $Action -eq 'Uninstall module version' -and $Target -like "MMAlpha $v,*" }
        }
        # The version it would install is never offered for removal.
        Should -Invoke -ModuleName ModuleManager Test-MMShouldProcess -Times 0 -Exactly -ParameterFilter { $Target -like '*would be installed*' }
        ($info | Out-String) | Should -Match 'What if: Removing \d+ versions would free'
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 0 -Exactly
        @(Get-ManagedModule MMAlpha -AllVersions).Count | Should -Be $before
    }

    Context 'Dependencies' {

        BeforeEach {
            Reset-FakeModules
            Add-FakeFamily
            Set-FakeGalleryCache
            $global:MMTestInstalls = [System.Collections.Generic.List[string]]::new()
            $env:MMTestUserRoot = $script:UserRoot
            # The rollup's latest version pins a newer MMRoll.Core, which also has an update.
            InModuleScope ModuleManager {
                $now = [datetime]::UtcNow
                foreach ($fake in @(
                        @{ Name = 'MMRoll'; Version = '3.0.0'; Deps = @(New-MMDependency 'MMRoll.Core' -VersionRange '[4.0.0]') }
                        @{ Name = 'MMRoll.Core'; Version = '4.0.0'; Deps = @() }
                        @{ Name = 'MMRoll.Extra'; Version = '1.0.0'; Deps = @() }
                        @{ Name = 'MMGamma'; Version = '4.0.0'; Deps = @() }
                    )) {
                    $script:MMGalleryCache[(Get-MMCacheKey $fake.Name 'PSGallery' $false)] = [pscustomobject]@{
                        RequestedName = $fake.Name; Name = $fake.Name; Repository = 'PSGallery'; Prerelease = $false; Status = 'Found'
                        Version = $fake.Version; ModuleVersion = [version]$fake.Version; PrereleaseLabel = $null
                        PublishedDate = $now; Dependencies = $fake.Deps; Error = $null; CachedAt = $now
                    }
                }
            }
            Mock -ModuleName ModuleManager Invoke-MMInstall {
                $global:MMTestInstalls.Add($Name)
                # Simulate the package manager pulling in a dependency.
                if ($Name -eq 'MMAlpha') {
                    $dir = Join-Path $env:MMTestUserRoot 'MMGamma\4.0.0'
                    New-Item -ItemType Directory -Path $dir -Force | Out-Null
                    "@{ ModuleVersion = '4.0.0' }" | Set-Content -LiteralPath (Join-Path $dir 'MMGamma.psd1')
                }
            }
        }

        AfterEach {
            Remove-Variable -Name MMTestInstalls -Scope Global -ErrorAction SilentlyContinue
            Remove-Item Env:\MMTestUserRoot -ErrorAction SilentlyContinue
        }

        It 'Updates dependencies before the modules that need them' {
            Update-ManagedModule MMRoll, MMRoll.Core -Confirm:$false
            $global:MMTestInstalls | Should -Be @('MMRoll.Core', 'MMRoll')
        }

        It 'Skips a module an earlier update installed as a dependency, and reports it' {
            $result = @(Update-ManagedModule MMAlpha, MMGamma -Confirm:$false -PassThru)
            $global:MMTestInstalls | Should -Be @('MMAlpha')
            $gamma = $result | Where-Object Name -EQ 'MMGamma'
            $gamma.Version | Should -Be '4.0.0'
            $gamma.UpdatedAsDependencyOf | Should -Be 'MMAlpha'
            ($result | Where-Object Name -EQ 'MMAlpha').UpdatedAsDependencyOf | Should -BeNullOrEmpty
        }

        It 'With -PassThru, outputs each module (and the dependencies installed with it) as soon as it is updated' {
            $seen = [System.Collections.Generic.List[string]]::new()
            Update-ManagedModule MMAlpha, MMRoll.Core -Confirm:$false -PassThru | ForEach-Object {
                # By the time each one arrives, only the installs up to it have run.
                $seen.Add("$($_.Name) after $($global:MMTestInstalls -join '+')")
            }
            $global:MMTestInstalls | Should -Be @('MMAlpha', 'MMRoll.Core')
            $seen | Should -Be @('MMAlpha after MMAlpha', 'MMGamma after MMAlpha', 'MMRoll.Core after MMAlpha+MMRoll.Core')
        }

        It 'Warns before updating when a loaded module is older than a new version needs' {
            Mock -ModuleName ModuleManager Get-Module {
                [pscustomobject]@{ Name = 'MMRoll.Core'; Version = [version]'3.0.0'; PrivateData = $null; ModuleBase = 'C:\nowhere' }
            }
            Update-ManagedModule MMRoll -Confirm:$false -WarningVariable warnings -WarningAction SilentlyContinue
            $warnings | Should -BeLike 'MMRoll.Core 3.0.0 is loaded in this session, but MMRoll 3.0.0 needs `[4.0.0`]*new session*'
        }

        It 'Removes old versions once, after all updates, keeping versions still pinned' {
            Mock -ModuleName ModuleManager Uninstall-ManagedModule {}
            Update-ManagedModule MMRoll, MMRoll.Core -RemoveOldVersions -Confirm:$false
            Should -Invoke -ModuleName ModuleManager Uninstall-ManagedModule -Times 1 -Exactly -ParameterFilter {
                $OldVersions -and (($Name | Sort-Object) -join ',') -eq 'MMRoll,MMRoll.Core'
            }
        }
    }

    Context 'Modules it cannot update' {

        BeforeEach {
            Reset-FakeModules
            Set-FakeGalleryCache
        }

        It 'Warns about modules it could not check, and says why it skips the rest' {
            InModuleScope ModuleManager {
                $hit = $script:MMGalleryCache[(Get-MMCacheKey 'MMGamma' 'PSGallery' $false)]
                $hit.Status = 'Error'; $hit.Error = 'service unavailable'
            }
            $verbose = Update-ManagedModule MMBeta, MMDependent, MMGamma -Confirm:$false -Verbose -WarningVariable warnings -WarningAction SilentlyContinue 4>&1
            $warnings | Should -HaveCount 1
            $warnings[0] | Should -Match 'Could not check MMGamma in PSGallery: service unavailable'
            ($verbose | Out-String) | Should -Match 'MMBeta was not found in PSGallery'
            ($verbose | Out-String) | Should -Match 'MMDependent 1\.0\.0 is UpToDate'
            Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 0 -Exactly
        }

        It 'Carries on after a failed install' {
            Mock -ModuleName ModuleManager Invoke-MMInstall { throw 'network down' }
            $errors = @()
            Update-ManagedModule MMAlpha -Confirm:$false -ErrorAction SilentlyContinue -ErrorVariable errors
            # -ErrorVariable also holds the caught errors behind it; the cmdlet's own error is the one to report.
            $own = @($errors | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] -and $_.FullyQualifiedErrorId -like 'ModuleManager.UpdateFailed*' })
            $own | Should -HaveCount 1
            $own[0].Exception.Message | Should -Match 'Failed to update MMAlpha: network down'
        }

        It 'Needs elevation to update a module installed for all users' {
            Mock -ModuleName ModuleManager Get-MMScope { 'AllUsers' }
            Mock -ModuleName ModuleManager Test-MMIsAdmin { $false }
            $errors = @()
            Update-ManagedModule MMAlpha -Confirm:$false -ErrorAction SilentlyContinue -ErrorVariable errors
            $errors[0].FullyQualifiedErrorId | Should -BeLike 'ModuleManager.RequiresElevation*'
            Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 0 -Exactly
        }

        It 'Says an update for all users would need administrator with -WhatIf, rather than failing' {
            Mock -ModuleName ModuleManager Get-MMScope { 'AllUsers' }
            Mock -ModuleName ModuleManager Test-MMIsAdmin { $false }
            Mock -ModuleName ModuleManager Test-MMShouldProcess { $false }
            $errors = @()
            Update-ManagedModule MMAlpha -WhatIf -ErrorVariable errors
            $errors | Should -BeNullOrEmpty
            Should -Invoke -ModuleName ModuleManager Test-MMShouldProcess -Times 1 -ParameterFilter { $Target -like 'MMAlpha * (AllUsers, from PSGallery, needs administrator)' }
            Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 0 -Exactly
        }

        It 'Installs for the current user when the existing version is somewhere else' {
            Mock -ModuleName ModuleManager Get-MMScope { 'Other' }
            Update-ManagedModule MMAlpha -Confirm:$false
            Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 1 -ParameterFilter { $Scope -eq 'CurrentUser' }
        }

        It 'Warns that a loaded module needs a new session to use the update' {
            $base = Join-Path (Join-Path $script:UserRoot 'MMAlpha') '2.0.0'
            InModuleScope ModuleManager -Parameters @{ Base = $base } {
                $script:MMLoadedModule = @([pscustomobject]@{ Name = 'MMAlpha'; Version = [version]'2.0.0'; ModuleBase = $Base; PrivateData = $null })
            }
            try {
                Update-ManagedModule MMAlpha -Confirm:$false -WarningVariable warnings -WarningAction SilentlyContinue
                $warnings | Should -HaveCount 1
                $warnings[0] | Should -Match 'MMAlpha is loaded in this session'
            }
            finally { InModuleScope ModuleManager { $script:MMLoadedModule = $null } }
        }
    }
}

Describe 'Update-ManagedModule with results piped from Get-ManagedModuleUpdate' {

    BeforeEach {
        Reset-FakeModules
        Set-FakeGalleryCache
        Mock -ModuleName ModuleManager Invoke-MMInstall {}
        Mock -ModuleName ModuleManager Get-MMScope { 'CurrentUser' }
        # MMDependent 1.0.0 is installed: 2.0.0 is the newest, and 1.5.0 the newest 1.x.
        InModuleScope ModuleManager {
            $key = Get-MMCacheKey 'MMDependent' 'PSGallery' $false
            $newest = $script:MMGalleryCache[$key]
            $newest.Version = '2.0.0'; $newest.ModuleVersion = [version]'2.0.0'
            $minor = $newest.PSObject.Copy()
            $minor.Version = '1.5.0'; $minor.ModuleVersion = [version]'1.5.0'
            $minor | Add-Member -NotePropertyMembers @{ VersionRange = '[1.*]'; NewestVersion = '2.0.0' }
            $script:MMGalleryCache[(Get-MMCacheKey 'MMDependent' 'PSGallery' $false '[1.*]')] = $minor
        }
    }

    It 'Installs the versions they list, such as with -NoMajor' {
        Get-ManagedModuleUpdate MMDependent -NoMajor | Update-ManagedModule -Confirm:$false
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 1 -Exactly
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 1 -Exactly -ParameterFilter { $Name -eq 'MMDependent' -and $Version -eq '1.5.0' }
    }

    It 'Checks again when given its own options, and for other piped objects' {
        Get-ManagedModuleUpdate MMDependent | Update-ManagedModule -NoMajor -Confirm:$false
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 1 -Exactly -ParameterFilter { $Version -eq '1.5.0' }
        Get-ManagedModule MMDependent | Update-ManagedModule -Confirm:$false
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 1 -Exactly -ParameterFilter { $Version -eq '2.0.0' }
    }

    It 'Leaves out -Exclude names' {
        Get-ManagedModuleUpdate MMDependent, MMAlpha | Update-ManagedModule -Exclude MMAlpha -Confirm:$false
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 1 -Exactly
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 0 -Exactly -ParameterFilter { $Name -eq 'MMAlpha' }
    }

    It 'Skips one updated since' {
        $update = Get-ManagedModuleUpdate MMDependent
        New-FakeModule $script:UserRoot 'MMDependent' '2.1.0' -Repository PSGallery | Out-Null
        $update | Update-ManagedModule -Confirm:$false
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 0 -Exactly
    }

    It 'Updates nothing when nothing is piped to it' {
        @() | Update-ManagedModule -Confirm:$false
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 0 -Exactly
    }

    It 'Uses its own -Name inside ForEach-Object, not the object there' {
        Get-ManagedModuleUpdate MMDependent | ForEach-Object { Update-ManagedModule -Name MMAlpha -Confirm:$false }
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 1 -Exactly
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 1 -Exactly -ParameterFilter { $Name -eq 'MMAlpha' }
    }
}
