function Update-ManagedModule {
    <#
    .SYNOPSIS
        Installs the latest version of one or more modules.

    .DESCRIPTION
        Checks each module against its repository (using cached results from
        Get-ManagedModuleUpdate where available) and installs the newest version alongside
        the existing ones. Modules that are already up to date are skipped.

        Given the results of Get-ManagedModuleUpdate from the pipeline, it installs the versions
        they list, so what was asked for there (such as -NoMajor) applies here too. With
        -Repository, -IncludePrerelease, -NoMajor or -IgnoreHold here, the modules are checked again.

        By default the new version is installed into the same scope as the newest
        version you already have. Installing for AllUsers requires an elevated session.

        Each module is updated with the package manager that installed it (PowerShellGet or
        Microsoft.PowerShell.PSResourceGet), when that is available, so the module is still
        recognised by that package manager's own commands, such as Update-Module or
        Update-PSResource. Modules with no install record are updated with PSResourceGet when
        available, otherwise PowerShellGet. You're warned when a module has to be updated with the
        other package manager: when the one that installed it isn't available, or for a
        prerelease when that is PowerShellGet 1.x, which can't install prereleases.

        Dependencies:
          - The package manager installs any dependencies the new version needs.
          - When several modules are updated together, modules are updated after the modules
            they depend on (for example Az.Accounts, then the Az.* modules, then Az).
          - A module that an earlier update in the same run already installed as a dependency
            is skipped. -Verbose and -PassThru show which module each one came with.
          - If a module loaded in this session is older than a new version needs (for example
            Az.Accounts), you're warned before anything is installed, because the new version
            can't be used until you start a new session.
          - -RemoveOldVersions runs once at the end, for every module that was updated
            (including dependencies), and keeps any old version another installed module still
            depends on.

        What each update replaced is recorded, so Undo-ManagedModuleUpdate can go back to it.

    .PARAMETER Name
        One or more module names. Wildcards are supported. Accepts pipeline input from
        Get-ManagedModule and Get-ManagedModuleUpdate. A name (not a wildcard pattern) that isn't
        installed is an error.

    .PARAMETER Exclude
        Leave out modules with these names. Wildcards are supported. For example,
        Update-ManagedModule * -Exclude Az* updates everything but Az.

    .PARAMETER Scope
        Install the new version into this scope instead of the existing one.

    .PARAMETER Repository
        Install from this repository instead of the one the module came from.

    .PARAMETER IncludePrerelease
        Allow updating to a prerelease version.

    .PARAMETER NoMajor
        Don't update to a new major version (such as 2.x to 3.0), which by convention is where
        breaking changes go: update to the newest version of the major version installed instead,
        if there's a newer one.

    .PARAMETER IgnoreHold
        Update held modules too (see Set-ManagedModuleHold), to their newest version.

    .PARAMETER RemoveOldVersions
        After updating, uninstall the older versions of the updated modules (and of any
        dependencies installed with them), except versions other installed modules depend on.
        With -WhatIf, also says which old versions it would remove (not including those of
        dependencies the updates would install, which can't be known until they're installed).

    .PARAMETER TrustRepository
        Don't prompt when installing from an untrusted repository.

    .PARAMETER PassThru
        Output the inventory entry of each updated module. Modules installed as a dependency of
        another update have an UpdatedAsDependencyOf property naming that module. Each module is
        output as soon as it's updated, or, with -RemoveOldVersions, once the old versions have
        been removed, so it shows the versions that are left.

    .EXAMPLE
        Update-ManagedModule Pester

        Installs the latest version of Pester alongside the existing versions, in the same scope.

    .EXAMPLE
        Get-ManagedModuleUpdate -Outdated | Update-ManagedModule -RemoveOldVersions

        Updates every module that has a newer version available, then removes the old versions.

    .EXAMPLE
        Update-ManagedModule * -NoMajor -Exclude Pester

        Updates every module except Pester, staying on the major version each is on.

    .EXAMPLE
        Update-ManagedModule * -WhatIf

        Shows what would be updated without installing anything.

    .EXAMPLE
        Get-ManagedModuleUpdate -Outdated | Update-ManagedModule -RemoveOldVersions -WhatIf

        Shows which modules would be updated, and which old versions would then be removed and
        how much space that would free, without changing anything.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('ModuleManager.ModuleInfo')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '', Justification = 'ShouldProcess is called by Test-MMShouldProcess, using the $PSCmdlet this cmdlet passes to it.')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [SupportsWildcards()]
        [string[]]$Name,

        [SupportsWildcards()]
        [string[]]$Exclude,

        [ValidateSet('CurrentUser', 'AllUsers')]
        [string]$Scope,

        [string]$Repository,

        [switch]$IncludePrerelease,

        [switch]$NoMajor,

        [switch]$IgnoreHold,

        [switch]$RemoveOldVersions,

        [switch]$TrustRepository,

        [switch]$PassThru
    )

    begin {
        $names = [System.Collections.Generic.List[string]]::new()
        # Results piped from Get-ManagedModuleUpdate, used as they are unless this command is given
        # its own options for which version to install.
        $piped = [System.Collections.Generic.List[object]]::new()
        $recheck = $Repository -or $IncludePrerelease -or $NoMajor -or $IgnoreHold
    }
    process {
        # $_ is only this command's own input when something is piped to it.
        if (-not $recheck -and $MyInvocation.ExpectingInput -and $_ -and $_.PSObject.TypeNames -contains 'ModuleManager.ModuleUpdate') {
            if (-not $Exclude -or -not (Test-MMNameMatch -Name $_.Name -Pattern $Exclude)) { $piped.Add($_) }
            return
        }
        foreach ($n in $Name) { $names.Add($n) }
    }
    end {
        $updates = @($piped)
        if ($names.Count) {
            $updates += @(Get-ManagedModuleUpdate -Name $names -Exclude $Exclude -Repository $Repository -IncludePrerelease:$IncludePrerelease `
                    -NoMajor:$NoMajor -IgnoreHold:$IgnoreHold)
        }
        $pending = [System.Collections.Generic.List[object]]::new()
        foreach ($u in $updates) {
            switch ($u.Status) {
                'UpdateAvailable' { $pending.Add($u) }
                'NotInRepository' {
                    # Says why when the repository's module of that name is a different one (see Get-MMDifferentModuleNote).
                    if ([string]$u.Error -like '*is a different module with the same name*') { Write-Verbose "$($u.Error) Skipping." }
                    else { Write-Verbose "$($u.Name) was not found in $($u.Repository); skipping." }
                }
                'Held' {
                    $why = ''
                    if ($u.HoldReason -eq '-NoMajor') { $why = ' (-NoMajor)' } elseif ($u.HoldReason) { $why = " ($($u.HoldReason))" }
                    Write-Verbose "$($u.Name) $($u.InstalledVersion) is held at $($u.Hold)$why, so it isn't updated to $($u.LatestVersion); skipping. Use -IgnoreHold to update it anyway."
                }
                'Unlisted' { Write-Verbose "$($u.Name) has been unlisted from $($u.Repository); skipping." }
                'VersionUnlisted' { Write-Verbose "$($u.Name) $($u.InstalledVersion) has been unlisted from $($u.Repository), and there's no newer version; skipping." }
                'Error' { Write-Warning "Could not check $($u.Name) in $($u.Repository): $($u.Error)" }
                default { Write-Verbose "$($u.Name) $($u.InstalledVersion) is $($u.Status); skipping." }
            }
        }
        if (-not $pending.Count) { return }

        # Dependencies first (e.g. Az.Accounts, then Az.*, then Az), so each install finds what it
        # needs already in place, and a dependency's own update is never undone by a later one.
        $pending = @(Get-MMUpdateOrder -Update $pending.ToArray())

        foreach ($c in (Get-MMLoadedDependencyConflict -Update $pending)) {
            Write-Warning ("$($c.Name) $($c.LoadedVersion) is loaded in this session, but $(Format-MMRequiredBy $c.RequiredBy.ToArray()). " +
                "The updates will install, but start a new session to use them.")
        }

        # Name -> what was installed and, for modules pulled in by another module's install, which one.
        $updated = [ordered]@{}
        $activity = 'Updating modules'
        $total = $pending.Count
        $done = 0
        $versions = $null
        # With -WhatIf -RemoveOldVersions, the versions that would be installed.
        $planned = [System.Collections.Generic.List[object]]::new()

        # With -PassThru, each module is output as soon as it's updated (with any dependencies
        # installed with it), so callers can report progress as it happens. With -RemoveOldVersions,
        # it's output at the end instead, so it shows the versions left after the removal.
        $stream = $PassThru -and -not $RemoveOldVersions
        $emit = {
            param([string[]]$Names)
            foreach ($m in (Get-ManagedModule -Name $Names)) {
                $m | Add-Member -NotePropertyName UpdatedAsDependencyOf -NotePropertyValue $updated[$m.Name].DependencyOf -Force -PassThru
            }
        }

        try {
            foreach ($u in $pending) {
                $latest = $u.LatestVersion

                # An earlier install in this run may already have installed this as a dependency, or
                # it may have been updated since the piped result was made.
                if ($updated.Count -or $piped.Contains($u)) {
                    $bound = ConvertTo-MMVersionBound $latest
                    $now = @(Get-MMSortedInstallation @(Get-MMInstalledVersion -Name $u.Name))
                    if ($now.Count -and (Compare-MMVersion $now[0].ModuleVersion $now[0].Prerelease $bound.Version $bound.Prerelease) -ge 0) {
                        $by = 'an earlier update'
                        if ($updated.Contains($u.Name) -and $updated[$u.Name].DependencyOf) { $by = $updated[$u.Name].DependencyOf }
                        if (-not $updated.Count) {
                            Write-Verbose "$($u.Name) $($now[0].Version) is already installed; skipping."
                            $done++
                            continue
                        }
                        Write-Verbose "$($u.Name) $($now[0].Version) was already installed as a dependency of $by; skipping."
                        if (-not $updated.Contains($u.Name)) {
                            $updated[$u.Name] = [pscustomobject]@{ Name = $u.Name; Version = $now[0].Version; DependencyOf = $by }
                            if ($stream) { & $emit $u.Name }
                        }
                        $done++
                        continue
                    }
                }

                $targetScope = $Scope
                if (-not $targetScope) {
                    $newest = $u.Installations[0].Scope
                    if ($newest -in 'CurrentUser', 'AllUsers') { $targetScope = $newest } else { $targetScope = 'CurrentUser' }
                }
                # With -WhatIf, say it would need administrator rather than failing.
                $needsAdmin = $targetScope -eq 'AllUsers' -and -not $script:MMTuiWhatIf -and -not (Test-MMIsAdmin)
                if ($needsAdmin -and -not $WhatIfPreference) {
                    Write-Error -Message "Updating $($u.Name) for all users requires an elevated session. Run as administrator or use -Scope CurrentUser." `
                        -Category PermissionDenied -TargetObject $u.Name -ErrorId 'ModuleManager.RequiresElevation'
                    continue
                }

                # The newest version with an install record says which package manager to keep using.
                $installedBy = @($u.Installations | Where-Object { $_.PSObject.Properties['InstalledBy'] -and $_.InstalledBy } |
                        Select-Object -First 1 -ExpandProperty InstalledBy)
                $installedBy = if ($installedBy.Count) { [string]$installedBy[0] } else { '' }

                $isPre = $latest -match '-'
                $target = "$($u.Name) $($u.InstalledVersion) -> $latest ($targetScope, from $($u.Repository)$(if ($needsAdmin) { ', needs administrator' }))"
                if (-not (Test-MMShouldProcess $PSCmdlet $target 'Update module')) {
                    # With -WhatIf, note the version it would install, so -RemoveOldVersions can say
                    # which old versions it would then remove.
                    if ($RemoveOldVersions -and ($WhatIfPreference -or $script:MMTuiWhatIf)) {
                        # A copy of the newest installed version, so it has every property the others do.
                        $bound = ConvertTo-MMVersionBound $latest
                        $stand = $u.Installations[0].PSObject.Copy()
                        $props = @{
                            Version = [string]$latest; ModuleVersion = $bound.Version; Prerelease = $bound.Prerelease
                            Scope = $targetScope; Repository = $u.Repository; IsLoaded = $false; IsPlanned = $true
                            ModuleBase = "(would be installed)\$($u.Name)\$latest"
                            Dependencies = @($(if ($u.PSObject.Properties['LatestDependencies']) { $u.LatestDependencies }))
                        }
                        foreach ($p in $props.Keys) { $stand | Add-Member -NotePropertyName $p -NotePropertyValue $props[$p] -Force }
                        $planned.Add($stand)
                    }
                    continue
                }

                $percent = [int](100 * $done / [Math]::Max($total, 1))
                Write-Progress -Activity $activity -Status "$($done + 1) of $total`: $($u.Name) $($u.InstalledVersion) -> $latest" `
                    -PercentComplete $percent
                $done++

                if ($null -eq $versions) { $versions = Get-MMNewestVersionMap }
                try {
                    Invoke-MMInstall -Name $u.Name -Version $latest -Prerelease $isPre -Repository $u.Repository `
                        -Scope $targetScope -TrustRepository:$TrustRepository -InstalledBy $installedBy
                }
                catch {
                    Write-Error -Message "Failed to update $($u.Name): $($_.Exception.Message)" -Category InvalidResult `
                        -TargetObject $u.Name -ErrorId 'ModuleManager.UpdateFailed'
                    $versions = Get-MMNewestVersionMap
                    continue
                }
                $updated[$u.Name] = [pscustomobject]@{ Name = $u.Name; Version = $latest; DependencyOf = $null }
                # What was replaced, for Undo-ManagedModuleUpdate.
                $replaced = [System.Collections.Generic.List[object]]::new()
                $from = $u.Installations[0]
                $repository = $from.Repository
                if (-not $repository) { $repository = $u.Repository }
                $replaced.Add(@{ Name = $u.Name; From = $u.InstalledVersion; To = $latest; Repository = $repository; InstalledBy = $installedBy })
                Write-Verbose "Updated $target"

                # Anything else whose newest version changed was installed as a dependency of this module.
                $after = Get-MMNewestVersionMap
                $installed = [System.Collections.Generic.List[string]]::new()
                $installed.Add($u.Name)
                foreach ($key in $after.Keys) {
                    $new = $after[$key]
                    if ($key -eq $u.Name.ToLowerInvariant() -or $updated.Contains($new.Name)) { continue }
                    if ($versions.ContainsKey($key) -and $versions[$key].Version -ge $new.Version) { continue }
                    $updated[$new.Name] = [pscustomobject]@{ Name = $new.Name; Version = [string]$new.Version; DependencyOf = $u.Name }
                    $installed.Add($new.Name)
                    Write-Verbose "Installed $($new.Name) $($new.Version) as a dependency of $($u.Name)."
                    if (-not $versions.ContainsKey($key)) { continue }
                    # Folder names don't have prerelease labels, so read the two versions.
                    $was = $null; $now = $null
                    foreach ($i in @(Get-MMInstalledVersion -Name $new.Name)) {
                        if ($i.ModuleVersion -eq $versions[$key].Version) { $was = $i } elseif ($i.ModuleVersion -eq $new.Version) { $now = $i }
                    }
                    if ($was -and $now) { $replaced.Add(@{ Name = $new.Name; From = $was.Version; To = $now.Version; Repository = $was.Repository; InstalledBy = $was.InstalledBy }) }
                }
                Update-MMUpdateHistory -Add $replaced.ToArray()
                $versions = $after
                if ($stream) { & $emit $installed.ToArray() }

                if ($u.IsLoaded) {
                    Write-Warning "$($u.Name) is loaded in this session. Start a new session (or Remove-Module and Import-Module) to use $latest."
                }
            }

            # Removing old versions once at the end, for everything updated, lets old versions that
            # depend on each other (an old Az rollup and the Az.* versions it pins) go together.
            if ($RemoveOldVersions -and $updated.Count) {
                Write-Progress -Activity $activity -Status 'Removing old versions' -PercentComplete 100
                Uninstall-ManagedModule -Name @($updated.Keys) -OldVersions -Confirm:$false -WhatIf:$false
            }
            # With -WhatIf nothing was installed: say what would be removed once it was. Versions
            # the updates would install as dependencies can't be known, so aren't included.
            elseif ($RemoveOldVersions -and $planned.Count) {
                $tally = @{ Removed = 0; Bytes = 0L; WhatIf = 0; WhatIfBytes = 0L }
                Remove-MMOldVersion -Name @($planned.ToArray().Name) -Planned $planned.ToArray() -Tally $tally -Cmdlet $PSCmdlet | Out-Null
                Write-MMRemovalSummary -Tally $tally -Cmdlet $PSCmdlet
            }
        }
        finally { Write-Progress -Activity $activity -Completed }

        if ($PassThru -and -not $stream -and $updated.Count) { & $emit @($updated.Keys) }
    }
}
