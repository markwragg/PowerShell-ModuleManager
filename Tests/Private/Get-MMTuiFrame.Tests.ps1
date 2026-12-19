BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
    Reset-FakeModules
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'Get-MMTuiFrame' {

    It 'Renders full frames at exact width with no style names leaking into text (<Width>x<Height>, <Mode>)' -ForEach @(
        @{ Width = 120; Height = 25; Mode = 'list' }
        @{ Width = 70; Height = 12; Mode = 'list' }
        @{ Width = 120; Height = 25; Mode = 'details' }
        @{ Width = 50; Height = 10; Mode = 'filter' }
    ) {
        $params = $_ + @{ Options = $TuiOptions }
        InModuleScope ModuleManager -Parameters $params {
            $s = New-MMTuiState -Options $Options
            Update-MMTuiRows $s; Update-MMTuiVisible $s
            $s.Rows[0].Selected = $true
            $s.Mode = $Mode
            $s.Detail = $s.Rows[0]
            $frame = Get-MMTuiFrame $s $Width $Height
            $plain = @(($frame -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", '') -split "`r`n")
            $plain.Count | Should -Be $Height
            $plain | ForEach-Object { $_.Length | Should -Be $Width }
            $frame | Should -Not -MatchExactly 'Header|Magenta|Selected|Dim\b'
            if ($Mode -ne 'details') { $plain -join "`n" | Should -Match 'MMAlpha' }
        }
    }

    It 'Shows WHATIF in the title bar and the confirmation in WhatIf mode, and nothing needs elevation' {
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $o = $Options.Clone()
            $o.WhatIf = $true
            $s = New-MMTuiState -Options $o
            Update-MMTuiRows $s; Update-MMTuiVisible $s
            $plain = @((Get-MMTuiFrame $s 120 25) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", '' -split "`r`n")
            $plain[0] | Should -Match '^ ModuleManager  WHATIF  \d+ modules'
            $plain | ForEach-Object { $_.Length | Should -Be 120 }

            Request-MMTuiConfirm $s 'Uninstall MMAlpha?' -Action {}
            $s.Confirm.Prompt | Should -Be 'WhatIf (nothing will change): Uninstall MMAlpha?'

            Mock Test-MMIsWindows { $true }
            Mock Test-MMIsAdmin { $false }
            Test-MMTuiNeedsElevation $s -Always | Should -BeTrue
            $script:MMTuiWhatIf = $true
            try { Test-MMTuiNeedsElevation $s -Always | Should -BeFalse }
            finally { $script:MMTuiWhatIf = $false }
        }
    }

    It 'Fits the output pane into the frame (<Width>x<Height>, <Mode>, running: <Running>)' -ForEach @(
        @{ Width = 120; Height = 30; Mode = 'list'; Running = $true }
        @{ Width = 70; Height = 14; Mode = 'list'; Running = $false }
        @{ Width = 120; Height = 30; Mode = 'details'; Running = $true }
        @{ Width = 50; Height = 10; Mode = 'list'; Running = $true }
    ) {
        $params = $_ + @{ Options = $TuiOptions }
        InModuleScope ModuleManager -Parameters $params {
            $s = New-MMTuiState -Options $Options
            Update-MMTuiRows $s; Update-MMTuiVisible $s
            $s.Mode = $Mode
            $s.Detail = $s.Rows[0]
            $s.LogOpen = $true
            $s.Log.Add(@{ Text = 'Updating 2 module(s)'; Style = 'Cyan' })
            foreach ($i in 1..30) { $s.Log.Add(@{ Text = "Line $i " + ('x' * 150); Style = $null }) }
            $s.Log.Add(@{ Text = 'ERROR: last line'; Style = 'Red' })
            if ($Running) {
                $s.Task = @{ Title = 'Updating 2 module(s)'; Started = [datetime]::UtcNow }
                $s.Progress = @{ Activity = 'Updating modules'; Status = '1 of 2: MMAlpha'; Percent = 50 }
            }
            $frame = Get-MMTuiFrame $s $Width $Height
            $plain = @(($frame -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", '') -split "`r`n")
            $plain.Count | Should -Be $Height
            $plain | ForEach-Object { $_.Length | Should -Be $Width }
            $frame | Should -Not -MatchExactly 'Header|Magenta|Selected|Dim\b|HelpBar'
            if ($Height -ge 14) {
                $text = $plain -join "`n"
                $text | Should -Match 'Output: Updating 2 module\(s\)'
                $text | Should -Match 'ERROR: last line'
                $s.ListHeight | Should -BeGreaterOrEqual 5
                if ($Running) { $text | Should -Match '50%  1 of 2: MMAlpha' }
            }
        }
    }

    It 'Scrolls the output pane back through earlier output' {
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $s = New-MMTuiState -Options $Options
            Update-MMTuiRows $s; Update-MMTuiVisible $s
            $s.LogOpen = $true
            $s.Log.Add(@{ Text = 'Title'; Style = $null })
            foreach ($i in 1..40) { $s.Log.Add(@{ Text = "Line $i"; Style = $null }) }
            $s.LogScroll = 1000
            $plain = (Get-MMTuiFrame $s 80 30) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", ''
            $plain | Should -Match 'Line 1\s'
            $plain | Should -Not -Match 'Line 40'
            $s.LogScroll | Should -Be (40 - $s.LogBody)
        }
    }

    It 'Shows module families, the repository check, and scrolls to keep the cursor in view' {
        Add-FakeFamily
        try {
            InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
                $s = New-MMTuiState -Options $Options
                Update-MMTuiRows $s
                foreach ($n in 'MMRoll.Core', 'MMRoll.Extra') { ($s.Rows | Where-Object Name -EQ $n).Status = 'UpdateAvailable' }
                ($s.Rows | Where-Object Name -EQ 'MMAlpha').Info.IsLoaded = $true
                Update-MMTuiVisible $s
                $s.Job = [pscustomobject]@{ Done = 3; Total = 9 }
                # Wide enough for the title bar and the repository check on its right.
                $plain = (Get-MMTuiFrame $s 120 20) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", ''
                $plain | Should -Match 'MMRoll \(\+2\)'
                $plain | Should -Match '2 updates'
                $plain | Should -Match 'Checking repositories 3/9'
                $plain | Should -Match 'MMAlpha \*'

                $s.Expanded['mmroll'] = $true
                Update-MMTuiVisible $s
                $plain = (Get-MMTuiFrame $s 110 20) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", ''
                $plain | Should -Match "$($script:MMGlyph.LastBranch) MMRoll\.Extra"

                # A short screen: moving to the end scrolls down, and back to the top scrolls up.
                Set-MMTuiCursor $s ($s.Visible.Count - 1)
                $null = Get-MMTuiFrame $s 110 8
                $s.Top | Should -BeGreaterThan 0
                Set-MMTuiCursor $s 0
                $null = Get-MMTuiFrame $s 110 8
                $s.Top | Should -Be 0
            }
        }
        finally { Reset-FakeModules }
    }

    It 'Sorts by status with rows of the same label together, updates by their kind' {
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $s = New-MMTuiState -Options $Options
            $s.Group = $false
            Update-MMTuiRows $s
            # Named so that sorting by name alone would mix the labels up.
            $status = @{ MMAlpha = 'UpToDate', $null; MMBeta = 'UpdateAvailable', 'Patch'; MMDependent = 'Held', $null; MMGamma = 'UpdateAvailable', 'Major' }
            foreach ($r in $s.Rows) {
                $r.Status = $status[$r.Name][0]
                $r | Add-Member -NotePropertyName UpdateType -NotePropertyValue $status[$r.Name][1] -Force
            }
            $s.Sort = [array]::IndexOf($s.Sorts, 'Status')
            Update-MMTuiVisible $s -Width 120

            @($s.Visible.Name) | Should -Be @('MMGamma', 'MMBeta', 'MMDependent', 'MMAlpha')
        }
    }

    It 'Shows the share of modules on their latest version once the check is done, if it fits' {
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $s = New-MMTuiState -Options $Options
            Update-MMTuiRows $s; Update-MMTuiVisible $s
            function TitleBar([int]$Width) { (((Get-MMTuiFrame $s $Width 15) -split "`r`n")[0]) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", '' }
            $status = @{ MMAlpha = 'UpdateAvailable'; MMBeta = 'NotInRepository'; MMDependent = 'UpToDate'; MMGamma = 'LocalNewer' }
            foreach ($r in $s.Rows) { $r.Status = $status[$r.Name] }

            # 2 of the 3 found are latest (newer than the repository counts); MMBeta isn't counted.
            TitleBar 120 | Should -Match ' 4 modules  \|  1 updates  \|  66% latest  \|  view: '

            # Not while checking, nor when there isn't room.
            $s.Job = [pscustomobject]@{ Done = 3; Total = 4 }
            TitleBar 120 | Should -Not -Match 'latest'
            $s.Job = $null
            TitleBar 60 | Should -Not -Match 'latest'

            # Nothing found, nothing to show.
            foreach ($r in $s.Rows) { $r.Status = 'Checking' }
            TitleBar 120 | Should -Not -Match 'latest'

            # Remotely, it follows the computer name and counts.
            foreach ($r in $s.Rows) { $r.Status = 'UpToDate' }
            $s.Remote = @{ Name = 'Server01' }
            TitleBar 120 | Should -Match 'ModuleManager on Server01  4 modules  \|  0 updates  \|  100% latest  \|  view: '
        }
    }

    It 'Says what kind of update is available, with major updates and their latest version in bold magenta' {
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $s = New-MMTuiState -Options $Options
            Update-MMTuiRows $s; Update-MMTuiVisible $s
            $type = @{ MMAlpha = 'Major'; MMBeta = 'Minor'; MMDependent = 'Patch'; MMGamma = $null }
            foreach ($r in $s.Rows) {
                $r.Status = 'UpdateAvailable'
                $r.Latest = '9.8.7'
                $r | Add-Member -NotePropertyName UpdateType -NotePropertyValue $type[$r.Name] -Force
            }
            $lines = @((Get-MMTuiFrame $s 120 15) -split "`r`n")
            function Line([string]$Name) { $lines | Where-Object { ($_ -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", '') -match " $Name\s" } }

            (Line MMAlpha) | Should -Match ([regex]::Escape("$($script:MMStyle.BoldMagenta)Major update"))
            (Line MMBeta) | Should -Match ([regex]::Escape("$($script:MMStyle.Yellow)Minor update"))
            (Line MMDependent) | Should -Match ([regex]::Escape("$($script:MMStyle.Yellow)Patch update"))
            # Not known (such as when the versions can't be compared): it just says there's an update.
            (Line MMGamma) | Should -Match ([regex]::Escape("$($script:MMStyle.Yellow)Update available"))

            # The latest version is coloured to match.
            (Line MMAlpha) | Should -Match ([regex]::Escape("$($script:MMStyle.BoldMagenta)9.8.7"))
            (Line MMBeta) | Should -Match ([regex]::Escape("$($script:MMStyle.Yellow)9.8.7"))
            (Line MMGamma) | Should -Match ([regex]::Escape("$($script:MMStyle.Yellow)9.8.7"))
        }
    }

    It 'Says it is scanning before the first scan has finished' {
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $s = New-MMTuiState -Options $Options
            $s.Scanning = $true
            $plain = (Get-MMTuiFrame $s 100 15) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", ''
            $plain | Should -Match 'Scanning installed modules\.\.\.'
            $plain | Should -Not -Match 'No modules match'
            $s.Remote = @{ Name = 'Server01' }
            $plain = (Get-MMTuiFrame $s 100 15) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", ''
            $plain | Should -Match 'Scanning installed modules on Server01\.\.\.'
        }
    }

    It 'Says when nothing matches, and shows the confirmation prompt' {
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $s = New-MMTuiState -Options $Options
            Update-MMTuiRows $s
            $s.Filter = 'no such module'
            Update-MMTuiVisible $s
            $s.Mode = 'confirm'
            $s.Confirm = @{ Prompt = 'Uninstall everything?'; ReturnMode = 'list' }
            $plain = (Get-MMTuiFrame $s 100 15) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", ''
            $plain | Should -Match 'No modules match'
            $plain | Should -Match 'Uninstall everything\? \[y/N\]'
        }
    }

    It 'Shows the details of a module, with selected and loaded versions' {
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $s = New-MMTuiState -Options $Options
            Update-MMTuiRows $s
            $row = $s.Rows | Where-Object Name -EQ 'MMAlpha'
            $row.Latest = '2.0.0'
            $row.Result = [pscustomobject]@{ Repository = 'PSGallery' }
            $installs = @($row.Info.Installations)
            $installs[1].IsLoaded = $true
            $s.Detail = $row
            $s.Mode = 'confirm'
            $s.Confirm = @{ Prompt = 'Uninstall MMAlpha 1.1.0?'; ReturnMode = 'details' }
            $s.DSelected[$installs[1].ModuleBase] = $true
            $s.DCursor = 3
            $plain = (Get-MMTuiFrame $s 120 9) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", ''
            $plain | Should -Match 'latest in PSGallery: 2\.0\.0'
            $plain | Should -Match '\(manual\)'
            $s.DTop | Should -BeGreaterThan 0
            $s.DCursor = 0
            $plain = (Get-MMTuiFrame $s 120 30) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", ''
            $plain | Should -Match '\[x\] 1\.1\.0'
            $plain | Should -Match 'yes'
            $s.DTop | Should -Be 0
        }
    }

    It 'Says on the help bar when U, X, M and O will act on the selection' {
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $s = New-MMTuiState -Options $Options
            Update-MMTuiRows $s; Update-MMTuiVisible $s
            function HelpBar { (((Get-MMTuiFrame $s 400 15) -split "`r`n")[-1]) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", '' }

            $bar = HelpBar
            $bar | Should -Match ' U update  X uninstall  M move scope  O remove old  '

            # A selected version: only X and M act on it.
            $alpha = $s.Rows | Where-Object Name -EQ 'MMAlpha'
            $s.DSelected[@($alpha.Info.Installations)[1].ModuleBase] = $true
            HelpBar | Should -Match ' U update  X uninstall selected  M move selected  O remove old  '

            # A selected module: all three do.
            $alpha.Selected = $true
            HelpBar | Should -Match ' U update selected  X uninstall selected  M move selected  O remove old from selected  '

            # The details view: X and M follow the version selection.
            $s.Mode = 'details'; $s.Detail = $alpha
            HelpBar | Should -Match ' X uninstall selected  M move selected '
            $s.DSelected = @{}
            HelpBar | Should -Match ' X uninstall  M move scope  O remove old '
        }
    }
    It 'Says on the help bar whether G will group or ungroup' {
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $s = New-MMTuiState -Options $Options
            Update-MMTuiRows $s; Update-MMTuiVisible $s
            $help = { @((Get-MMTuiFrame $s 250 25) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", '' -split "`r`n")[-1] }
            & $help | Should -Match 'G ungroup'
            $s.Group = $false
            & $help | Should -Match 'G group'
        }
    }
    Context 'Reclaimable column' {

        BeforeAll {
            InModuleScope ModuleManager {
                function script:Wait-Reclaim([hashtable]$State) {
                    $deadline = [datetime]::UtcNow.AddSeconds(60)
                    while (-not ($State.Reclaim -and $State.Reclaim.Done)) {
                        if ([datetime]::UtcNow -gt $deadline) { throw 'The Reclaimable column was never worked out.' }
                        $null = Update-MMTuiReclaimable $State
                        Start-Sleep -Milliseconds 20
                    }
                }
            }
        }

        BeforeEach {
            Reset-FakeModules
            Add-FakeFamily
        }

        AfterAll { Reset-FakeModules }

        It 'Leaves out modules in -Exclude, but counts their dependencies when working out what can be removed' {
            InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
                $all = New-MMTuiState -Options $Options
                Update-MMTuiRows $all
                $options = $Options.Clone()
                $options.Exclude = @('MMRoll', 'MMRoll.Extra', 'MMA*')
                $s = New-MMTuiState -Options $options
                Update-MMTuiRows $s
                $s.Rows.Name | Should -Not -Contain 'MMRoll'
                $s.Rows.Name | Should -Not -Contain 'MMAlpha'
                $s.Rows.Name | Should -Contain 'MMRoll.Core'

                foreach ($state in $all, $s) { $state.Group = $false; $state.View = 2; Update-MMTuiVisible $state; Wait-Reclaim $state }
                # MMRoll needs MMRoll.Core 1.0.0 and 2.0.0, so leaving MMRoll out of the list doesn't make them removable.
                Get-MMTuiReclaimText $s ($s.Rows | Where-Object Name -EQ 'MMRoll.Core') |
                    Should -Be (Get-MMTuiReclaimText $all ($all.Rows | Where-Object Name -EQ 'MMRoll.Core'))
            }
        }

        It 'Shows in the Multiple versions view what removing old versions would free, once it is worked out' {
            InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
                $s = New-MMTuiState -Options $Options
                Update-MMTuiRows $s
                $s.Group = $false
                $s.View = 2
                Update-MMTuiVisible $s
                $plain = @((Get-MMTuiFrame $s 120 25) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", '' -split "`r`n")
                ($plain | Where-Object { $_ -match '^\s+Name\b' }) | Should -Match 'Reclaimable'
                ($plain | Where-Object { $_ -match 'MMAlpha' }) | Should -Match '\.\.\.'

                # Worked out in the background: nothing until it's done.
                Update-MMTuiReclaimable $s | Should -BeFalse
                $s.Reclaim.Done | Should -BeFalse
                Get-MMTuiReclaimText $s ($s.Rows | Where-Object Name -EQ 'MMAlpha') | Should -Be '...'
                Wait-Reclaim $s
                Update-MMTuiReclaimable $s | Should -BeFalse

                $alpha = $s.Rows | Where-Object Name -EQ 'MMAlpha'
                $bytes = 0L; foreach ($i in @($alpha.Info.Installations | Select-Object -Skip 1)) { $bytes += Get-MMFolderSize $i.ModuleBase }
                Get-MMTuiReclaimText $s $alpha | Should -Be (Format-MMSize $bytes)
                $plain = @((Get-MMTuiFrame $s 120 25) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", '' -split "`r`n")
                $plain | ForEach-Object { $_.Length | Should -Be 120 }
                ($plain | Where-Object { $_ -match 'MMAlpha' }) | Should -Match ([regex]::Escape((Format-MMSize $bytes)) + '\s+\S')

                # Removing the old versions of the family frees MMRoll.Core 1.0.0, but MMRoll 2.0.0 still pins 2.0.0.
                $core = $s.Rows | Where-Object Name -EQ 'MMRoll.Core'
                $coreOld = @($core.Info.Installations | Where-Object Version -EQ '1.0.0')[0]
                Get-MMTuiReclaimText $s $core | Should -Be (Format-MMSize (Get-MMFolderSize $coreOld.ModuleBase))
                # A module with only one version frees nothing.
                Get-MMTuiReclaimText $s ($s.Rows | Where-Object Name -EQ 'MMGamma') | Should -Be ''
            }
        }

        It 'Adds up a collapsed family' {
            InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
                $s = New-MMTuiState -Options $Options
                Update-MMTuiRows $s
                $s.View = 2
                Update-MMTuiVisible $s
                Wait-Reclaim $s
                $roll = $s.Rows | Where-Object Name -EQ 'MMRoll'
                $roll.Children.Count | Should -BeGreaterThan 0
                # Expanded, each row shows its own; collapsed, the family's row adds them up.
                Get-MMTuiReclaimText $s $roll | Should -Be (Format-MMSize $s.Sizes[$s.Reclaim.ByName['mmroll'][0]])
                $roll.Open = $false
                $total = 0L
                foreach ($b in @($s.Reclaim.ByName['mmroll']) + @($s.Reclaim.ByName['mmroll.core'])) { $total += $s.Sizes[$b] }
                Get-MMTuiReclaimText $s $roll | Should -Be (Format-MMSize $total)
            }
        }

        It 'Is left out of the other views, and of narrow screens' {
            InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
                $s = New-MMTuiState -Options $Options
                Update-MMTuiRows $s; Update-MMTuiVisible $s
                Update-MMTuiReclaimable $s | Should -BeFalse
                $s.Reclaim | Should -BeNullOrEmpty
                (Get-MMTuiFrame $s 120 25) | Should -Not -Match 'Reclaimable'
                $s.View = 2
                Update-MMTuiVisible $s
                (Get-MMTuiFrame $s 90 25) | Should -Not -Match 'Reclaimable'
            }
        }

        It 'Sorts by Reclaimable, least first then most first, from S or its heading, only while the column shows' {
            InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
                function Press($c) { Invoke-MMTuiKey -State $s -Key ([ConsoleKeyInfo]::new($c, [ConsoleKey]::S, $false, $false, $false)); Update-MMTuiVisible $s -IfChanged }
                $s = New-MMTuiState -Options $Options
                Update-MMTuiRows $s
                $s.Group = $false
                $null = Get-MMTuiFrame $s 120 25
                Update-MMTuiVisible $s

                # The All view has no Reclaimable column, so S goes round without it.
                $seen = foreach ($n in 1..$s.Sorts.Count) { Press 's'; $s.Sorts[$s.Sort] }
                $seen | Should -Not -Contain 'Reclaimable'

                # In the Multiple versions view, S gets to it, and so does a click on its heading.
                $s.View = 2; $s.Sort = 0
                Update-MMTuiVisible $s
                $seen = foreach ($n in 1..$s.Sorts.Count) { Press 's'; $s.Sorts[$s.Sort] }
                $seen | Should -Contain 'Reclaimable'
                $s.Sort = 0
                $header = ((((Get-MMTuiFrame $s 120 25) -split "`r`n")[1]) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", '')
                Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $header.IndexOf('Reclaimable') + 1; Y = 1 })
                $s.Sorts[$s.Sort] | Should -Be 'Reclaimable'

                # Modules still being worked out go last; once it's all known, least first, and
                # most first after a second click.
                Update-MMTuiVisible $s
                $known = @($s.Visible | ForEach-Object { $null -ne (Get-MMTuiReclaimSize $s $_) })
                $known | Should -Be @($known | Sort-Object -Descending)
                Wait-Reclaim $s
                Update-MMTuiVisible $s -IfChanged
                $bytes = @($s.Visible | ForEach-Object { Get-MMTuiReclaimSize $s $_ })
                $bytes | Should -Be @($bytes | Sort-Object)
                Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $header.IndexOf('Reclaimable') + 1; Y = 1 })
                $s.SortDescending | Should -BeTrue
                Update-MMTuiVisible $s -IfChanged
                $bytes = @($s.Visible | ForEach-Object { Get-MMTuiReclaimSize $s $_ })
                $bytes | Should -Be @($bytes | Sort-Object -Descending)
                $s.Visible[0].Name | Should -Be 'MMAlpha'
                ((((Get-MMTuiFrame $s 120 25) -split "`r`n")[1]) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", '') |
                    Should -Match "Reclaimable $([regex]::Escape($script:MMSortGlyph.Descending)) Status"

                # Leaving the view, or a screen too narrow for the column, shows the list by name,
                # A to Z, and going back, or widening it, sorts by Reclaimable again, most first.
                $up = [regex]::Escape($script:MMSortGlyph.Ascending); $down = [regex]::Escape($script:MMSortGlyph.Descending)
                function Get-Plain([int]$Width) { ((Get-MMTuiFrame $s $Width 25) -split "`r`n")[0..1] -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", '' }
                function Test-ByName { @($s.Visible | ForEach-Object Name) | Should -Be @($s.Visible | Sort-Object Name | ForEach-Object Name) }
                function Test-ByReclaim { $s.Visible[0].Name | Should -Be 'MMAlpha' }

                $s.View = 0
                Update-MMTuiVisible $s -IfChanged
                Test-ByName
                $plain = Get-Plain 120
                $plain[0] | Should -Match "sort: Name $up"
                $plain[1] | Should -Match "Name $up"
                $s.View = 2
                Update-MMTuiVisible $s -IfChanged
                Test-ByReclaim
                (Get-Plain 120)[0] | Should -Match "sort: Reclaimable $down"

                # As Show-ModuleManager does when the console is resized: sort for the new width.
                Update-MMTuiVisible $s -IfChanged -Width 90
                Test-ByName
                (Get-Plain 90)[0] | Should -Match "sort: Name $up"
                Update-MMTuiVisible $s -IfChanged -Width 120
                Test-ByReclaim
                (Get-Plain 120)[0] | Should -Match "sort: Reclaimable $down"

                # While it shows by name, a click on Name reverses that, and S goes on to Status.
                $null = Get-Plain 90
                Update-MMTuiVisible $s -IfChanged
                $header = (Get-Plain 90)[1]
                Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $header.IndexOf('Name'); Y = 1 })
                $s.Sorts[$s.Sort] | Should -Be 'Name'
                $s.SortDescending | Should -BeTrue
                $s.Sort = [array]::IndexOf($s.Sorts, 'Reclaimable')
                Press 's'
                $s.Sorts[$s.Sort] | Should -Be 'Status'
                $s.SortDescending | Should -BeFalse
            }
        }
        It 'Is worked out again after a rescan' {
            InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
                $s = New-MMTuiState -Options $Options
                Update-MMTuiRows $s
                $s.View = 2
                Wait-Reclaim $s
                Update-MMTuiRows $s
                $s.Reclaim | Should -BeNullOrEmpty

                # A rescan while it's still being worked out stops it.
                $null = Update-MMTuiReclaimable $s
                $ps = $s.Reclaim.PowerShell
                $ps | Should -Not -BeNullOrEmpty
                Update-MMTuiRows $s
                $s.Reclaim | Should -BeNullOrEmpty
                $ps.InvocationStateInfo.State | Should -BeIn 'Stopped', 'Completed', 'Failed'
            }
        }
    }
}

Describe 'Write-MMTuiFrame' {

    It 'Draws the whole screen first, then only the lines that changed, and again in full after a resize' {
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $script:written = [System.Collections.Generic.List[string]]::new()
            $script:size = @{ Width = 100; Height = 20 }
            Mock Write-MMConsole { $script:written.Add($Text) }
            Mock Get-MMConsoleSize { $script:size }
            $E = [char]27
            $s = New-MMTuiState -Options $Options
            Update-MMTuiRows $s; Update-MMTuiVisible $s

            Write-MMTuiFrame $s
            $script:written[0] | Should -Match ([regex]::Escape("$E[2J"))
            $script:written[0] | Should -Match 'MMAlpha'

            # Nothing changed: nothing is written.
            Write-MMTuiFrame $s
            $script:written.Count | Should -Be 1

            # Only the status line changed (the second-last line).
            Set-MMTuiMessage $s 'Something happened'
            Write-MMTuiFrame $s
            $script:written.Count | Should -Be 2
            $script:written[1] | Should -Not -Match ([regex]::Escape("$E[2J"))
            $script:written[1] | Should -Match ([regex]::Escape("$E[19;1H"))
            $script:written[1] | Should -Match 'Something happened'
            $script:written[1] | Should -Not -Match 'MMAlpha'
            $script:written[1] | Should -Match ([regex]::Escape("$E[?2026h"))

            $script:size = @{ Width = 90; Height = 20 }
            Write-MMTuiFrame $s
            $script:written[2] | Should -Match ([regex]::Escape("$E[2J"))
            $script:written[2] | Should -Match 'MMAlpha'
        }
    }
}
