BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'ConvertTo-MMSafeText' {

    It 'Removes <Case>' -ForEach @(
        @{ Case = 'colour codes'; Text = "a$([char]27)[31mred$([char]27)[0m b"; Expected = 'ared b' }
        @{ Case = 'cursor movement and screen clearing'; Text = "x$([char]27)[2J$([char]27)[10;20Hy"; Expected = 'xy' }
        @{ Case = 'a window title (OSC, ended by BEL)'; Text = "before$([char]27)]0;pwned$([char]7)after"; Expected = 'beforeafter' }
        @{ Case = 'a disguised link (OSC 8), keeping its text'; Text = "$([char]27)]8;;https://evil.example$([char]27)\click$([char]27)]8;;$([char]27)\"; Expected = 'click' }
        @{ Case = 'C1 control sequences'; Text = "a$([char]0x9B)31mb$([char]0x9D)0;t$([char]0x9C)c"; Expected = 'abc' }
        @{ Case = 'other control characters, keeping spacing'; Text = "a`tb`r`nc$([char]0)d$([char]8)e$([char]0x7F)"; Expected = 'a b  cde' }
    ) {
        InModuleScope ModuleManager -Parameters $_ { ConvertTo-MMSafeText $Text | Should -BeExactly $Expected }
    }

    It 'Returns ordinary text as it is' {
        InModuleScope ModuleManager {
            ConvertTo-MMSafeText 'Fixed `Get-Thing` (see https://example.com) - 100% ✓' | Should -BeExactly 'Fixed `Get-Thing` (see https://example.com) - 100% ✓'
            ConvertTo-MMSafeText $null | Should -BeNullOrEmpty
        }
    }

    It 'Is applied to every line the terminal UI draws' {
        InModuleScope ModuleManager {
            $line = Format-MMTuiLine @(, @("Desc$([char]27)]0;title$([char]7) here$([char]27)[2J", 'Cyan')) 20
            $line | Should -Not -Match "\x1b\]"
            $line | Should -Not -Match "\x1b\[2J"
            ($line -replace "\x1b\[[0-9;]*m", '') | Should -BeExactly 'Desc here'.PadRight(20)
        }
    }
}
