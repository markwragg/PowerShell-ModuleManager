BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
    Reset-FakeModules
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'Release notes in the terminal UI (N)' {

    BeforeEach {
        $script:State = InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $s = New-MMTuiState -Options $Options
            Update-MMTuiRows $s; Update-MMTuiVisible $s
            $s
        }
    }

    It 'Opens the notes of the latest version in the output pane, from the list and from the details' {
        InModuleScope ModuleManager -Parameters @{ s = $State } {
            $row = $s.Rows | Where-Object Name -EQ 'MMGamma'
            $row.Result = [pscustomobject]@{ Name = 'MMGamma'; Version = '3.1.0'; Repository = 'PSGallery'; ReleaseNotes = "Fixed`tthings" }
            $s.Cursor = [array]::IndexOf(@($s.Visible), $row)
            Invoke-MMTuiKey -State $s -Key ([ConsoleKeyInfo]::new('n', [ConsoleKey]::N, $false, $false, $false))
            $s.LogOpen | Should -BeTrue
            $s.Log[0].Text | Should -Be 'Release notes: MMGamma 3.1.0'
            $s.Log[1].Text | Should -Be 'Fixed    things'
            $s.LogScroll | Should -Be ([int]::MaxValue)

            $s.Log.Clear(); $s.LogOpen = $false
            $s.Detail = $row; $s.Mode = 'details'
            Invoke-MMTuiDetailKey -State $s -Key ([ConsoleKeyInfo]::new('n', [ConsoleKey]::N, $false, $false, $false))
            $s.Log[0].Text | Should -Be 'Release notes: MMGamma 3.1.0'
        }
    }

    It 'Says so when there are no notes, or no repository details yet' {
        InModuleScope ModuleManager -Parameters @{ s = $State } {
            $row = $s.Rows | Where-Object Name -EQ 'MMGamma'
            $row.Result = $null
            Show-MMTuiReleaseNotes $s $row
            $s.Message | Should -BeLike '*press R to check repositories*'
            $row.Result = [pscustomobject]@{ Name = 'MMGamma'; Version = '3.1.0'; Repository = 'PSGallery'; ReleaseNotes = $null }
            Show-MMTuiReleaseNotes $s $row
            $s.Message | Should -Be 'MMGamma 3.1.0 has no release notes in PSGallery.'
            $s.LogOpen | Should -BeFalse
        }
    }
}

Describe 'ConvertTo-MMTuiMarkdownLine' {

    BeforeAll {
        InModuleScope ModuleManager {
            # Each line as its text, and as its text with the styled parts marked: [Cyan:x] and [Bold:x].
            function script:Get-Plain([object[]]$Line) { -join @($Line | ForEach-Object { [string]$_[0] }) }
            function script:Get-Marked([object[]]$Line) {
                -join @($Line | ForEach-Object { if ($_[1]) { "[$($_[1]):$($_[0])]" } else { [string]$_[0] } })
            }
        }
    }

    It 'Shows `code` in cyan and **bold** in bold, without their markers' {
        InModuleScope ModuleManager {
            $lines = @(ConvertTo-MMTuiMarkdownLine -Text 'Use `Get-ManagedModule -Exclude` for **every** module.' -Width 80)
            $lines | Should -HaveCount 1
            Get-Plain $lines[0] | Should -Be 'Use Get-ManagedModule -Exclude for every module.'
            Get-Marked $lines[0] | Should -Be 'Use [Cyan:Get-ManagedModule] [Cyan:-Exclude] for [Bold:every] module.'
        }
    }

    It 'Shows headings in bold, without the #s, and leaves other markdown and unmatched markers as they are' {
        InModuleScope ModuleManager {
            $lines = @(ConvertTo-MMTuiMarkdownLine -Text ("## What's new ##`n`n" + 'See [docs](https://example.com), a `stray tick, and 2 * 3.') -Width 80)
            $lines | Should -HaveCount 3
            Get-Marked $lines[0] | Should -Be "[Bold:What's] [Bold:new]"
            Get-Plain $lines[1] | Should -Be ''
            Get-Plain $lines[2] | Should -Be 'See [docs](https://example.com), a `stray tick, and 2 * 3.'
        }
    }

    It 'Wraps at spaces, lining up the lines an item wraps onto with its text' {
        InModuleScope ModuleManager {
            $lines = @(ConvertTo-MMTuiMarkdownLine -Text '* [fix] The quick brown fox jumps over the `lazy dog` again' -Width 20)
            @($lines | ForEach-Object { Get-Plain $_ }) | Should -Be @(
                '* [fix] The quick'
                '  brown fox jumps'
                '  over the lazy dog'
                '  again'
            )
            foreach ($l in $lines) { (Get-Plain $l).Length | Should -BeLessOrEqual 20 }
        }
    }

    It 'Splits a word wider than the line' {
        InModuleScope ModuleManager {
            $lines = @(ConvertTo-MMTuiMarkdownLine -Text ('x' * 25) -Width 10)
            @($lines | ForEach-Object { Get-Plain $_ }) | Should -Be @(('x' * 10), ('x' * 10), ('x' * 5))
        }
    }
}

Describe 'Release notes in the output pane' {

    It 'Are wrapped at spaces and styled, while other output is shown as it is' {
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $s = New-MMTuiState -Options $Options
            $s.Log.Add(@{ Text = 'Release notes: MMThing 1.0'; Style = 'Cyan' })
            $s.Log.Add(@{ Text = 'Adds `Thing-Do` and a few more words here'; Style = $null; Markdown = $true })
            $s.Log.Add(@{ Text = 'Plain `output` stays'; Style = $null })
            $lines = [System.Collections.Generic.List[string]]::new()
            Add-MMTuiLogLines -State $s -Lines $lines -Width 25 -PaneHeight 6
            $plain = @($lines | ForEach-Object { ($_ -replace "$([char]27)\[[0-9;]*m", '').TrimEnd() })
            $plain[1..4] | Should -Be @(' Adds Thing-Do and a few', ' more words here', ' Plain `output` stays', '')
            $lines[1] | Should -Match ([regex]::Escape("$($script:MMStyle.Cyan)Thing-Do"))
        }
    }
}
