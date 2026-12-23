BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
}

AfterAll { Clear-MMTestEnvironment }

Describe 'Undoing updates in the terminal UI' {

    BeforeEach {
        Reset-FakeModules
        New-FakeModule $script:UserRoot 'MMDelta' '1.0.0' -Repository PSGallery | Out-Null
        New-FakeModule $script:UserRoot 'MMDelta' '2.0.0' -Repository PSGallery | Out-Null
        InModuleScope ModuleManager -Parameters @{ Options = $TuiOptions } {
            $script:MMScanCache = @{}
            Mock Get-MMScope { 'CurrentUser' }
            Mock Get-MMUntrustedRepository { }
            Mock Start-MMTuiLookup { }
            $script:S = New-MMTuiState -Options ($Options.Clone())
            $S.Height = 30
            Update-MMTuiRows $S; Update-MMTuiVisible $S
            function script:Press([string]$Keys) { foreach ($key in $Keys.ToCharArray()) { Invoke-MMTuiKey $S (ConvertTo-MMTuiKeyInfo ([string]$key).ToUpperInvariant()) } }
            function script:Put([string]$Name) { Set-MMTuiCursor $S ([array]::IndexOf(@($S.Visible.Name), $Name)) }
        }
    }

    It 'Asks, then undoes the update of the module under the cursor' {
        InModuleScope ModuleManager {
            Put 'MMDelta'
            Press 'z'
            $S.Confirm.Prompt | Should -Be 'Undo the update of 1 module(s): MMDelta 2.0.0 -> 1.0.0 ? h also holds back from updates.'
            Press 'y'
            # Runs in the background, in its own copy of the module.
            $limit = [datetime]::UtcNow.AddSeconds(60)
            while ($S.Task -and [datetime]::UtcNow -lt $limit) { $null = Receive-MMTuiTask $S; Start-Sleep -Milliseconds 50 }
            $text = @($S.Log | ForEach-Object { $_.Text })
            $text | Should -Contain '  Undid    MMDelta 2.0.0 -> 1.0.0'
            $text | Should -Contain '1 undone, 0 failed.'
            ($S.Rows | Where-Object Name -EQ 'MMDelta').Info.Version | Should -Be '1.0.0'
        }
        Get-ManagedModuleHold | Should -BeNullOrEmpty
    }

    It 'h also holds it, from the details view' {
        InModuleScope ModuleManager {
            Mock Invoke-MMTuiAction { $script:Ran = $Data; & $OnComplete $State $Data }
            Mock Update-MMTuiHold { }
            Put 'MMDelta'
            Invoke-MMTuiKey $S (ConvertTo-MMTuiKeyInfo 'Enter')
            Press 'zh'
            $script:Ran.Hold | Should -BeTrue
            $script:Ran.Names | Should -Be 'MMDelta'
            Should -Invoke Update-MMTuiHold -Times 1 -Exactly
        }
    }

    It 'Says what it installs, from an untrusted repository, and how many it skips' {
        InModuleScope ModuleManager {
            Mock Get-MMUntrustedRepository { 'PSGallery' }
            Mock Invoke-MMTuiAction { $script:Ran = $Data }
            Update-MMUpdateHistory -Add @{ Name = 'MMDelta'; From = '1.5.0'; To = '2.0.0'; Repository = 'PSGallery'; InstalledBy = '' }
            foreach ($r in $S.Rows) { $r.Selected = $r.Name -in 'MMDelta', 'MMGamma' }
            Press 'z'
            $S.Confirm.Prompt | Should -Be ('Undo the update of 1 module(s): MMDelta 2.0.0 -> 1.5.0 - installs 1 earlier version(s) again, from untrusted repository PSGallery ' +
                "? h also holds back from updates. Skips 1 that can't be undone.")
            Press 'y'
            $script:Ran.Trust | Should -BeTrue
            $script:Ran.Hold | Should -BeFalse
        }
    }

    It 'Runs as administrator when a version is installed for all users' {
        InModuleScope ModuleManager {
            Mock Get-MMScope { 'AllUsers' }
            Mock Test-MMIsAdmin { $false }
            Mock Test-MMIsWindows { $true }
            Mock Test-MMWindowsOwned { $false }
            Mock Invoke-MMTuiAction { $script:Elevated = [bool]$Elevated }
            Put 'MMDelta'
            Press 'z'
            $S.Confirm.Prompt | Should -BeLike "*$script:MMElevationNote"
            Press 'y'
            $script:Elevated | Should -BeTrue
        }
    }

    It "Says why when it can't be undone" {
        InModuleScope ModuleManager {
            Put 'MMGamma'
            Press 'z'
            $S.Mode | Should -Be 'list'
            $S.Message | Should -BeLike 'No update of MMGamma to 3.0.0 is recorded*'
        }
    }
}
