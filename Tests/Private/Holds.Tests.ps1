BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'ConvertTo-MMHoldRange' {

    It 'Turns <Text> into <Expected>' -ForEach @(
        @{ Text = ''; Expected = '' }
        @{ Text = '1.2.3'; Expected = '[1.2.3]' }
        @{ Text = '13.*'; Expected = '[13.*]' }
        @{ Text = '2.0.0-beta1'; Expected = '[2.0.0-beta1]' }
        @{ Text = '[1.0, 2.0)'; Expected = '[1.0, 2.0)' }
    ) {
        InModuleScope ModuleManager -Parameters $_ { ConvertTo-MMHoldRange $Text | Should -Be $Expected }
    }

    It 'Refuses <Text>' -ForEach @(
        @{ Text = 'latest' }
        @{ Text = '1.2.3.4.5' }
        @{ Text = '1..2' }
    ) {
        InModuleScope ModuleManager -Parameters $_ { { ConvertTo-MMHoldRange $Text } | Should -Throw }
    }
}

Describe 'Get-MMUpdateStatus with holds' {

    It 'Is <Expected> when <Case>' -ForEach @(
        @{ Case = 'held from every update, and a newer version exists'; Latest = '2.0.0'; Range = ''; Held = $true; Newest = $null; Expected = 'Held' }
        @{ Case = 'held in a range with a newer version inside it'; Latest = '1.5.0'; Range = '[1.*]'; Held = $true; Newest = '2.0.0'; Expected = 'UpdateAvailable' }
        @{ Case = 'held in a range, with only newer versions outside it'; Latest = $null; Range = '[1.*]'; Held = $true; Newest = '2.0.0'; Expected = 'Held' }
        @{ Case = 'held in a range, and up to date'; Latest = '1.0.0'; Range = '[1.*]'; Held = $true; Newest = '1.0.0'; Expected = 'UpToDate' }
    ) {
        InModuleScope ModuleManager -Parameters $_ {
            $result = [pscustomobject]@{
                Status = 'Found'; Version = $Latest; ModuleVersion = $(if ($Latest) { [version]$Latest }); PrereleaseLabel = $null
                VersionRange = $Range; NewestVersion = $Newest; Held = $Held; Error = $null
            }
            Get-MMUpdateStatus -Module ([pscustomobject]@{ Version = '1.0.0'; ModuleVersion = [version]'1.0.0'; Prerelease = $null }) -Result $result | Should -Be $Expected
        }
    }
}

Describe 'Get-MMSettingsPath' {

    It 'Is $HOME/.modulemanager/settings.json, unless MODULEMANAGER_SETTINGS_PATH says otherwise' {
        $saved = $env:MODULEMANAGER_SETTINGS_PATH
        try {
            $env:MODULEMANAGER_SETTINGS_PATH = $null
            InModuleScope ModuleManager { Get-MMSettingsPath } | Should -Be ([IO.Path]::Combine($HOME, '.modulemanager', 'settings.json'))
            $env:MODULEMANAGER_SETTINGS_PATH = 'TestDrive:\elsewhere.json'
            InModuleScope ModuleManager { Get-MMSettingsPath } | Should -Be 'TestDrive:\elsewhere.json'
        }
        finally { $env:MODULEMANAGER_SETTINGS_PATH = $saved }
    }
}
