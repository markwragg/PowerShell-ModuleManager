function Get-MMInstalledVersion {
    <#
    .SYNOPSIS
        Lists every installed module version on PSModulePath, quickly.

    .DESCRIPTION
        Fast scan of every module version on PSModulePath. Much quicker than
        Get-Module -ListAvailable because it only reads folder names and manifests as text.
    #>
    [CmdletBinding()]
    param(
        [string[]]$Name = '*',
        # Names (wildcards allowed) to leave out.
        [string[]]$Exclude,
        [string[]]$Scope,
        [switch]$IncludeSystem
    )

    $loaded = @{}
    foreach ($m in (Get-MMLoadedModule)) {
        if ($m.ModuleBase) { $loaded[(Get-MMPathKey $m.ModuleBase)] = $true }
    }

    # Scopes wanted: -Scope, or every scope but System unless -IncludeSystem.
    $wanted = @('CurrentUser', 'AllUsers', 'Other')
    if ($Scope) { $wanted = @($Scope) } elseif ($IncludeSystem) { $wanted += 'System' }

    foreach ($root in (Get-MMModuleRoot)) {
        if (-not $root.Exists) { continue }
        # Versions in the all users folder can be System ones that ship with Windows (see
        # Test-MMWindowsOwned), so that folder is read when either is wanted, and its versions
        # are checked one by one when only one of them is.
        $check = $false
        if ($root.Scope -eq 'AllUsers') {
            $check = ($wanted -contains 'AllUsers') -ne ($wanted -contains 'System')
            if (-not $check -and $wanted -notcontains 'AllUsers') { continue }
        }
        elseif ($wanted -notcontains $root.Scope) { continue }

        $moduleDirs = @()
        try { $moduleDirs = [IO.Directory]::GetDirectories($root.Path) }
        catch { Write-Verbose "Cannot read $($root.Path): $($_.Exception.Message)"; continue }
        # Folder order is alphabetical on Windows but unspecified on Linux, so sort it to give the
        # same output (and the same order in messages) everywhere.
        [Array]::Sort($moduleDirs, [StringComparer]::OrdinalIgnoreCase)

        foreach ($moduleDir in $moduleDirs) {
            $moduleName = [IO.Path]::GetFileName($moduleDir)
            if (-not (Test-MMNameMatch -Name $moduleName -Pattern $Name)) { continue }
            if ($Exclude -and (Test-MMNameMatch -Name $moduleName -Pattern $Exclude)) { continue }

            $found = [System.Collections.Generic.List[object]]::new()
            $subDirs = @()
            try { $subDirs = [IO.Directory]::GetDirectories($moduleDir) } catch { Write-Debug $_ }
            $versions = [System.Collections.Generic.List[object]]::new()
            $highest = $null
            foreach ($versionDir in $subDirs) {
                $folderVersion = $null
                if (-not [version]::TryParse([IO.Path]::GetFileName($versionDir), [ref]$folderVersion)) { continue }
                $psd1 = [IO.Path]::Combine($versionDir, "$moduleName.psd1")
                if (-not [IO.File]::Exists($psd1)) { continue }
                $versions.Add(@($folderVersion, $versionDir, $psd1))
                if ($null -eq $highest -or $folderVersion -gt $highest) { $highest = $folderVersion }
            }

            if ($versions.Count) {
                # Only the newest version's description/author/dependencies are shown or used,
                # so older versions get a lighter read (just the prerelease label).
                # Oldest first, by version rather than folder name (so 9.0 comes before 10.0).
                $versions.Sort([Comparison[object]] { param($a, $b) $a[0].CompareTo($b[0]) })
                foreach ($v in $versions) {
                    $found.Add((New-MMInstalledVersion -Name $moduleName -FolderVersion $v[0] -ModuleBase $v[1] `
                                -ManifestPath $v[2] -Root $root -Loaded $loaded -Full ($v[0] -eq $highest)))
                }
            }
            else {
                # Unversioned layout: <root>\<Name>\<Name>.psd1 (common for built-in modules)
                $psd1 = [IO.Path]::Combine($moduleDir, "$moduleName.psd1")
                if ([IO.File]::Exists($psd1)) {
                    $found.Add((New-MMInstalledVersion -Name $moduleName -FolderVersion $null -ModuleBase $moduleDir `
                                -ManifestPath $psd1 -Root $root -Loaded $loaded))
                }
                else {
                    foreach ($ext in 'psm1', 'dll') {
                        if ([IO.File]::Exists([IO.Path]::Combine($moduleDir, "$moduleName.$ext"))) {
                            $found.Add((New-MMInstalledVersion -Name $moduleName -FolderVersion $null -ModuleBase $moduleDir `
                                        -ManifestPath $null -Root $root -Loaded $loaded))
                            break
                        }
                    }
                }
            }
            foreach ($i in $found) { if (-not $check -or $wanted -contains $i.Scope) { $i } }
        }
    }
}
