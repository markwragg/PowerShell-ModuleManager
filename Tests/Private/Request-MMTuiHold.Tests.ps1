BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
    Reset-FakeModules

    function Get-Hold { @(Get-ManagedModuleHold | ForEach-Object { "$($_.Name)|$($_.Version)" }) }
}

AfterAll {
    Remove-Item -LiteralPath $env:MODULEMANAGER_SETTINGS_PATH -Force -ErrorAction Ignore
    Clear-MMTestEnvironment
}

Describe 'Holding modules in the terminal UI' {

    BeforeEach {
        Remove-Item -LiteralPath $env:MODULEMANAGER_SETTINGS_PATH -Force -ErrorAction Ignore
        Set-FakeGalleryCache
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            # MMDependent 1.0.0 is installed: 2.0.0 is the newest, and 1.5.0 the newest 1.x.
            $newest = $script:MMGalleryCache[(Get-MMCacheKey 'MMDependent' 'PSGallery' $false)]
            $newest.Version = '2.0.0'; $newest.ModuleVersion = [version]'2.0.0'
            $ranged = $newest.PSObject.Copy()
            $ranged.Version = '1.5.0'; $ranged.ModuleVersion = [version]'1.5.0'
            $ranged | Add-Member -NotePropertyMembers @{ VersionRange = '[1.*]'; NewestVersion = '2.0.0' }
            $script:MMGalleryCache[(Get-MMCacheKey 'MMDependent' 'PSGallery' $false '[1.*]')] = $ranged

            $script:S = New-MMTuiState -Options ($Options.Clone())
            $S.Height = 30
            Update-MMTuiRows $S; Start-MMTuiLookup $S; $null = Receive-MMTuiLookup $S; Update-MMTuiVisible $S
            function script:Press([string]$Keys) {
                foreach ($key in $Keys.ToCharArray()) { Invoke-MMTuiKey $S (ConvertTo-MMTuiKeyInfo ([string]$key).ToUpperInvariant()) }
                $null = Receive-MMTuiLookup $S
                Update-MMTuiVisible $S
            }
            function script:Row([string]$Name) { $S.Rows | Where-Object Name -EQ $Name }
            function script:Put([string]$Name) { Set-MMTuiCursor $S ([array]::IndexOf(@($S.Visible.Name), $Name)) }
            function script:Frame { (Get-MMTuiFrame $S 250 25) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", '' -split "`r`n" }
        }
    }

    It 'Holds the module under the cursor altogether, then releases it' {
        InModuleScope ModuleManager {
            Put 'MMDependent'
            (Row 'MMDependent').Status | Should -Be 'UpdateAvailable'
            (Frame)[-1] | Should -Match ' H hold '
            Press 'h'
            $S.Confirm.Prompt | Should -Be 'Hold 1 module(s) back from updates: MMDependent 1.0.0 ? m still allows updates within 1.*.'
            Press 'y'
            $S.Message | Should -Be 'Held MMDependent. Press H to release.'
            (Row 'MMDependent').Status | Should -Be 'Held'
        }
        Get-Hold | Should -Be 'MMDependent|'
        InModuleScope ModuleManager {
            (Frame)[-1] | Should -Match ' H release hold '
            Press 'h'
            $S.Confirm.Prompt | Should -Be 'Release 1 hold(s): MMDependent ?'
            Press 'y'
            $S.Message | Should -Be 'Released the hold on MMDependent.'
            (Row 'MMDependent').Status | Should -Be 'UpdateAvailable'
        }
        Get-Hold | Should -BeNullOrEmpty
    }

    It 'Holds a module within its major version, from the details view' {
        InModuleScope ModuleManager {
            Put 'MMDependent'
            Invoke-MMTuiKey $S (ConvertTo-MMTuiKeyInfo 'Enter')
            Press 'hm'
            $S.Mode | Should -Be 'details'
            $S.Message | Should -Be 'Held MMDependent at 1.*. Press H to release.'
            (Row 'MMDependent').Status | Should -Be 'UpdateAvailable'
            (Row 'MMDependent').Latest | Should -Be '1.5.0'
            Frame | Should -Contain (' Held at 1.*: only updated within those versions. Press H to release it.'.PadRight(250))
            (Frame)[-1] | Should -Match ' H release hold '
        }
        Get-Hold | Should -Be 'MMDependent|1.*'
    }

    It 'Holds the selected modules, each at its own major version, skipping those already held' {
        Set-ManagedModuleHold MMGamma -Reason 'Mine'
        InModuleScope ModuleManager {
            Mock Start-MMTuiLookup {}
            foreach ($r in $S.Rows) { $r.Selected = $true }
            Press 'h'
            $S.Confirm.Prompt | Should -BeLike 'Hold 3 module(s) back from updates: * m still allows updates within the major version each has. Skips 1 already held.'
            Press 'm'
            $S.Message | Should -Be 'Held 3 modules at their major versions. Press H to release.'
            @($S.Rows | Where-Object Selected).Count | Should -Be 0
        }
        Get-Hold | Sort-Object | Should -Be @('MMAlpha|2.*', 'MMBeta|0.*', 'MMDependent|1.*', 'MMGamma|')
        (Get-ManagedModuleHold MMGamma).Reason | Should -Be 'Mine'
    }

    It 'Releases a pattern for every module it covers, leaving other holds alone' {
        Set-ManagedModuleHold 'MM*' -Version 1.* -Reason 'Testing'
        Set-ManagedModuleHold MMGamma
        InModuleScope ModuleManager {
            Mock Start-MMTuiLookup {}
            Put 'MMAlpha'
            Press 'h'
            $S.Confirm.Prompt | Should -Be 'Release 1 hold(s): MM* (at 1.*, 3 module(s), Testing) ?'
            Press 'y'
            $S.Message | Should -Be 'Released the hold on MM*.'
        }
        Get-Hold | Should -Be 'MMGamma|'

        # The other way round, the pattern still holds the module.
        Set-ManagedModuleHold 'MM*'
        InModuleScope ModuleManager {
            Put 'MMGamma'
            Press 'hy'
            $S.Message | Should -Be 'Released the hold on MMGamma. 1 module(s) are still held by another hold.'
        }
        Get-Hold | Should -Be 'MM*|'
    }

    It 'Shows a held module that is up to date as held' {
        InModuleScope ModuleManager { $script:MMGalleryCache[(Get-MMCacheKey 'MMDependent' 'PSGallery' $false)] | Add-Member -NotePropertyMembers @{ Version = '1.0.0'; ModuleVersion = [version]'1.0.0' } -Force }
        InModuleScope ModuleManager {
            Put 'MMDependent'
            Press 'hy'
            (Row 'MMDependent').Status | Should -Be 'UpToDate'
            @(Frame | Where-Object { $_ -match 'MMDependent .* Up to date, held' }).Count | Should -Be 1
        }
    }

    It 'Changes nothing when cancelled, with -WhatIf, or during another operation' {
        Set-ManagedModuleHold MMGamma
        InModuleScope ModuleManager {
            Put 'MMDependent'
            Press 'hn'
            $S.Message | Should -Be 'Cancelled.'
            $S.Options['WhatIf'] = $true
            Press 'hm'
            $S.Message | Should -Be 'What if: hold MMDependent at 1.*.'
            Put 'MMGamma'
            Press 'hy'
            $S.Message | Should -Be 'What if: release the hold on MMGamma.'
            $S.Task = @{ Title = 'Updating 1 module(s)' }
            Press 'h'
            $S.Mode | Should -Be 'list'
            $S.Message | Should -BeLike "Wait for 'Updating*"
        }
        Get-Hold | Should -Be 'MMGamma|'
    }

    It 'Says when the settings file cannot be read, and leaves it as it is' {
        $null = New-Item -ItemType Directory -Path (Split-Path $env:MODULEMANAGER_SETTINGS_PATH) -Force
        [IO.File]::WriteAllText($env:MODULEMANAGER_SETTINGS_PATH, '{ broken')
        InModuleScope ModuleManager {
            Press 'h'
            $S.Mode | Should -Be 'list'
            $S.Message | Should -BeLike "Can't change holds: *nothing was changed*"
        }
        [IO.File]::ReadAllText($env:MODULEMANAGER_SETTINGS_PATH) | Should -Be '{ broken'
    }
}
