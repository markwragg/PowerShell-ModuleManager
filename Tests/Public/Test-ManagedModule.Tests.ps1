BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
}

AfterAll {
    Clear-MMTestEnvironment
}

Describe 'Test-ManagedModule' {

    BeforeEach {
        Reset-FakeModules
        $script:SavedOneDrive = @{}
        foreach ($v in 'OneDrive', 'OneDriveCommercial', 'OneDriveConsumer') {
            $script:SavedOneDrive[$v] = [Environment]::GetEnvironmentVariable($v)
            [Environment]::SetEnvironmentVariable($v, $null)
        }
    }

    AfterEach {
        foreach ($v in $script:SavedOneDrive.Keys) { [Environment]::SetEnvironmentVariable($v, $script:SavedOneDrive[$v]) }
    }

    It 'Outputs nothing when every module is fine' {
        Test-ManagedModule | Should -BeNullOrEmpty
    }

    It 'Reports a dependency that is not installed' {
        New-FakeModule $UserRoot 'MMLonely' '1.0.0' -RequiredModules 'MMMissing' | Out-Null
        $issues = @(Test-ManagedModule)
        $issues | Should -HaveCount 1
        $issues[0].Severity | Should -Be 'Error'
        $issues[0].Issue | Should -Be 'MissingDependency'
        $issues[0].Name | Should -Be 'MMLonely'
        $issues[0].Message | Should -BeLike "*needs MMMissing, which isn't installed*"
    }

    It 'Reports a dependency that is installed, but not in a version that will do' {
        New-FakeModule $UserRoot 'MMPicky' '1.0.0' -Repository PSGallery -Dependency 'MMGamma|[4.0.0, )' | Out-Null
        $issues = @(Test-ManagedModule MMPicky)
        $issues | Should -HaveCount 1
        $issues[0].Message | Should -BeLike '*needs MMGamma `[4.0.0, )*only 3.0.0 is installed*'
    }

    It 'Checks only the newest version, unless -AllVersions' {
        New-FakeModule $UserRoot 'MMPicky' '1.0.0' -Repository PSGallery -Dependency 'MMGamma|[4.0.0, )' | Out-Null
        New-FakeModule $UserRoot 'MMPicky' '2.0.0' -Repository PSGallery -Dependency 'MMGamma|[3.0.0, )' | Out-Null
        Test-ManagedModule MMPicky | Should -BeNullOrEmpty
        (Test-ManagedModule MMPicky -AllVersions).Version | Should -Be '1.0.0'
    }

    It 'Reports a version folder with no manifest' {
        $dir = New-Item -ItemType Directory -Path (Join-Path $UserRoot 'MMAlpha\1.5.0') -Force
        Set-Content -LiteralPath (Join-Path $dir 'MMAlpha.psm1') -Value '# left behind'
        $issues = @(Test-ManagedModule)
        $issues | Should -HaveCount 1
        $issues[0].Issue | Should -Be 'NoManifest'
        $issues[0].Version | Should -Be '1.5.0'
    }

    It 'Reports empty module and version folders as information' {
        New-Item -ItemType Directory -Path (Join-Path $UserRoot 'MMEmpty'), (Join-Path $UserRoot 'MMAlpha\1.6.0') -Force | Out-Null
        $issues = @(Test-ManagedModule)
        $issues | Should -HaveCount 2
        $issues.Issue | Should -Be @('EmptyFolder', 'EmptyFolder')
        $issues.Severity | Should -Be @('Information', 'Information')
        ($issues | Where-Object Name -EQ 'MMAlpha').Version | Should -Be '1.6.0'
    }

    It 'Reports folders left by a stopped move or uninstall, whatever the names asked for' {
        New-Item -ItemType Directory -Path (Join-Path $UserRoot 'MMGamma.mmmove-0123abcd'), (Join-Path $UserRoot 'MMAlpha\1.0.0.mmremove-89abcdef') -Force | Out-Null
        $issues = @(Test-ManagedModule MMBeta)
        $issues | Should -HaveCount 1
        $issues[0].Issue | Should -Be 'Leftover'
        $issues[0].Name | Should -Be 'MMGamma'
        $all = @(Test-ManagedModule)
        @($all | Where-Object Issue -EQ 'Leftover') | Should -HaveCount 2
        ($all | Where-Object { $_.Issue -eq 'Leftover' -and $_.Name -eq 'MMAlpha' }).Version | Should -Be '1.0.0'
    }

    It 'Warns about a module folder in OneDrive' {
        $env:OneDrive = $TestRoot
        $issues = @(Test-ManagedModule | Where-Object Issue -EQ 'OneDrive')
        $issues | Should -Not -BeNullOrEmpty
        $issues.Path | Should -Contain $UserRoot
        $issues[0].Severity | Should -Be 'Warning'
    }

    It 'Leaves out names in -Exclude' {
        New-FakeModule $UserRoot 'MMLonely' '1.0.0' -RequiredModules 'MMMissing' | Out-Null
        Test-ManagedModule -Exclude 'MMLon*' | Should -BeNullOrEmpty
    }
}
