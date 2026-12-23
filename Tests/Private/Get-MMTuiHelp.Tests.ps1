BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
    Reset-FakeModules
}

AfterAll { Clear-MMTestEnvironment }

Describe 'The terminal UI help screen' {

    BeforeEach {
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $script:S = New-MMTuiState -Options $Options
            Update-MMTuiRows $S; Update-MMTuiVisible $S
            function script:Press([string[]]$Keys) { foreach ($key in $Keys) { Invoke-MMTuiKey $S (ConvertTo-MMTuiKeyInfo $key) } }
            function script:Frame([int]$Width = 120, [int]$Height = 25) { (Get-MMTuiFrame $S $Width $Height) -replace "$([char]27)\[[0-9;?]*[a-zA-Z]", '' -split "`r`n" }
            function script:Arrow([ConsoleKey]$Key) { Invoke-MMTuiKey $S ([ConsoleKeyInfo]::new([char]0, $Key, $false, $false, $false)) }
        }
    }

    It 'Opens with ? and scrolls, always filling the screen' {
        InModuleScope ModuleManager {
            Press '?'
            $S.Mode | Should -Be 'help'
            $frame = Frame
            $frame.Count | Should -Be 25
            @($frame | Where-Object { $_.Length -ne 120 }).Count | Should -Be 0
            $frame[1] | Should -Match '^ Module list'
            $frame[-1] | Should -Match '^ Up/Dn scroll  Esc back '
            Arrow DownArrow
            (Frame)[1] | Should -Match '^   Up/Down'
            Arrow End
            (Frame)[-3] | Should -Match '^   Not in repo'
            # Scrolled to the end, not past it.
            $end = $S.HelpTop
            Arrow DownArrow; $null = Frame
            $S.HelpTop | Should -Be $end
            Arrow UpArrow
            $S.HelpTop | Should -Be ($end - 1)
            # A tall screen shows it all, and a narrow one wraps.
            Arrow End
            @(Frame 120 80).Count | Should -Be 80
            $S.HelpTop | Should -Be 0
            $narrow = Frame 40 25
            @($narrow | Where-Object { $_.Length -ne 40 }).Count | Should -Be 0
            ($narrow -join '') | Should -Not -Match ([char]0x2026 + ' *$')
        }
    }

    It 'Goes back to where it was opened from, and runs no other keys' {
        InModuleScope ModuleManager {
            Press '?', 'X', 'U', 'V'
            $S.Mode | Should -Be 'help'
            $S.View | Should -Be 0
            Press 'Esc'
            $S.Mode | Should -Be 'list'
            Press 'Enter', '?'
            (Frame)[1] | Should -Match '^ Details view'
            Press '?'
            $S.Mode | Should -Be 'details'
            Press 'Esc', '/', '?'
            $S.Mode | Should -Be 'filter'
            $S.Filter | Should -Be '?'
        }
    }

    It 'Covers the output pane, and works with the mouse' {
        InModuleScope ModuleManager {
            $S.LogOpen = $true
            $S.Log.Add(@{ Text = 'Title'; Style = $null })
            Press '?'
            @(Frame | Where-Object { $_ -match 'Output:' }).Count | Should -Be 0
            Invoke-MMTuiMouse $S ([pscustomobject]@{ Button = 'WheelDown'; X = 5; Y = 5 })
            $S.HelpTop | Should -Be 3
            Invoke-MMTuiMouse $S ([pscustomobject]@{ Button = 'Right'; X = 5; Y = 5 })
            $S.Mode | Should -Be 'list'
            $S.LogOpen | Should -BeTrue
            $bar = (Frame)[-1]
            Invoke-MMTuiMouse $S ([pscustomobject]@{ Button = 'Left'; X = $bar.IndexOf(' ? help') + 1; Y = 24 })
            $S.Mode | Should -Be 'help'
        }
    }

    It 'Has every key in the help bar' {
        InModuleScope ModuleManager {
            foreach ($view in 'list', 'details') {
                $S.Mode = $view; $S.Detail = $S.Rows[0]
                $null = Frame 400
                $keys = @($S.Layout.Help | ForEach-Object { $_.Key.KeyChar } | Where-Object { [char]::IsLetter($_) } | ForEach-Object { [char]::ToUpperInvariant($_) })
                $text = @(Get-MMTuiHelp | Where-Object Title -In 'Module list', 'Details view', 'Output pane' | ForEach-Object { $_.Rows | ForEach-Object { $_[0] } }) -join ' '
                foreach ($key in $keys) { $text | Should -MatchExactly "\b$key\b" }
            }
        }
    }

    It 'Leaves the less common keys out of a help bar that is too narrow, keeping ? and the way out' {
        InModuleScope ModuleManager {
            (Frame 250)[-1] | Should -Match ' Up/Dn move .* L output .* \? help  Q quit '
            foreach ($width in 120, 80, 40) {
                $bar = (Frame $width)[-1]
                $bar.Length | Should -Be $width
                $bar | Should -Match ' \? help  Q quit '
                $bar | Should -Not -Match ' L output '
                $bar | Should -Not -Match ([string][char]0x2026)
            }
            (Frame 80)[-1] | Should -Match ' U update '
            $S.Mode = 'details'; $S.Detail = $S.Rows[0]
            (Frame 60)[-1] | Should -Match ' \? help  Esc back '
        }
    }
}
