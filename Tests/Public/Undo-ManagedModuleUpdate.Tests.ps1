BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment
    $script:HistoryPath = Join-Path (Split-Path $env:MODULEMANAGER_SETTINGS_PATH) 'updates.json'

    function Get-Installed([string]$Name) { @(Get-ManagedModule $Name -AllVersions -ErrorAction Ignore | ForEach-Object { "$($_.Version)" }) }
    function Get-History { @(InModuleScope ModuleManager { Read-MMUpdateHistory } | ForEach-Object { "$($_.Name) $($_.From) -> $($_.To)" }) }
    function Add-History([object[]]$Record) { InModuleScope ModuleManager -Parameters @{ Record = $Record } { Update-MMUpdateHistory -Add $Record } }
    function New-Record([string]$Name, [string]$From, [string]$To) { @{ Name = $Name; From = $From; To = $To; Repository = 'PSGallery'; InstalledBy = 'PSResourceGet' } }
}

AfterAll { Clear-MMTestEnvironment }

Describe 'Undo-ManagedModuleUpdate' {

    BeforeEach {
        Reset-FakeModules
        New-FakeModule $script:UserRoot 'MMDelta' '1.0.0' -Repository PSGallery | Out-Null
        New-FakeModule $script:UserRoot 'MMDelta' '2.0.0' -Repository PSGallery | Out-Null
        InModuleScope ModuleManager { $script:MMScanCache = @{} }
        Mock -ModuleName ModuleManager Get-MMScope { 'CurrentUser' }
        # Installs a fake module, as the real one would.
        Mock -ModuleName ModuleManager Invoke-MMInstall {
            $folder = $Version.Split('-')[0]
            $directory = [IO.Path]::Combine($script:UserRoot, $Name, $folder)
            $null = [IO.Directory]::CreateDirectory($directory)
            [IO.File]::WriteAllText([IO.Path]::Combine($directory, "$Name.psd1"), "@{ ModuleVersion = '$folder' }")
        }
    }

    It 'Goes back to the next version down when no update is recorded' {
        $result = Undo-ManagedModuleUpdate MMDelta -Confirm:$false -PassThru -InformationVariable info 6>$null
        Get-Installed MMDelta | Should -Be '1.0.0'
        $result.Version | Should -Be '1.0.0'
        $result.UndoneVersion | Should -Be '2.0.0'
        "$($info[-1])" | Should -Be 'Undid the update of 1 module(s): MMDelta 2.0.0 -> 1.0.0'
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 0 -Exactly
        Get-ManagedModuleHold | Should -BeNullOrEmpty
    }

    It 'Installs the version before again when it has been removed, then can go back once more' {
        Add-History (New-Record MMDelta 1.0.0 1.5.0), (New-Record MMDelta 1.5.0 2.0.0)
        Undo-ManagedModuleUpdate MMDelta -Confirm:$false 6>$null
        Get-Installed MMDelta | Should -Be '1.5.0', '1.0.0'
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'MMDelta' -and $Version -eq '1.5.0' -and $Repository -eq 'PSGallery' -and $Scope -eq 'CurrentUser' -and $InstalledBy -eq 'PSResourceGet' -and -not $Prerelease
        }
        Get-History | Should -Be 'MMDelta 1.0.0 -> 1.5.0'
        Undo-ManagedModuleUpdate MMDelta -Confirm:$false 6>$null
        Get-Installed MMDelta | Should -Be '1.0.0'
        Get-History | Should -BeNullOrEmpty
    }

    It "Ignores a recorded update that isn't what's installed now" {
        Add-History (New-Record MMDelta 1.2.0 1.9.0)
        Undo-ManagedModuleUpdate MMDelta -Confirm:$false 6>$null
        Get-Installed MMDelta | Should -Be '1.0.0'
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 0 -Exactly
    }

    It 'Leaves everything as it was when the version before cannot be installed: <Case>' -ForEach @(
        @{ Case = 'it fails'; Throws = $true; Message = '*could not install 1.5.0: network down*' }
        @{ Case = 'nothing appears'; Throws = $false; Message = '*reported no error, but it is not installed*' }
    ) {
        Add-History (New-Record MMDelta 1.5.0 2.0.0)
        if ($Throws) { Mock -ModuleName ModuleManager Invoke-MMInstall { throw 'network down' } } else { Mock -ModuleName ModuleManager Invoke-MMInstall { } }
        Undo-ManagedModuleUpdate MMDelta -Hold -Confirm:$false -ErrorAction SilentlyContinue -ErrorVariable failed
        @($failed | Where-Object { $_.FullyQualifiedErrorId -like 'ModuleManager.InstallFailed*' })[0].Exception.Message | Should -BeLike $Message
        Get-Installed MMDelta | Should -Be '2.0.0', '1.0.0'
        Get-History | Should -Be 'MMDelta 1.5.0 -> 2.0.0'
        Get-ManagedModuleHold | Should -BeNullOrEmpty
    }

    It 'With -WhatIf, changes nothing' {
        Add-History (New-Record MMDelta 1.5.0 2.0.0)
        Undo-ManagedModuleUpdate MMDelta -Hold -WhatIf
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 0 -Exactly
        Get-Installed MMDelta | Should -Be '2.0.0', '1.0.0'
        Get-History | Should -Be 'MMDelta 1.5.0 -> 2.0.0'
        Get-ManagedModuleHold | Should -BeNullOrEmpty
    }

    It 'With -Version, removes every newer version' {
        New-FakeModule $script:UserRoot 'MMDelta' '1.5.0' -Repository PSGallery | Out-Null
        Undo-ManagedModuleUpdate MMDelta -Version 1.0 -Confirm:$false 6>$null
        Get-Installed MMDelta | Should -Be '1.0.0'
        { Undo-ManagedModuleUpdate MMDelta -Version 1.0.0 -Confirm:$false -ErrorAction Stop } | Should -Throw "*1.0.0 is installed, which isn't newer than 1.0.0*"
        { Undo-ManagedModuleUpdate MMDelta -Version latest } | Should -Throw
    }

    It 'With -Hold, holds the module, but leaves a hold that already covers it' {
        try {
            Undo-ManagedModuleUpdate MMDelta -Hold -Confirm:$false 6>$null
            $hold = Get-ManagedModuleHold MMDelta
            $hold.Version | Should -BeNullOrEmpty
            $hold.Reason | Should -Be 'Undid the update to 2.0.0'

            New-FakeModule $script:UserRoot 'MMDelta' '2.0.0' -Repository PSGallery | Out-Null
            Set-ManagedModuleHold MMDelta -Version 1.* -Reason 'Mine'
            Undo-ManagedModuleUpdate MMDelta -Hold -Confirm:$false 6>$null
            (Get-ManagedModuleHold MMDelta).Reason | Should -Be 'Mine'

            New-FakeModule $script:UserRoot 'MMDelta' '2.0.0' -Repository PSGallery | Out-Null
            Set-ManagedModuleHold MMDelta -Version 2.* -Reason 'Mine'
            Undo-ManagedModuleUpdate MMDelta -Hold -Confirm:$false 6>$null
            (Get-ManagedModuleHold MMDelta).Reason | Should -Be 'Undid the update to 2.0.0'
        }
        finally { Remove-ManagedModuleHold * -Confirm:$false }
    }

    It 'A pattern only matches modules with a recorded update' {
        Undo-ManagedModuleUpdate * -Confirm:$false -WarningVariable warned -WarningAction SilentlyContinue
        "$warned" | Should -BeLike "No recorded update matches '*'*"
        Get-Installed MMDelta | Should -Be '2.0.0', '1.0.0'
        Add-History (New-Record MMDelta 1.0.0 2.0.0)
        Undo-ManagedModuleUpdate * -Exclude MMD* -Confirm:$false -WarningAction SilentlyContinue
        Get-Installed MMDelta | Should -Be '2.0.0', '1.0.0'
        Undo-ManagedModuleUpdate * -Confirm:$false 6>$null
        Get-Installed MMDelta | Should -Be '1.0.0'
        (Get-Installed MMAlpha).Count | Should -Be 4
    }

    It 'Says why when an update cannot be undone: <Id>' -ForEach @(
        @{ Id = 'NotFound'; Name = 'NoSuchModule'; Setup = { } }
        @{ Id = 'NothingToUndo'; Name = 'MMGamma'; Setup = { } }
        @{ Id = 'SharedFolder'; Name = 'MMDelta'; Setup = { Add-History (New-Record MMDelta 2.0.0-beta1 2.0.0) } }
        @{ Id = 'SharedFolder'; Name = 'MMBeta'; Setup = { Add-History (New-Record MMBeta 0.4.0 0.5.0) } }
        @{ Id = 'RequiresElevation'; Name = 'MMDelta'; Setup = {
                Mock -ModuleName ModuleManager Get-MMScope { 'AllUsers' }
                Mock -ModuleName ModuleManager Test-MMIsAdmin { $false }
            }
        }
        @{ Id = 'ModuleInUse'; Name = 'MMDelta'; Setup = {
                Mock -ModuleName ModuleManager Get-MMLoadedModule { [pscustomobject]@{ Name = 'MMDelta'; Version = [version]'2.0.0'; ModuleBase = [IO.Path]::Combine($script:UserRoot, 'MMDelta', '2.0.0'); PrivateData = $null } }
            }
        }
    ) {
        . $Setup
        $before = Get-Installed $Name
        Undo-ManagedModuleUpdate $Name -Confirm:$false -ErrorAction SilentlyContinue -ErrorVariable failed
        $failed[0].FullyQualifiedErrorId | Should -BeLike "ModuleManager.$Id,*"
        Get-Installed $Name | Should -Be $before
        Should -Invoke -ModuleName ModuleManager Invoke-MMInstall -Times 0 -Exactly
    }

    It 'Keeps a version other modules need, unless they are undone too, or with -Force' {
        New-FakeModule $script:UserRoot 'MMUser' '1.0.0' -Repository PSGallery -Dependency 'MMDelta|[1.0.0, )' | Out-Null
        New-FakeModule $script:UserRoot 'MMUser' '2.0.0' -Repository PSGallery -Dependency 'MMDelta|[2.0.0, )' | Out-Null
        Undo-ManagedModuleUpdate MMDelta -Confirm:$false -ErrorAction SilentlyContinue -ErrorVariable failed
        "$($failed[0])" | Should -BeLike "Can't undo the update of MMDelta to 2.0.0: 2.0.0 is required by: MMUser 2.0.0 needs *"
        Get-Installed MMDelta | Should -Be '2.0.0', '1.0.0'

        Undo-ManagedModuleUpdate MMDelta, MMUser -Confirm:$false 6>$null
        Get-Installed MMDelta | Should -Be '1.0.0'
        Get-Installed MMUser | Should -Be '1.0.0'

        New-FakeModule $script:UserRoot 'MMDelta' '2.0.0' -Repository PSGallery | Out-Null
        New-FakeModule $script:UserRoot 'MMUser' '1.0.0' -Repository PSGallery -Dependency 'MMDelta|[2.0.0, )' | Out-Null
        Undo-ManagedModuleUpdate MMDelta -Force -Confirm:$false 6>$null
        Get-Installed MMDelta | Should -Be '1.0.0'
    }

    It 'Counts the version to be installed as meeting what other modules need' {
        New-FakeModule $script:UserRoot 'MMUser' '1.0.0' -Repository PSGallery -Dependency 'MMDelta|[1.5.0, )' | Out-Null
        Add-History (New-Record MMDelta 1.5.0 2.0.0)
        Undo-ManagedModuleUpdate MMDelta -Confirm:$false 6>$null
        Get-Installed MMDelta | Should -Be '1.5.0', '1.0.0'
    }

    It 'Does nothing when nothing is piped to it' {
        @() | Undo-ManagedModuleUpdate -Confirm:$false
        Get-Installed MMDelta | Should -Be '2.0.0', '1.0.0'
        Get-ManagedModule MMDelta | Undo-ManagedModuleUpdate -Confirm:$false 6>$null
        Get-Installed MMDelta | Should -Be '1.0.0'
    }
}

Describe 'Recording updates' {

    BeforeEach {
        Reset-FakeModules
        Set-FakeGalleryCache
        InModuleScope ModuleManager { $script:MMScanCache = @{}; $script:MMHistoryWarning = $null }
        Mock -ModuleName ModuleManager Get-MMScope { 'CurrentUser' }
        # MMAlpha's update brings a new MMGamma with it.
        Mock -ModuleName ModuleManager Invoke-MMInstall {
            foreach ($m in @(, @($Name, $Version)) + @(, @('MMGamma', '3.1.0')) + @(, @('MMNew', '1.0.0'))) {
                $directory = [IO.Path]::Combine($script:UserRoot, $m[0], $m[1])
                $null = [IO.Directory]::CreateDirectory($directory)
                [IO.File]::WriteAllText([IO.Path]::Combine($directory, "$($m[0]).psd1"), "@{ ModuleVersion = '$($m[1])' }")
            }
        }
    }

    It 'Records what an update replaced, with the dependencies it updated, but not those it added' {
        Update-ManagedModule MMAlpha -Confirm:$false
        Get-History | Should -Be 'MMAlpha 2.0.0-beta1 -> 2.0.0', 'MMGamma 3.0.0 -> 3.1.0'
        $first = InModuleScope ModuleManager { @(Read-MMUpdateHistory)[0] }
        $first.Repository | Should -Be 'PSGallery'
        $first.Date | Should -Match '^\d{4}-\d\d-\d\dT.*Z$'
        Undo-ManagedModuleUpdate MMG* -Confirm:$false 6>$null
        Get-Installed MMGamma | Should -Be '3.0.0'
        Get-History | Should -Be 'MMAlpha 2.0.0-beta1 -> 2.0.0'
    }

    It 'Records nothing with -WhatIf, or when the update fails' {
        Update-ManagedModule MMAlpha -WhatIf
        Mock -ModuleName ModuleManager Invoke-MMInstall { throw 'no' }
        Update-ManagedModule MMAlpha -Confirm:$false -ErrorAction SilentlyContinue
        Test-Path $script:HistoryPath | Should -BeFalse
    }

    It 'Keeps the last five updates of each module' {
        Add-History (New-Record MMGamma 1.0 2.0)
        foreach ($i in 1..7) { Add-History (New-Record MMDelta "$i.0" "$($i + 1).0") }
        Get-History | Should -Be (@('MMGamma 1.0 -> 2.0') + @(3..7 | ForEach-Object { "MMDelta $_.0 -> $($_ + 1).0" }))
    }

    It 'Starts again when the record is damaged' {
        $null = New-Item -ItemType Directory -Path (Split-Path $script:HistoryPath) -Force
        Set-Content -LiteralPath $script:HistoryPath -Value '{ broken'
        Get-History | Should -BeNullOrEmpty
        Add-History (New-Record MMDelta 1.0 2.0)
        Get-History | Should -Be 'MMDelta 1.0 -> 2.0'
    }

    It "Only warns, once, when the record can't be saved" {
        Mock -ModuleName ModuleManager Write-MMJsonFile { throw 'disk full' }
        Update-ManagedModule MMAlpha -Confirm:$false -WarningVariable warned -WarningAction SilentlyContinue
        Add-History (New-Record MMDelta 1.0 2.0)
        "$warned" | Should -BeLike 'Could not save the record of updates*disk full'
    }
}
