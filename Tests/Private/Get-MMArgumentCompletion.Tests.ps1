BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
    Reset-FakeModules
    # As PowerShell does when Tab is pressed at the end of the line.
    function Complete([string]$Line) { @((TabExpansion2 -inputScript $Line -cursorColumn $Line.Length).CompletionMatches | ForEach-Object { $_.CompletionText }) }
}

AfterAll {
    Remove-Item -LiteralPath $env:MODULEMANAGER_SETTINGS_PATH -Force -ErrorAction Ignore
    Clear-MMTestEnvironment
}

Describe 'Tab completion' {

    It 'Completes installed module names: <Line>' -ForEach @(
        @{ Line = 'Update-ManagedModule MM'; Expected = 'MMAlpha', 'MMBeta', 'MMDependent', 'MMGamma' }
        @{ Line = 'Get-ManagedModule -Name mmd'; Expected = 'MMDependent' }
        @{ Line = 'Get-ManagedModuleUpdate MMAlpha, MMG'; Expected = 'MMGamma' }
        @{ Line = 'Uninstall-ManagedModule *eta'; Expected = 'MMBeta' }
        @{ Line = "Get-ManagedModule 'MMG"; Expected = "'MMGamma'" }
        @{ Line = 'Get-ManagedModule "MMG'; Expected = '"MMGamma"' }
        @{ Line = 'Update-ManagedModule * -Exclude MMB'; Expected = 'MMBeta' }
        @{ Line = 'Set-ManagedModuleHold MMB'; Expected = 'MMBeta' }
        @{ Line = 'modman MMB'; Expected = 'MMBeta' }
    ) {
        Complete $Line | Should -Be $Expected
    }

    It 'Completes the installed versions of the module named, newest first: <Line>' -ForEach @(
        @{ Line = 'Uninstall-ManagedModule MMAlpha -Version '; Expected = '2.0.0-beta1', '1.1.0', '1.0.0', '0.9' }
        @{ Line = 'Move-ManagedModule -Name MMAlpha -Version 1'; Expected = '1.1.0', '1.0.0' }
        @{ Line = 'Get-ManagedModuleReleaseNote MMGamma -FromVersion '; Expected = '3.0.0' }
        @{ Line = 'Set-ManagedModuleHold MMAlpha -Version 1'; Expected = '1.*', '1.1.*', '1.0.*', '1.1.0', '1.0.0' }
    ) {
        Complete $Line | Should -Be $Expected
    }

    It 'Completes holds and repositories' {
        Set-ManagedModuleHold 'MMA*'; Set-ManagedModuleHold MMGone
        Complete 'Remove-ManagedModuleHold ' | Should -Be @('MMA*', 'MMGone')
        Complete 'Get-ManagedModuleHold MMG' | Should -Be 'MMGone'
        Mock -ModuleName ModuleManager Get-MMRegisteredRepository { 'PSGallery', 'My Feed' }
        Complete 'Update-ManagedModule MMAlpha -Repository ' | Should -Be @('PSGallery', "'My Feed'")
    }

    It 'Gives nothing, without an error or a warning, when it cannot tell' {
        [IO.File]::WriteAllText($env:MODULEMANAGER_SETTINGS_PATH, '{ broken')
        InModuleScope ModuleManager {
            $script:MMSettingsWarning = $null
            $all = @(
                Get-MMArgumentCompletion -Kind Hold -Word ''
                Get-MMArgumentCompletion -Kind Name -Word 'MM['
                Get-MMArgumentCompletion -Kind Version -Word '' -Bound @{}
                Get-MMArgumentCompletion -Kind Version -Word '' -Bound @{ Name = '*' }
            ) 2>&1 3>&1
            $all | Should -BeNullOrEmpty
            # The next command still gives the warning.
            $script:MMSettingsWarning | Should -BeNullOrEmpty
        }
    }

    It 'Leaves out folders that are not modules' {
        $null = New-Item -ItemType Directory -Path (Join-Path $script:UserRoot 'MMJunk\stuff') -Force
        InModuleScope ModuleManager { Get-MMInstalledName 'MM*' | Should -Be @('MMAlpha', 'MMBeta', 'MMDependent', 'MMGamma') }
    }

    It 'Is only set up for parameters that exist' {
        InModuleScope ModuleManager {
            foreach ($c in $script:MMCompletion) { foreach ($n in $c.Command) { foreach ($p in $c.Parameter) { (Get-Command $n).Parameters.Keys | Should -Contain $p } } }
        }
    }
}
