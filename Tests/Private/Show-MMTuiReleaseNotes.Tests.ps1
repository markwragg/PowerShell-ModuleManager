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

Describe 'Update release notes in the terminal UI' {

    BeforeAll {
        InModuleScope ModuleManager {
            # A finished fetch, as Show-MMTuiReleaseNotes starts one, that outputs $Output (or throws $Throw).
            function script:Set-FakeNotesJob([hashtable]$State, [object[]]$Output, [string]$Throw, [switch]$Single) {
                $ps = [powershell]::Create().AddScript({ param($Output, $Throw) if ($Throw) { throw $Throw }; $Output }).AddArgument($Output).AddArgument($Throw)
                $handle = $ps.BeginInvoke()
                while (-not $handle.IsCompleted) { Start-Sleep -Milliseconds 10 }
                $row = [pscustomobject]@{ Name = 'MMThing'; Result = [pscustomobject]@{ ReleaseNotes = 'Only the latest' } }
                $State.Notes = @{ PowerShell = $ps; Handle = $handle; Row = $row; Installed = '1.0.0'; Version = '1.4.0'; Title = 'Release notes: MMThing 1.0.0 -> 1.4.0' }
                if ($Single) {
                    $row.Result.ReleaseNotes = 'https://github.com/someone/MMThing/blob/main/CHANGELOG.md'
                    $State.Notes.Single = $true; $State.Notes.Title = 'Release notes: MMThing 1.4.0'
                }
                $State.Log.Clear(); $State.Log.Add(@{ Text = 'Release notes: MMThing 1.0.0 -> 1.4.0'; Style = 'Cyan' })
                $State.LogOpen = $true
            }
            function script:New-FakeNote([string]$Version, [string]$Notes) {
                [pscustomobject]@{ Version = $Version; Published = [datetime]'2025-06-01'; ReleaseNotes = $Notes }
            }
        }
    }

    BeforeEach {
        $script:State = InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } { New-MMTuiState -Options $Options }
    }

    It 'Fetches them in the background when there is an update, saying so meanwhile' {
        InModuleScope ModuleManager -Parameters @{ s = $State } {
            Mock Get-MMUpdateReleaseNote { }
            $row = [pscustomobject]@{ Name = 'MMThing'; Status = 'UpdateAvailable'; Info = [pscustomobject]@{ Version = '1.0.0' }
                Result = [pscustomobject]@{ Name = 'MMThing'; Version = '1.4.0'; Repository = 'PSGallery'; ReleaseNotes = 'x' } }
            Show-MMTuiReleaseNotes $s $row
            try {
                $s.Notes | Should -Not -BeNullOrEmpty
                $s.Message | Should -Be 'Fetching update release notes for MMThing...'
                $s.Log.Text | Should -Be @('Release notes: MMThing 1.0.0 -> 1.4.0', 'Fetching update release notes...')
            }
            finally { Stop-MMTuiReleaseNotes $s }
            $s.Notes | Should -BeNullOrEmpty
        }
    }

    It 'Shows each version under a heading, newest first, and versions with the same notes once' {
        InModuleScope ModuleManager -Parameters @{ s = $State } {
            Set-FakeNotesJob $s @((New-FakeNote '1.4.0' 'Fixed `this`.'), (New-FakeNote '1.3.0' 'See the change log'), (New-FakeNote '1.2.0' 'See the change log'), (New-FakeNote '1.1.0' ''))
            Receive-MMTuiReleaseNotes $s | Should -BeTrue
            $s.Notes | Should -BeNullOrEmpty
            @($s.Log | ForEach-Object { [string]$_.Text }) | Should -Be @(
                'Release notes: MMThing 1.0.0 -> 1.4.0'
                '1.4.0 (2025-06-01)', 'Fixed `this`.', ''
                '1.2.0 - 1.3.0 (2025-06-01)', 'See the change log', ''
                '1.1.0 (2025-06-01)', 'No release notes.'
            )
            $s.Log[2]['Markdown'] | Should -BeTrue
            $s.Message | Should -BeLike 'Release notes for the 4 versions in MMThing''s update.*'

            # Notes read from a change log say so.
            $fromLog = [pscustomobject]@{ Version = '1.4.0'; Published = [datetime]'2025-06-01'; ReleaseNotes = 'From the file'; Source = 'CHANGELOG.md' }
            Set-FakeNotesJob $s @(, $fromLog)
            Receive-MMTuiReleaseNotes $s | Should -BeTrue
            $s.Log[1].Text | Should -Be '1.4.0 (2025-06-01), from CHANGELOG.md'
        }
    }

    It 'Shows the latest version''s notes, and why, when they can''t be fetched' {
        InModuleScope ModuleManager -Parameters @{ s = $State } {
            Set-FakeNotesJob $s -Throw 'The repository is offline'
            Receive-MMTuiReleaseNotes $s | Should -BeTrue
            $s.Log[1].Text | Should -BeLike "Couldn't fetch the release notes of every version in the update (*The repository is offline*), so these are only 1.4.0's."
            $s.Log[1].Style | Should -Be 'Yellow'
            $s.Log[3].Text | Should -Be 'Only the latest'
        }
    }

    It 'Leaves the pane closed if it was closed meanwhile, and leaves an action''s output alone' {
        InModuleScope ModuleManager -Parameters @{ s = $State } {
            Set-FakeNotesJob $s @(New-FakeNote '1.4.0' 'Notes')
            $s.LogOpen = $false
            Receive-MMTuiReleaseNotes $s | Should -BeTrue
            $s.LogOpen | Should -BeFalse
            $s.Message | Should -BeLike '*ready: press L to show them.'

            Set-FakeNotesJob $s @(New-FakeNote '1.4.0' 'Notes')
            $s.Task = [pscustomobject]@{ Title = 'Updating' }
            $s.Log.Clear(); $s.Log.Add(@{ Text = 'Updating'; Style = $null })
            Receive-MMTuiReleaseNotes $s | Should -BeFalse
            $s.Log.Text | Should -Be @('Updating')
            $s.Notes | Should -BeNullOrEmpty
        }
    }

    It 'For the latest version''s notes, reads the change log they link to, in the background, and shows ordinary notes straight away' {
        InModuleScope ModuleManager -Parameters @{ s = $State } {
            $row = [pscustomobject]@{ Name = 'MMThing'; Status = 'UpToDate'; Info = [pscustomobject]@{ Version = '1.4.0' }
                Result = [pscustomobject]@{ Name = 'MMThing'; Version = '1.4.0'; Repository = 'PSGallery'; ReleaseNotes = 'https://github.com/someone/MMThing/blob/main/CHANGELOG.md' } }
            Show-MMTuiReleaseNotes $s $row
            try {
                $s.Notes | Should -Not -BeNullOrEmpty
                $s.Notes.Single | Should -BeTrue
                $s.Log.Text | Should -Be @('Release notes: MMThing 1.4.0', 'Fetching release notes from the change log...')
                $s.Message | Should -Be 'Fetching release notes from the change log for MMThing...'
            }
            finally { Stop-MMTuiReleaseNotes $s }

            $row.Result.ReleaseNotes = 'Fixed things. See https://github.com/someone/MMThing/blob/main/CHANGELOG.md'
            Show-MMTuiReleaseNotes $s $row
            $s.Notes | Should -BeNullOrEmpty
            $s.Log[1].Text | Should -Be 'Fixed things. See https://github.com/someone/MMThing/blob/main/CHANGELOG.md'
        }
    }

    It 'Shows the latest version''s section of the change log, or the link when it has none' {
        InModuleScope ModuleManager -Parameters @{ s = $State } {
            $found = [pscustomobject]@{ Version = '1.4.0'; Published = [datetime]'2025-06-01'; ReleaseNotes = '* Fixed `this`.'; Source = 'CHANGELOG.md' }
            Set-FakeNotesJob $s @(, $found) -Single
            Receive-MMTuiReleaseNotes $s | Should -BeTrue
            @($s.Log | ForEach-Object { [string]$_.Text }) | Should -Be @('Release notes: MMThing 1.4.0', '1.4.0 (2025-06-01), from CHANGELOG.md', '* Fixed `this`.')
            $s.Message | Should -BeLike 'Release notes for MMThing 1.4.0.*'

            $link = [pscustomobject]@{ Version = '1.4.0'; Published = $null; ReleaseNotes = 'https://github.com/someone/MMThing/blob/main/CHANGELOG.md'; Source = $null }
            Set-FakeNotesJob $s @(, $link) -Single
            Receive-MMTuiReleaseNotes $s | Should -BeTrue
            $s.Log[1].Text | Should -Be "Couldn't find 1.4.0's notes in the change log, so this is the link the repository has."
            $s.Log[3].Text | Should -Be 'https://github.com/someone/MMThing/blob/main/CHANGELOG.md'
        }
    }
}
