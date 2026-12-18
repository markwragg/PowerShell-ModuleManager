function Test-ManagedModule {
    <#
    .SYNOPSIS
        Checks installed modules for problems: missing dependencies, broken or leftover folders, and modules OneDrive keeps online only.

    .DESCRIPTION
        Outputs one object per problem found, with its Severity (Error, Warning or Information),
        the kind of Issue, the module, and a Message saying what's wrong and what to do. Outputs
        nothing when everything is fine.

        Issues:
          MissingDependency      (Error) A module needs another module, or a version of it, that
                                 isn't installed, so loading it fails. Checked for the newest
                                 version of each module, or every version with -AllVersions.
          NoManifest             (Error) A version folder has no module manifest, so PowerShell
                                 can't load it and Get-ManagedModule doesn't list it: usually
                                 what's left of a failed install or uninstall.
          OnlineOnly             (Error) Files of a module in a OneDrive folder are online-only
                                 (Files On-Demand), so loading it downloads them, and fails
                                 offline. One issue per module: Version lists the versions.
          OneDrive               (Warning) A module folder on PSModulePath is in OneDrive, which
                                 syncs every module to the cloud and can make files online-only.
          Leftover               (Warning) A temporary folder left by a move or uninstall that
                                 was stopped part-way (*.mmmove-* or *.mmremove-*).
          EmptyFolder            (Information) A module or version folder with nothing in it.

    .PARAMETER Name
        Only check these modules. Wildcards are supported. OneDrive and leftover folders are
        checked whatever the names.

    .PARAMETER Exclude
        Leave out modules with these names. Wildcards are supported.

    .PARAMETER Scope
        Only check modules installed in these scopes. Dependencies are looked for in every scope.

    .PARAMETER AllVersions
        Check the dependencies of every installed version, not just the newest of each module.
        An old version that needs a version of another module that has since been removed is
        reported too.

    .PARAMETER IncludeSystem
        Also check modules that ship with PowerShell or Windows.

    .EXAMPLE
        Test-ManagedModule

        Checks every module, and lists the problems found.

    .EXAMPLE
        Test-ManagedModule | Where-Object Severity -EQ Error

        Lists only the problems that stop a module loading.

    .EXAMPLE
        Test-ManagedModule Az.* -AllVersions

        Checks that every installed version of the Az modules has the modules it needs.
    #>
    [CmdletBinding()]
    [OutputType('ModuleManager.HealthIssue')]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [SupportsWildcards()]
        [string[]]$Name = '*',

        [SupportsWildcards()]
        [string[]]$Exclude,

        [ValidateSet('CurrentUser', 'AllUsers', 'System', 'Other')]
        [string[]]$Scope,

        [switch]$AllVersions,

        [switch]$IncludeSystem
    )

    begin { $names = [System.Collections.Generic.List[string]]::new() }
    process { foreach ($n in $Name) { $names.Add($n) } }
    end {
        if ($names.Count -eq 0) { $names.Add('*') }
        $issue = {
            param([string]$Severity, [string]$Issue, [string]$Module, [string]$Version, [string]$InScope, [string]$Path, [string]$Message)
            [pscustomobject]@{
                PSTypeName = 'ModuleManager.HealthIssue'
                Severity   = $Severity
                Issue      = $Issue
                Name       = $Module
                Version    = $Version
                Scope      = $InScope
                Message    = $Message
                Path       = $Path
            }
        }
        $wanted = { param([string]$n) (Test-MMNameMatch $n $names) -and -not ($Exclude -and (Test-MMNameMatch $n $Exclude)) }

        # --- Dependencies, checked against everything installed (System included).
        $all = @(Get-MMInstalledVersion -IncludeSystem)
        $byName = @{}
        foreach ($i in $all) {
            $key = $i.Name.ToLowerInvariant()
            if (-not $byName.ContainsKey($key)) { $byName[$key] = [System.Collections.Generic.List[object]]::new() }
            $byName[$key].Add($i)
        }
        $checked = @($all | Where-Object {
                (& $wanted $_.Name) -and
                ($IncludeSystem -or $Scope -contains 'System' -or $_.Scope -ne 'System') -and
                (-not $Scope -or $Scope -contains $_.Scope)
            })
        Write-MMNotFound -Name $names -Found $checked -Scope $Scope -IncludeSystem:$IncludeSystem -Exclude $Exclude -Cmdlet $PSCmdlet
        $modules = @(Group-MMInstallation -Installation $checked)
        foreach ($m in $modules) {
            $versions = @($m.Installations | Select-Object -First 1)
            if ($AllVersions) { $versions = @($m.Installations) }
            foreach ($v in $versions) {
                if ($v.PSObject.Properties['DependenciesKnown'] -and -not $v.DependenciesKnown) { continue }
                foreach ($dep in @($v.Dependencies)) {
                    if (-not $dep -or -not $dep.Name -or $dep.Name -eq $v.Name) { continue }
                    $installed = @()
                    if ($byName.ContainsKey($dep.Name.ToLowerInvariant())) { $installed = @($byName[$dep.Name.ToLowerInvariant()]) }
                    $need = $dep.Name
                    if ($dep.VersionRange) { $need = "$need $($dep.VersionRange)" }
                    if (-not $installed) {
                        & $issue 'Error' 'MissingDependency' $v.Name $v.Version $v.Scope $v.ModuleBase "$($v.Name) $($v.Version) needs $need, which isn't installed. Install it, or reinstall $($v.Name)."
                        continue
                    }
                    if (-not $dep.VersionRange) { continue }
                    $inRange = @($installed | Where-Object { Test-MMVersionInRange $_.ModuleVersion $_.Prerelease $dep.VersionRange })
                    if ($inRange) { continue }
                    $have = @(Get-MMSortedInstallation $installed | ForEach-Object { $_.Version } | Select-Object -Unique) -join ', '
                    & $issue 'Error' 'MissingDependency' $v.Name $v.Version $v.Scope $v.ModuleBase "$($v.Name) $($v.Version) needs $need, but only $have is installed. Install a version it can use, or update $($v.Name)."
                }
            }
        }

        # --- Folders: versions with no manifest, leftovers, empty module folders, and OneDrive.
        $oneDrive = @(foreach ($variable in 'OneDrive', 'OneDriveCommercial', 'OneDriveConsumer') {
                $value = [Environment]::GetEnvironmentVariable($variable)
                if ($value) { $value.TrimEnd('\', '/') }
            }) | Select-Object -Unique
        $leftover = [regex]::new('\.mm(?:move|remove)-[0-9a-f]{8}$', 'IgnoreCase')
        # File attributes Files On-Demand gives a file that's only in the cloud: Offline, RecallOnOpen and
        # RecallOnDataAccess (which [IO.FileAttributes] doesn't name, so as numbers).
        $onlineOnly = 0x1000 -bor 0x40000 -bor 0x400000

        foreach ($root in (Get-MMModuleRoot)) {
            if (-not $root.Exists) { continue }
            if ($Scope -and $Scope -notcontains $root.Scope) { continue }
            if ($root.Scope -eq 'System' -and -not ($IncludeSystem -or $Scope -contains 'System')) { continue }
            $inOneDrive = @($oneDrive | Where-Object { Test-MMPathUnder $root.Path $_ }).Count -gt 0
            if ($inOneDrive) {
                & $issue 'Warning' 'OneDrive' '' '' $root.Scope $root.Path ("$($root.Path) is in OneDrive, which syncs every module to the cloud and can make their files online-only, " +
                    "so loading a module is slow or fails offline. In OneDrive, set the folder to 'Always keep on this device', or move the modules to AllUsers with Move-ManagedModule.")
            }

            $moduleDirs = @()
            try { $moduleDirs = [IO.Directory]::GetDirectories($root.Path) } catch { Write-Verbose "Cannot read $($root.Path): $($_.Exception.Message)"; continue }
            [Array]::Sort($moduleDirs, [StringComparer]::OrdinalIgnoreCase)
            foreach ($moduleDir in $moduleDirs) {
                $moduleName = [IO.Path]::GetFileName($moduleDir)
                if ($leftover.IsMatch($moduleName)) {
                    & $issue 'Warning' 'Leftover' $leftover.Replace($moduleName, '') '' $root.Scope $moduleDir "$moduleDir was left by a move or uninstall that was stopped part-way. If the module is installed and works, delete the folder."
                    continue
                }
                if (-not (& $wanted $moduleName)) { continue }
                $entries = @()
                try { $entries = @([IO.Directory]::EnumerateFileSystemEntries($moduleDir)) } catch { Write-Debug $_; continue }
                if (-not $entries) {
                    & $issue 'Information' 'EmptyFolder' $moduleName '' $root.Scope $moduleDir "$moduleDir is empty. It can be deleted."
                    continue
                }
                # Versions with online-only files, reported together for the module.
                $offline = [System.Collections.Generic.List[version]]::new()
                foreach ($versionDir in @([IO.Directory]::GetDirectories($moduleDir))) {
                    $folder = [IO.Path]::GetFileName($versionDir)
                    if ($leftover.IsMatch($folder)) {
                        & $issue 'Warning' 'Leftover' $moduleName $leftover.Replace($folder, '') $root.Scope $versionDir "$versionDir was left by a move or uninstall that was stopped part-way. If $moduleName works, delete the folder."
                        continue
                    }
                    $folderVersion = $null
                    if (-not [version]::TryParse($folder, [ref]$folderVersion)) { continue }
                    $installScope = $root.Scope
                    $isEmpty = $true
                    try { $isEmpty = -not [IO.Directory]::EnumerateFileSystemEntries($versionDir).GetEnumerator().MoveNext() } catch { Write-Debug $_ }
                    if ($isEmpty) {
                        & $issue 'Information' 'EmptyFolder' $moduleName $folder $installScope $versionDir "$versionDir is empty. It can be deleted."
                        continue
                    }
                    if (-not [IO.File]::Exists([IO.Path]::Combine($versionDir, "$moduleName.psd1"))) {
                        & $issue 'Error' 'NoManifest' $moduleName $folder $installScope $versionDir ("$moduleName $folder has no module manifest ($moduleName.psd1), so PowerShell can't load it. " +
                            "It's usually what's left of a failed install or uninstall: delete the folder, and reinstall the module if you need that version.")
                        continue
                    }
                    if (-not $inOneDrive) { continue }
                    # The files at the top of the version folder (its manifest, script module and DLLs) are
                    # the ones loading it reads first; looking only at those keeps a large OneDrive quick.
                    $count = 0
                    try {
                        foreach ($f in [IO.DirectoryInfo]::new($versionDir).EnumerateFiles()) {
                            if ([int]$f.Attributes -band $onlineOnly) { $count++ }
                        }
                    }
                    catch { Write-Debug $_ }
                    if ($count) { $offline.Add($folderVersion) }
                }
                if ($offline.Count) {
                    $offline.Sort()
                    $offline.Reverse()
                    $list = ($offline | ForEach-Object { [string]$_ }) -join ', '
                    $which = "$moduleName $list has"
                    if ($offline.Count -gt 1) { $which = "$($offline.Count) versions of $moduleName have" }
                    & $issue 'Error' 'OnlineOnly' $moduleName $list $root.Scope $moduleDir ("$which files that are online-only in OneDrive, so loading the module downloads them, and fails offline. " +
                        "In OneDrive, set $moduleDir to 'Always keep on this device', or remove the versions you don't need (Uninstall-ManagedModule $moduleName -OldVersions).")
                }
            }
        }
    }
}
