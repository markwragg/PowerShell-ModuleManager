# Shared helpers for the ModuleManager tests. Dot-source from a BeforeAll block:
#
#   . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
#   Initialize-MMTestEnvironment
#
# The tests build fake module trees in a temporary folder and point PSModulePath at them, so they never
# touch your real modules or the network.

function Import-MMTestModule {
    if (-not $env:BHProjectName) { $env:BHProjectName = 'ModuleManager' }
    $projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).ProviderPath
    Get-Module $env:BHProjectName | Remove-Module -Force -ErrorAction Ignore
    Import-Module (Join-Path $projectRoot $env:BHProjectName) -Force
}

function Initialize-MMTestEnvironment {
    Import-MMTestModule
    $script:TestRoot = Join-Path ([IO.Path]::GetTempPath()) "MMTests_$([guid]::NewGuid().ToString('N'))"
    $script:UserRoot = Join-Path $script:TestRoot 'user'
    $script:OtherRoot = Join-Path $script:TestRoot 'other'
    $script:SavedPath = $env:PSModulePath
    # Holds (see Set-ManagedModuleHold) are kept in a settings file: the tests use their own, so
    # your holds never change what they see, and theirs never reach you.
    $script:SavedSettingsPath = $env:MODULEMANAGER_SETTINGS_PATH
    $env:MODULEMANAGER_SETTINGS_PATH = Join-Path $script:TestRoot 'settings\settings.json'
}

function Clear-MMTestEnvironment {
    if ($script:SavedPath) { $env:PSModulePath = $script:SavedPath }
    $env:MODULEMANAGER_SETTINGS_PATH = $script:SavedSettingsPath
    if ($script:TestRoot -and (Test-Path $script:TestRoot)) { Remove-Item $script:TestRoot -Recurse -Force }
    Remove-Module ModuleManager -Force -ErrorAction SilentlyContinue
}

function New-FakeModule {
    <#
        -Dependency takes 'Name|NuGetRange' strings and writes them to PSGetModuleInfo.xml in
        PSResourceGet's format, or PowerShellGet's with -PowerShellGetFormat ('[1.0]' becomes
        RequiredVersion, '[1.0, )' MinimumVersion). -ManifestText is added to the .psd1 as is.
        -ProjectUri is written to PSGetModuleInfo.xml (with -Repository).
        -InstalledBy ('PSResourceGet' or 'PowerShellGet', with -Repository) writes the type name and
        InstalledLocation (the module root, or the version folder) that package manager writes.
        -UpdatedDate (with -Repository) adds the UpdatedDate that Update-Module (PowerShellGet) writes.
        -Guid is the manifest's GUID. By default it's the same for every version of a name, as
        with real modules, so versions of a name are one module (see Group-MMInstallation).
    #>
    param(
        [string]$Root, [string]$Name, [string]$Version, [string]$Prerelease,
        [string[]]$RequiredModules, [string]$Repository, [switch]$Unversioned, [switch]$ObjDate,
        [string[]]$Dependency, [switch]$PowerShellGetFormat, [string]$ManifestText, [string]$ProjectUri,
        [ValidateSet('PSResourceGet', 'PowerShellGet')][string]$InstalledBy, [string]$UpdatedDate,
        [string]$Guid
    )
    if (-not $Guid) { $Guid = Get-FakeModuleGuid $Name }
    $dir = if ($Unversioned) { Join-Path $Root $Name } else { Join-Path (Join-Path $Root $Name) $Version }
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $req = ''
    if ($RequiredModules) { $req = "RequiredModules = @($(($RequiredModules | ForEach-Object { "'$_'" }) -join ', '))" }
    $pre = ''
    if ($Prerelease) { $pre = "Prerelease = '$Prerelease'" }
    @"
@{
    # Prerelease = 'commented-out'
    ModuleVersion = '$Version'
    GUID = '$Guid'
    Author = 'Test Author'
    Description = 'Fake module $Name'
    $req
    $ManifestText
    PrivateData = @{ PSData = @{ $pre } }
}
"@ | Set-Content -LiteralPath (Join-Path $dir "$Name.psd1")
    if ($Repository) {
        $date = if ($ObjDate) {
            "<Obj N=`"InstalledDate`" RefId=`"1`">`n      <DT>2025-01-02T03:04:05.0000000+00:00</DT>`n    </Obj>"
        }
        else { '<DT N="InstalledDate">2025-01-02T03:04:05.0000000+00:00</DT>' }
        if ($UpdatedDate) { $date += "`n    <Obj N=`"UpdatedDate`" RefId=`"2`">`n      <DT>$UpdatedDate</DT>`n    </Obj>" }
        $project = ''
        if ($ProjectUri) { $project = "<URI N=`"ProjectUri`">$ProjectUri</URI>" }
        $installer = ''
        switch ($InstalledBy) {
            'PSResourceGet' {
                $installer = "<TN RefId=`"90`"><T>Microsoft.PowerShell.PSResourceGet.UtilClasses.ResourceType</T></TN><S N=`"InstalledLocation`">$Root</S>"
            }
            'PowerShellGet' {
                $installer = "<TN RefId=`"90`"><T>Microsoft.PowerShell.Commands.PSRepositoryItemInfo</T></TN><S N=`"InstalledLocation`">$dir</S>"
            }
        }
        $deps = ''
        if ($PSBoundParameters.ContainsKey('Dependency')) {
            $items = foreach ($d in $Dependency) {
                $depName, $range = $d.Split('|')
                if ($PowerShellGetFormat) {
                    $entries = "<En><S N=`"Key`">Name</S><S N=`"Value`">$depName</S></En>"
                    if ($range -match '^\[([^,\]]+)\]$') { $entries += "<En><S N=`"Key`">RequiredVersion</S><S N=`"Value`">$($Matches[1])</S></En>" }
                    elseif ($range -match '^\[([^,]+),') { $entries += "<En><S N=`"Key`">MinimumVersion</S><S N=`"Value`">$($Matches[1].Trim())</S></En>" }
                    "<Obj RefId=`"9`"><TNRef RefId=`"4`" /><DCT>$entries<En><S N=`"Key`">CanonicalId</S><S N=`"Value`">nuget:$depName</S></En></DCT></Obj>"
                }
                else {
                    "<Obj RefId=`"8`"><TN RefId=`"5`"><T>Microsoft.PowerShell.PSResourceGet.UtilClasses.Dependency</T></TN><Props>" +
                    "<S N=`"Name`">$depName</S><Obj N=`"VersionRange`" RefId=`"9`"><TN RefId=`"6`"><T>NuGet.Versioning.VersionRange</T></TN>" +
                    "<ToString>$range</ToString><Props><Obj N=`"MinVersion`" RefId=`"10`"><ToString>x</ToString></Obj></Props></Obj></Props></Obj>"
                }
            }
            $deps = "<Obj N=`"Dependencies`" RefId=`"7`"><TN RefId=`"4`"><T>System.Array</T></TN><LST>$($items -join '')</LST></Obj>"
        }
        @"
<Objs Version="1.1.0.1" xmlns="http://schemas.microsoft.com/powershell/2004/04">
  <Obj RefId="0"><MS>
    <S N="Name">$Name</S>
    <S N="Repository">$Repository</S>
    $project
    $installer
    $date
    $deps
  </MS></Obj>
</Objs>
"@ | Set-Content -LiteralPath (Join-Path $dir 'PSGetModuleInfo.xml')
    }
    $dir
}

function Get-FakeModuleGuid([string]$Name) {
    # The same GUID for a name every time.
    $md5 = [Security.Cryptography.MD5]::Create()
    try { [guid]::new($md5.ComputeHash([Text.Encoding]::UTF8.GetBytes($Name.ToLowerInvariant()))).ToString() }
    finally { $md5.Dispose() }
}

function Reset-FakeModules {
    <#
        Builds a fresh fake module tree and points PSModulePath at it:
          user:  MMAlpha 1.0.0, 1.1.0, 2.0.0-beta1 | MMBeta 0.5.0 (unversioned folder)
                 MMDependent 1.0.0 (requires MMGamma) | MMGamma 3.0.0 (PowerShellGet-style date)
          other: MMAlpha 0.9 (no install metadata)
    #>
    if (Test-Path $script:TestRoot) { Remove-Item $script:TestRoot -Recurse -Force }
    New-Item -ItemType Directory -Path $script:UserRoot, $script:OtherRoot -Force | Out-Null
    New-FakeModule $script:UserRoot 'MMAlpha' '1.0.0' -Repository PSGallery | Out-Null
    New-FakeModule $script:UserRoot 'MMAlpha' '1.1.0' -Repository PSGallery | Out-Null
    New-FakeModule $script:UserRoot 'MMAlpha' '2.0.0' -Prerelease 'beta1' -Repository PSGallery | Out-Null
    New-FakeModule $script:OtherRoot 'MMAlpha' '0.9' | Out-Null
    New-FakeModule $script:UserRoot 'MMBeta' '0.5.0' -Unversioned | Out-Null
    New-FakeModule $script:UserRoot 'MMDependent' '1.0.0' -RequiredModules 'MMGamma' -Repository PSGallery | Out-Null
    New-FakeModule $script:UserRoot 'MMGamma' '3.0.0' -Repository PSGallery -ObjDate | Out-Null
    # Stray non-version content should be ignored
    Set-Content -LiteralPath (Join-Path (Join-Path $script:UserRoot 'MMAlpha') 'notes.zip') -Value 'x'
    New-Item -ItemType Directory -Path (Join-Path (Join-Path $script:UserRoot 'MMAlpha') 'not-a-version') -Force | Out-Null
    Set-FakeModulePath
}

function Set-FakeModulePath {
    <#
        Points PSModulePath at the fake module tree again. PSModulePath is shared by the whole process,
        and PowerShell 7.6 (not 7.7) adds its default module folders back to it (seen in CI during
        a test that only mocks commands, so likely command lookup), after which the tests see the
        real modules. Warns with what was removed, so a new cause shows up in the test output.
    #>
    $fake = @($script:UserRoot, $script:OtherRoot) -join [IO.Path]::PathSeparator
    if ($env:PSModulePath -and $env:PSModulePath -ne $fake -and $env:PSModulePath -like "*$($script:UserRoot)*") {
        $added = @($env:PSModulePath -split [IO.Path]::PathSeparator | Where-Object { $_ -and $_ -notin $script:UserRoot, $script:OtherRoot })
        $test = $null
        try { $test = (Get-Variable -Name ____Pester -ValueOnly -ErrorAction Stop).CurrentTest.ExpandedPath } catch { $null = $_ }
        Write-Warning "PSModulePath was changed before '$test'; removed: $($added -join ', ')"
    }
    $env:PSModulePath = $fake
}

function Add-FakeFamily {
    <#
        Adds a module family to the fake tree, shaped like Az (a rollup that pins exact versions
        of its members, which depend on a shared core module):
          MMRoll 1.0.0       needs MMRoll.Core [1.0.0], MMRoll.Extra [1.0.0]   (PowerShellGet format)
          MMRoll 2.0.0       needs MMRoll.Core [2.0.0], MMRoll.Extra [1.0.0]   (PSResourceGet format)
          MMRoll.Core        1.0.0, 2.0.0, 3.0.0
          MMRoll.Extra 1.0.0 needs MMRoll.Core [1.0.0, )
    #>
    New-FakeModule $script:UserRoot 'MMRoll' '1.0.0' -Repository PSGallery -Dependency 'MMRoll.Core|[1.0.0]', 'MMRoll.Extra|[1.0.0]' -PowerShellGetFormat | Out-Null
    New-FakeModule $script:UserRoot 'MMRoll' '2.0.0' -Repository PSGallery -Dependency 'MMRoll.Core|[2.0.0]', 'MMRoll.Extra|[1.0.0]' | Out-Null
    foreach ($v in '1.0.0', '2.0.0', '3.0.0') {
        New-FakeModule $script:UserRoot 'MMRoll.Core' $v -Repository PSGallery -Dependency @() | Out-Null
    }
    New-FakeModule $script:UserRoot 'MMRoll.Extra' '1.0.0' -Repository PSGallery -Dependency 'MMRoll.Core|[1.0.0, )' | Out-Null
}

function Set-FakeGalleryCache {
    <#
        Prefills the module's repository lookup cache so the update cmdlets work without the network:
        MMAlpha 2.0.0 (update), MMBeta not found, MMDependent 1.0.0 (up to date), MMGamma 2.5.0 (local newer).
    #>
    InModuleScope ModuleManager {
        $script:MMRepositories = @('PSGallery')
        $script:MMGalleryCache = @{}
        $now = [datetime]::UtcNow
        function Add-Fake($name, $pre, $status, $version) {
            $script:MMGalleryCache[(Get-MMCacheKey $name 'PSGallery' $pre)] = [pscustomobject]@{
                RequestedName = $name; Name = $name; Repository = 'PSGallery'; Prerelease = $pre; Status = $status
                Version = $version; ModuleVersion = $(if ($version) { [version]$version }); PrereleaseLabel = $null
                PublishedDate = $now; Error = $null; CachedAt = $now
            }
        }
        Add-Fake 'MMAlpha' $true 'Found' '2.0.0'
        Add-Fake 'MMBeta' $false 'NotFound' $null
        Add-Fake 'MMDependent' $false 'Found' '1.0.0'
        Add-Fake 'MMGamma' $false 'Found' '2.5.0'
    }
}

# Options for New-MMTuiState (pass into InModuleScope with -Parameters @{ Options = $TuiOptions }).
$TuiOptions = @{ Name = '*'; Exclude = $null; Scope = $null; IncludeSystem = $false; IncludePrerelease = $false; Repository = $null; ThrottleLimit = 4 }
