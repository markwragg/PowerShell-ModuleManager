BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
    Reset-FakeModules
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'ConvertFrom-MMTuiMouseSequence' {

    It 'Reads <Text> as <Button> at <X>,<Y>' -ForEach @(
        @{ Text = '[<0;10;5M'; Button = 'Left'; X = 9; Y = 4 }
        @{ Text = '[<2;1;1M'; Button = 'Right'; X = 0; Y = 0 }
        @{ Text = '[<1;3;4M'; Button = 'Middle'; X = 2; Y = 3 }
        @{ Text = '[<64;20;7M'; Button = 'WheelUp'; X = 19; Y = 6 }
        @{ Text = '[<65;20;7M'; Button = 'WheelDown'; X = 19; Y = 6 }
        @{ Text = '[<16;10;5M'; Button = 'Left'; X = 9; Y = 4 }
        @{ Text = '[<0;10;5m'; Button = 'None'; X = 9; Y = 4 }
        @{ Text = '[<32;10;5M'; Button = 'None'; X = 9; Y = 4 }
        # The older format: 32 + button, then 33 + column and row
        @{ Text = "[M $([char](33 + 85))$([char](33 + 4))"; Button = 'Left'; X = 85; Y = 4 }
        @{ Text = "[M`"$([char](33 + 2))$([char](33 + 3))"; Button = 'Right'; X = 2; Y = 3 }
        @{ Text = "[M`$!!"; Button = 'Left'; X = 0; Y = 0 }    # 4 is Shift
        @{ Text = "[M#xy"; Button = 'None'; X = 87; Y = 88 }  # release
        @{ Text = "[M``!!"; Button = 'WheelUp'; X = 0; Y = 0 }
        @{ Text = "[Ma!!"; Button = 'WheelDown'; X = 0; Y = 0 }
    ) {
        InModuleScope ModuleManager -Parameters $_ {
            $m = ConvertFrom-MMTuiMouseSequence $Text
            $m.Button | Should -Be $Button
            $m.X | Should -Be $X
            $m.Y | Should -Be $Y
        }
    }

    It 'Returns nothing for text that is not a mouse report (<Text>)' -ForEach @(
        @{ Text = '' }
        @{ Text = '[A' }
        @{ Text = '[<0;10M' }
        @{ Text = 'q' }
    ) {
        InModuleScope ModuleManager -Parameters $_ { ConvertFrom-MMTuiMouseSequence $Text | Should -BeNullOrEmpty }
    }
}

Describe 'ConvertTo-MMTuiKeyInfo' {

    It 'Returns the key press for <Name>' -ForEach @(
        @{ Name = 'Space'; Key = 'Spacebar'; Char = ' ' }
        @{ Name = 'Enter'; Key = 'Enter'; Char = "`r" }
        @{ Name = 'Esc'; Key = 'Escape'; Char = [string][char]27 }
        @{ Name = '/'; Key = 'Oem2'; Char = '/' }
        @{ Name = 'U'; Key = 'U'; Char = 'u' }
        @{ Name = 'y'; Key = 'Y'; Char = 'y' }
    ) {
        InModuleScope ModuleManager -Parameters $_ {
            $k = ConvertTo-MMTuiKeyInfo $Name
            $k.Key | Should -Be $Key
            [string]$k.KeyChar | Should -BeExactly $Char
        }
    }

    It 'Returns nothing for Up/Dn' {
        InModuleScope ModuleManager { ConvertTo-MMTuiKeyInfo 'Up/Dn' | Should -BeNullOrEmpty }
    }
}

Describe 'Read-MMTuiNextInput' {

    It 'Returns keys read while looking for a mouse report first, in order' {
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $s = New-MMTuiState -Options $Options
            $a = [ConsoleKeyInfo]::new('a', [ConsoleKey]::A, $false, $false, $false)
            $b = [ConsoleKeyInfo]::new('b', [ConsoleKey]::B, $false, $false, $false)
            $s.PendingKeys.Enqueue($a); $s.PendingKeys.Enqueue($b)
            (Read-MMTuiNextInput $s).KeyChar | Should -Be 'a'
            (Read-MMTuiNextInput $s).KeyChar | Should -Be 'b'
        }
    }
}

Describe 'Read-MMTuiInput' {

    BeforeAll {
        # Raw input for Read-MMTuiNextInput to return: keys as characters (or ConsoleKey names, such
        # as DownArrow), and $null between batches, as when nothing more is waiting.
        function Set-RawInput([object[]]$Item) {
            $s.TestRaw = [System.Collections.Generic.Queue[object]]::new()
            foreach ($i in $Item) {
                if ($i -is [string] -and $i.Length -gt 1) { $i = [ConsoleKeyInfo]::new([char]0, [ConsoleKey]$i, $false, $false, $false) }
                elseif ($i -is [string] -and $i -eq "`r") { $i = [ConsoleKeyInfo]::new("`r", [ConsoleKey]::Enter, $false, $false, $false) }
                elseif ($i -is [string]) { $i = [ConsoleKeyInfo]::new([char]$i, [ConsoleKey]::A, $false, $false, $false) }
                $s.TestRaw.Enqueue($i)
            }
        }
        # Everything Read-MMTuiInput returns until the raw input runs out (two $nulls in a row).
        function Read-All($State) {
            InModuleScope ModuleManager -Parameters @{ S = $State } {
                $empty = 0
                while ($empty -lt 2) {
                    $r = Read-MMTuiInput $S
                    if ($null -eq $r) { $empty++; continue }
                    $empty = 0
                    if ($r -is [ConsoleKeyInfo]) { if ($r.KeyChar -ne [char]0) { "$($r.KeyChar)" } else { "$($r.Key)" } } else { "mouse:$($r.Button)" }
                }
            }
        }
    }

    BeforeEach {
        Mock -ModuleName ModuleManager Read-MMTuiNextInput { if ($State.TestRaw.Count) { $State.TestRaw.Dequeue() } }
        $s = InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } { New-MMTuiState -Options $Options }
    }

    It 'Passes on keys typed one at a time, a held-down key, and arrow keys that queued up' {
        Set-RawInput 'x', $null, 'y', $null, 'j', 'j', 'j', $null, 'DownArrow', 'DownArrow', 'UpArrow', $null
        Read-All $s | Should -Be @('x', 'y', 'j', 'j', 'j', 'DownArrow', 'DownArrow', 'UpArrow')
        $s.Message | Should -Not -Match 'pasted'
    }

    It 'Ignores pasted text, and keys that follow it straight away, but not mouse events' {
        $click = [pscustomobject]@{ PSTypeName = 'ModuleManager.TuiMouse'; Button = 'Right'; X = 1; Y = 1 }
        Set-RawInput $click, 'x', 'y', "`r", $null, 'y', $null
        Read-All $s | Should -Be @('mouse:Right')
        $s.Message | Should -Match 'Ignored pasted text \(4 key'
        $s.Redraw | Should -BeTrue

        # Once the paste has finished, keys are handled again.
        $s.PasteUntil = [datetime]::UtcNow.AddSeconds(-1)
        Set-RawInput 'x', $null
        Read-All $s | Should -Be @('x')
    }

    It 'Ignores more than one key at once while a confirmation is showing, even the same key' {
        $s.Mode = 'confirm'
        Set-RawInput 'y', 'y', $null
        Read-All $s | Should -BeNullOrEmpty
        $s.PasteUntil = $null
        Set-RawInput 'y', $null
        Read-All $s | Should -Be @('y')
    }

    It 'Keeps the characters of text pasted into the filter, but not Enter, Esc and the like' {
        $s.Mode = 'filter'
        Set-RawInput 'a', 'z', "`r", 'Escape', 'x', $null
        Read-All $s | Should -Be @('a', 'z', 'x')
        $s.Message | Should -Not -Match 'pasted'
    }
}

Describe 'Invoke-MMTuiMouse' {

    BeforeAll {
        # A list state drawn at 120x25: the title is row 0, the column headers row 1, and modules
        # from row 2 (MMAlpha, MMBeta, MMDependent, MMGamma).
        function New-TestState([int]$Height = 25) {
            InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions; Height = $Height } {
                $s = New-MMTuiState -Options $Options
                Update-MMTuiRows $s; Update-MMTuiVisible $s
                $null = Get-MMTuiFrame $s 120 $Height
                $s
            }
        }
    }

    It 'Moves the cursor to a clicked row, and opens the details on a double-click' {
        $s = New-TestState
        InModuleScope ModuleManager -Parameters @{ s = $s } {
            function Click($x, $y) { Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $x; Y = $y }) }
            Click 20 4
            $s.Cursor | Should -Be 2
            $s.CurrentName | Should -Be 'MMDependent'
            $s.Mode | Should -Be 'list'
            Click 20 3
            $s.Cursor | Should -Be 1
            $s.Mode | Should -Be 'list'
            Click 25 3
            $s.Mode | Should -Be 'details'
            $s.Detail.Name | Should -Be 'MMBeta'

            # Below the last module, and other buttons, do nothing.
            $s.Mode = 'list'
            Click 20 10
            $s.Cursor | Should -Be 1
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Right'; X = 20; Y = 2 })
            $s.Cursor | Should -Be 1
        }
    }

    It 'Does not treat clicks on different rows, or too far apart, as a double-click' {
        $s = New-TestState
        InModuleScope ModuleManager -Parameters @{ s = $s } {
            function Click($x, $y) { Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $x; Y = $y }) }
            Click 20 2
            $s.LastClick.Time = [datetime]::UtcNow.AddSeconds(-1)
            Click 20 2
            $s.Mode | Should -Be 'list'
        }
    }

    It 'Selects and deselects a row with its [ ] box, without moving down' {
        $s = New-TestState
        InModuleScope ModuleManager -Parameters @{ s = $s } {
            function Click($x, $y) { Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $x; Y = $y }) }
            Click 2 3
            ($s.Rows | Where-Object Selected).Name | Should -Be 'MMBeta'
            $s.Cursor | Should -Be 1
            Click 2 3
            @($s.Rows | Where-Object Selected).Count | Should -Be 0
            $s.Mode | Should -Be 'list'
        }
    }

    It 'Sorts by the clicked column header' {
        $s = New-TestState
        InModuleScope ModuleManager -Parameters @{ s = $s } {
            function Click($x, $y) { Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $x; Y = $y }) }
            $plain = (((Get-MMTuiFrame $s 120 25) -split "`r`n")[1]) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", ''
            Click ($plain.IndexOf('Status') + 2) 1
            $s.Sorts[$s.Sort] | Should -Be 'Status'
            Click ($plain.IndexOf('Scope')) 1
            $s.Sorts[$s.Sort] | Should -Be 'Scope'
            Click ($plain.IndexOf('#')) 1
            $s.Sorts[$s.Sort] | Should -Be 'Versions'
            Click ($plain.IndexOf('Name')) 1
            $s.Sorts[$s.Sort] | Should -Be 'Name'
            Click ($plain.IndexOf('Installed')) 1
            $s.Sorts[$s.Sort] | Should -Be 'Name'
        }
    }

    It 'Sorts ascending first, reverses on a second click, and shows the direction with an arrow' {
        $s = New-TestState
        InModuleScope ModuleManager -Parameters @{ s = $s } {
            $up = $script:MMSortGlyph.Ascending; $down = $script:MMSortGlyph.Descending
            function Click($x, $y) { Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $x; Y = $y }); Update-MMTuiVisible $s }
            function Get-Line([int]$n) { (((Get-MMTuiFrame $s 120 25) -split "`r`n")[$n]) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", '' }
            Update-MMTuiVisible $s
            $names = @($s.Visible | ForEach-Object Name)
            Get-Line 1 | Should -Match "Name $up "
            Get-Line 0 | Should -Match "sort: Name $up"

            Click ((Get-Line 1).IndexOf('Name')) 1
            $s.SortDescending | Should -BeTrue
            @($s.Visible | ForEach-Object Name) | Should -Be @($names | Sort-Object -Descending)
            Get-Line 1 | Should -Match "Name $down "
            Get-Line 0 | Should -Match "sort: Name $down"

            # Another column starts ascending, and only it has the arrow.
            Click ((Get-Line 1).IndexOf('Scope')) 1
            $s.Sorts[$s.Sort] | Should -Be 'Scope'
            $s.SortDescending | Should -BeFalse
            $header = Get-Line 1
            $header | Should -Match "Scope $up"
            $header | Should -Not -Match "Name [$up$down]"

            # A right-aligned header keeps its width and the space after it.
            Click $header.IndexOf('#') 1
            $header = Get-Line 1
            $header | Should -Match "#$up Scope"
            $header.Length | Should -Be (Get-Line 2).Length
            Click $header.IndexOf('#') 1
            Get-Line 1 | Should -Match "#$down Scope"
            $counts = @($s.Visible | ForEach-Object { $_.Info.VersionCount })
            $counts | Should -Be @($counts | Sort-Object -Descending)

            # S goes to the next sort, ascending.
            Invoke-MMTuiKey -State $s -Key ([ConsoleKeyInfo]::new('s', [ConsoleKey]::S, $false, $false, $false))
            $s.Sorts[$s.Sort] | Should -Be 'Scope'
            $s.SortDescending | Should -BeFalse
        }
    }

    It 'Cycles the view and sort clicked in the title bar, only in the list' {
        $s = New-TestState
        InModuleScope ModuleManager -Parameters @{ s = $s } {
            function Click($x) { Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $x; Y = 0 }) }
            $plain = (((Get-MMTuiFrame $s 120 25) -split "`r`n")[0]) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", ''
            Click ($plain.IndexOf('view:') + 7)
            $s.View | Should -Be 1
            Click ($plain.IndexOf('sort:'))
            $s.Sort | Should -Be 1
            # The | before them, and the module count, aren't clickable.
            Click ($plain.IndexOf('view:') - 3)
            Click 20
            $s.View | Should -Be 1
            $s.Sort | Should -Be 1

            $s.Detail = $s.Visible[0]
            $s.Mode = 'details'
            $null = Get-MMTuiFrame $s 120 25
            Click ($plain.IndexOf('sort:'))
            $s.Sort | Should -Be 1
            $s.Mode | Should -Be 'details'
        }
    }

    It 'Puts view:, sort: and scope: in the right place with a remote name and the % latest (<Case>)' -ForEach @(
        @{ Case = 'remote'; Remote = $true }
        @{ Case = 'local'; Remote = $false }
    ) {
        $s = New-TestState
        InModuleScope ModuleManager -Parameters @{ s = $s; Remote = $Remote } {
            if ($Remote) { $s.Remote = @{ Name = 'Server01' } }
            $s.Rows[0].Status = 'UpToDate'
            $plain = (((Get-MMTuiFrame $s 200 25) -split "`r`n")[0]) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", ''
            $plain | Should -Match 'latest'
            foreach ($hit in $s.Layout.Title) {
                $plain.Substring($hit.Start) | Should -Match '^(view|sort|scope):'
            }
            $s.Layout.Title.Count | Should -Be 3
            # Clicking scope: cycles it, as C does.
            $scope = $s.Layout.Title | Where-Object { $plain.Substring($_.Start) -match '^scope:' }
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $scope.Start + 1; Y = 0 })
            $s.InScope | Should -Not -Be 0
        }
    }

    It 'Presses the key clicked in the help bar' {
        $s = New-TestState
        InModuleScope ModuleManager -Parameters @{ s = $s } {
            # Wide enough for the whole help bar
            $plain = (((Get-MMTuiFrame $s 200 25) -split "`r`n")[-1]) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", ''
            # On the key, and on what it does
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $plain.IndexOf(' V view') + 1; Y = 24 })
            $s.View | Should -Be 1
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $plain.IndexOf(' V view') + 5; Y = 24 })
            $s.View | Should -Be 2
            # Up/Dn isn't a key to press
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = 2; Y = 24 })
            $s.Mode | Should -Be 'list'
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $plain.IndexOf(' / filter') + 1; Y = 24 })
            $s.Mode | Should -Be 'filter'
        }
    }

    It 'Answers a confirmation only when an answer is clicked' {
        $s = New-TestState
        InModuleScope ModuleManager -Parameters @{ s = $s } {
            $script:answer = $null
            Request-MMTuiConfirm $s 'Go?' -Choices 'yf' -Action { param($State, $Data, $Choice) $script:answer = $Choice }
            $frame = @((Get-MMTuiFrame $s 200 25) -split "`r`n") -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", ''
            $plain = $frame[-2]
            $plain | Should -Match '^ Go\? \[y/f/N\]'
            # Elsewhere on the screen, or between the answers: ignored
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = 20; Y = 2 })
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $plain.IndexOf('/'); Y = 23 })
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $frame[-1].IndexOf(' V view') + 1; Y = 24 })
            $s.Mode | Should -Be 'confirm'
            $s.View | Should -Be 0
            $s.Cursor | Should -Be 0
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $plain.IndexOf('f'); Y = 23 })
            $s.Mode | Should -Be 'list'
            $script:answer | Should -Be 'f'

            Request-MMTuiConfirm $s 'Go?' -Action { param($State) $script:answer = 'yes' }
            $null = Get-MMTuiFrame $s 200 25
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $plain.IndexOf('['); Y = 23 }) # the [ before y
            $s.Mode | Should -Be 'confirm'
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = $plain.IndexOf('[') + 3; Y = 23 }) # N
            $s.Message | Should -Be 'Cancelled.'
            $script:answer | Should -Be 'f'
        }
    }

    It 'Applies the filter being typed before handling a click' {
        $s = New-TestState
        InModuleScope ModuleManager -Parameters @{ s = $s } {
            $s.Mode = 'filter'; $s.Filter = 'MM'
            Update-MMTuiVisible $s
            $null = Get-MMTuiFrame $s 120 25
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = 20; Y = 3 })
            $s.Mode | Should -Be 'list'
            $s.Filter | Should -Be 'MM'
            $s.Cursor | Should -Be 1
        }
    }

    It 'Scrolls the list with the wheel, keeping the cursor on screen' {
        # 7 rows high leaves room for 3 of the 4 modules, so scrolling down by 3 stops at the last screenful.
        $s = New-TestState -Height 7
        InModuleScope ModuleManager -Parameters @{ s = $s } {
            $s.Layout.ListRows | Should -Be 3
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'WheelDown'; X = 20; Y = 3 })
            $s.Top | Should -Be 1
            $s.Cursor | Should -Be 1
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'WheelUp'; X = 20; Y = 3 })
            $s.Top | Should -Be 0
            $s.Cursor | Should -Be 1
        }
    }

    It 'Scrolls the output pane when the pointer is over it' {
        $s = New-TestState -Height 30
        InModuleScope ModuleManager -Parameters @{ s = $s } {
            $s.Log.Add(@{ Text = 'Title'; Style = $null })
            for ($i = 0; $i -lt 40; $i++) { $s.Log.Add(@{ Text = "line $i"; Style = $null }) }
            $s.LogOpen = $true
            $null = Get-MMTuiFrame $s 120 30
            $s.Layout.LogRows | Should -BeGreaterThan 0
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'WheelUp'; X = 20; Y = $s.Layout.LogTop + 2 })
            $s.LogScroll | Should -Be 3
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'WheelDown'; X = 20; Y = $s.Layout.LogTop + 2 })
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'WheelDown'; X = 20; Y = $s.Layout.LogTop + 2 })
            $s.LogScroll | Should -Be 0
        }
    }

    It 'Scrolls and hides the output pane from the keys in its header, and hides it with a right-click' {
        $s = New-TestState -Height 30
        InModuleScope ModuleManager -Parameters @{ s = $s } {
            $s.Log.Add(@{ Text = 'Title'; Style = $null })
            for ($i = 0; $i -lt 40; $i++) { $s.Log.Add(@{ Text = "line $i"; Style = $null }) }
            function Open { $s.LogOpen = $true; $null = Get-MMTuiFrame $s 120 30 }
            function Mouse($button, $x, $y) { Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = $button; X = $x; Y = $y }) }
            Open
            $header = (((Get-MMTuiFrame $s 120 30) -split "`r`n")[$s.Layout.LogTop]) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", ''
            $header | Should -Match '\[ \] scroll  L/Esc hide $'

            Mouse Left $header.IndexOf('[ ]') $s.Layout.LogTop
            $s.LogScroll | Should -BeGreaterThan 0
            Mouse Left ($header.IndexOf('[ ]') + 2) $s.Layout.LogTop
            $s.LogScroll | Should -Be 0
            # 'scroll', the title and the output itself don't do anything.
            Mouse Left ($header.IndexOf('scroll') + 1) $s.Layout.LogTop
            Mouse Left 3 $s.Layout.LogTop
            Mouse Left 3 ($s.Layout.LogTop + 3)
            $s.LogOpen | Should -BeTrue
            $s.Cursor | Should -Be 0
            Mouse Left ($header.IndexOf('Esc')) $s.Layout.LogTop
            $s.LogOpen | Should -BeFalse

            # Right-click over the pane, or anywhere in the list
            Open; Mouse Right 20 ($s.Layout.LogTop + 2)
            $s.LogOpen | Should -BeFalse
            Open; Mouse Right 20 3
            $s.LogOpen | Should -BeFalse
            $s.Mode | Should -Be 'list'

            # In the details view, over the pane it hides the pane; elsewhere it goes back.
            $s.Detail = $s.Visible[0]; $s.Mode = 'details'
            Open; Mouse Right 20 ($s.Layout.LogTop + 2)
            $s.LogOpen | Should -BeFalse
            $s.Mode | Should -Be 'details'
            Open; Mouse Right 20 3
            $s.LogOpen | Should -BeTrue
            $s.Mode | Should -Be 'list'
        }
    }

    It 'Moves to, selects and scrolls through versions in the details view' {
        $s = New-TestState
        InModuleScope ModuleManager -Parameters @{ s = $s } {
            $s.Detail = $s.Visible[0]
            $s.Mode = 'details'
            $null = Get-MMTuiFrame $s 120 25
            $count = @($s.Detail.Info.Installations).Count
            $count | Should -BeGreaterThan 2
            $top = $s.Layout.DetailTop
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = 20; Y = $top + 2 })
            $s.DCursor | Should -Be 2
            $s.DSelected.Count | Should -Be 0
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = 2; Y = $top + 1 })
            $s.DCursor | Should -Be 1
            $s.DSelected.ContainsKey($s.Detail.Info.Installations[1].ModuleBase) | Should -BeTrue
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = 20; Y = $top + $count })
            $s.DCursor | Should -Be 1
            $s.Mode | Should -Be 'details'

            $null = Get-MMTuiFrame $s 120 9
            $s.Layout.DetailRows | Should -BeLessThan $count
            Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'WheelDown'; X = 20; Y = $top })
            $s.DTop | Should -Be ($count - $s.Layout.DetailRows)
            $s.DCursor | Should -BeGreaterOrEqual $s.DTop
        }
    }

    It 'Goes back from the details with a right-click, and ignores it elsewhere' {
        $s = New-TestState
        InModuleScope ModuleManager -Parameters @{ s = $s } {
            function RightClick { Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Right'; X = 20; Y = 3 }) }
            # In the list it would be Esc, which clears the selection: it does nothing instead.
            $s.Rows[0].Selected = $true
            RightClick
            $s.Rows[0].Selected | Should -BeTrue
            $s.Mode | Should -Be 'list'

            $s.Detail = $s.Visible[0]
            $s.Mode = 'details'
            $null = Get-MMTuiFrame $s 120 25
            RightClick
            $s.Mode | Should -Be 'list'
            $s.Rows[0].Selected | Should -BeTrue

            # It doesn't answer (or cancel) a confirmation.
            $s.Mode = 'details'
            Request-MMTuiConfirm $s 'Go?' -Action { }
            $null = Get-MMTuiFrame $s 120 25
            RightClick
            $s.Mode | Should -Be 'confirm'
        }
    }

    Context 'Module families' {

        BeforeAll {
            Reset-FakeModules
            Add-FakeFamily
        }

        AfterAll { Reset-FakeModules }

        It 'Expands and collapses a family from its arrow' {
            $s = New-TestState
            InModuleScope ModuleManager -Parameters @{ s = $s } {
                $index = [array]::IndexOf(@($s.Visible.Name), 'MMRoll')
                $y = $s.Layout.ListTop + $index
                Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = 4; Y = $y })
                Update-MMTuiVisible $s
                $s.Visible.Name | Should -Contain 'MMRoll.Core'
                $s.Mode | Should -Be 'list'
                $null = Get-MMTuiFrame $s 120 25
                Invoke-MMTuiMouse $s ([pscustomobject]@{ Button = 'Left'; X = 5; Y = $y })
                Update-MMTuiVisible $s
                $s.Visible.Name | Should -Not -Contain 'MMRoll.Core'
                $s.Mode | Should -Be 'list'
            }
        }
    }
}
