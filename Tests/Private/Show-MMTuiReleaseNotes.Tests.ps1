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
