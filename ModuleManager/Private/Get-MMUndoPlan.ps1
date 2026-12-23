function Get-MMUndoPlan {
    <#
    .SYNOPSIS
        Works out how to undo the last update of each module, or why it can't be undone.

    .DESCRIPTION
        Changes nothing. Returns one object per module:

          Name, Version       The module and its newest installed version
          Previous            The version to go back to
          Install             Whether that has to be installed, as it isn't here any more
          Scope, Repository, InstalledBy   How to install it
          Remove              The installed versions newer than it, to remove
          Problem, ErrorId    Why it can't be undone, or $null

        The previous version is -Version, or else what the last recorded update replaced (see
        Update-MMUpdateHistory), if that update is what's installed now, or else the next version
        down that's installed. A wildcard pattern only matches modules with a recorded update, so
        that * doesn't take every module with an old version installed back to it.

        Modules undone together can depend on each other, so whether anything still needs the
        versions being removed is checked for all of them at once. One that has to stay can need
        another to stay, so that's repeated until nothing changes.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string[]]$Name,
        [string[]]$Exclude,
        [string]$Version,
        [string]$Repository,
        # Allow versions that are loaded, or that other modules need.
        [switch]$Force,
        # Don't report needing administrator rights as a problem: the caller deals with it.
        [switch]$IgnoreElevation
    )

    $all = @(Get-MMInstalledVersion -IncludeSystem)
    $history = @(Read-MMUpdateHistory)
    $noAdmin = -not $IgnoreElevation -and (Test-MMRemovalNeedsAdmin)
    $compare = { param($Installation, $Bound) Compare-MMVersion $Installation.ModuleVersion $Installation.Prerelease $Bound.Version $Bound.Prerelease }

    # Name -> whether it was given by name, rather than matched by a pattern.
    $wanted = [ordered]@{}
    foreach ($n in $Name) {
        if (-not $n) { continue }
        $exact = -not [WildcardPattern]::ContainsWildcardCharacters($n)
        $found = @($all | Where-Object { Test-MMNameMatch $_.Name $n } | ForEach-Object { $_.Name } | Select-Object -Unique)
        if ($exact -and -not $found) { $found = @($n) }
        foreach ($f in $found) {
            if ($Exclude -and (Test-MMNameMatch $f $Exclude)) { continue }
            if (-not $wanted.Contains($f)) { $wanted[$f] = $exact } elseif ($exact) { $wanted[$f] = $true }
        }
    }

    $plans = @(foreach ($n in @($wanted.Keys)) {
            $plan = [pscustomobject]@{
                Name = $n; Version = $null; Previous = $null; Install = $false; Scope = 'CurrentUser'; Repository = $null; InstalledBy = ''
                Remove = @(); Problem = $null; ErrorId = $null
            }
            $fail = { param([string]$Id, [string]$Text) $plan.ErrorId = "ModuleManager.$Id"; $plan.Problem = $Text; $plan }

            # Not a different module of the same name that ships with PowerShell or Windows.
            $modules = @(Group-MMInstallation -Installation @($all | Where-Object { $_.Name -eq $n }) |
                    Where-Object { @($_.Installations | Where-Object { $_.Scope -ne 'System' }).Count })
            if (-not $modules) {
                if (-not $wanted[$n]) { continue }
                if (@($all | Where-Object { $_.Name -eq $n }).Count) { & $fail 'SystemModule' "$n ships with PowerShell or Windows, so it has no update to undo." }
                else { & $fail 'NotFound' "No installed module matches '$n'." }
                continue
            }
            $module = $modules[0]
            $installed = @($module.Installations)
            $newest = $installed[0]
            $plan.Name = $module.Name
            $plan.Version = $newest.Version

            # The last recorded update, if its result is what's installed.
            $record = $null
            foreach ($h in $history) {
                if ($h.Name -ne $n -or (& $compare $newest (ConvertTo-MMVersionBound $h.To)) -ne 0) { continue }
                if ((& $compare $newest (ConvertTo-MMVersionBound $h.From)) -gt 0) { $record = $h }
            }
            if (-not $wanted[$n] -and -not $record) { continue }
            if ($modules.Count -gt 1) {
                & $fail 'AmbiguousName' "More than one module named $n is installed, so its update can't be undone. Use Uninstall-ManagedModule to remove the version you don't want."
                continue
            }

            if ($Version) { $plan.Previous = $Version }
            elseif ($record) { $plan.Previous = $record.From }
            else {
                $bound = @{ Version = $newest.ModuleVersion; Prerelease = $newest.Prerelease }
                $older = @($installed | Where-Object { (& $compare $_ $bound) -lt 0 })
                if (-not $older) {
                    & $fail 'NothingToUndo' "No update of $n to $($newest.Version) is recorded, and no earlier version is installed. Use -Version to say which version to go back to."
                    continue
                }
                $plan.Previous = $older[0].Version
            }
            $previous = ConvertTo-MMVersionBound $plan.Previous
            $plan.Remove = @($installed | Where-Object { (& $compare $_ $previous) -gt 0 })
            if (-not $plan.Remove) {
                & $fail 'NothingToUndo' "$n $($newest.Version) is installed, which isn't newer than $($plan.Previous)."
                continue
            }
            $plan.Install = -not @($installed | Where-Object { (& $compare $_ $previous) -eq 0 }).Count
            if ($newest.Scope -eq 'AllUsers') { $plan.Scope = 'AllUsers' }
            $what = "Can't undo the update of $n to $($newest.Version)"

            $system = @($plan.Remove | Where-Object { $_.Scope -eq 'System' })
            if ($system) { & $fail 'SystemModule' "$what`: $($system[0].Version) ships with PowerShell or Windows, so it can't be removed."; continue }
            $loaded = @($plan.Remove | Where-Object { $_.IsLoaded })
            if ($loaded -and -not $Force) {
                & $fail 'ModuleInUse' "$what`: $($loaded[0].Version) is loaded in the current session. Undo it from a new session, or use -Force."
                continue
            }
            if ($noAdmin -and @($plan.Remove | Where-Object { $_.Scope -eq 'AllUsers' }).Count) {
                & $fail 'RequiresElevation' "$what`: it's installed for all users. Run PowerShell as administrator to undo it."
                continue
            }

            if ($plan.Install) {
                $from = $newest
                if ($record -and -not $Version) { $from = $record }
                $plan.InstalledBy = [string]$from.InstalledBy
                $plan.Repository = $from.Repository
                if (-not $plan.Repository) { $plan.Repository = $newest.Repository }
                if ($Repository) { $plan.Repository = $Repository }
                if (-not $plan.Repository) {
                    & $fail 'NoRepository' "$what`: $($plan.Previous) isn't installed any more, and there's no record of which repository it came from. Use -Repository to say where to find it."
                    continue
                }
                # A release and its prereleases share a folder, and a module that isn't in a version
                # folder has the others' folders inside it, so one would be removed with the other.
                $shared = @($plan.Remove | Where-Object {
                        (ConvertTo-MMVersion $_.ModuleVersion) -eq $previous.Version -or [IO.Path]::GetFileName($_.ModuleBase) -eq $_.Name
                    })
                if ($shared) {
                    & $fail 'SharedFolder' "$what`: $($plan.Previous) would be installed in the same folder as $($shared[0].Version). Uninstall $($shared[0].Version), then install $($plan.Previous)."
                    continue
                }
            }
            $plan
        })

    if (-not $Force) {
        do {
            $ready = @($plans | Where-Object { -not $_.Problem })
            $removing = @($ready | ForEach-Object { $_.Remove })
            # The versions to be installed count as if they already were.
            $planned = @(foreach ($p in $ready) {
                    if (-not $p.Install) { continue }
                    $bound = ConvertTo-MMVersionBound $p.Previous
                    [pscustomobject]@{
                        Name = $p.Name; Version = $p.Previous; ModuleVersion = $bound.Version; Prerelease = $bound.Prerelease
                        ModuleBase = "(to be installed)/$($p.Name)/$($p.Previous)"; Dependencies = @()
                    }
                })
            $changed = $false
            foreach ($k in @(Get-MMRequiredInstallation -Removing $removing -AllInstallation ($all + $planned))) {
                # Not Select-Object -First, which in Windows PowerShell adds an error to the caller's -ErrorVariable.
                $p = @($ready | Where-Object { $_.Name -eq $k.Installation.Name })[0]
                if ($p.Problem) { continue }
                $p.ErrorId = 'ModuleManager.HasDependents'
                $p.Problem = "Can't undo the update of $($p.Name) to $($p.Version): $($k.Installation.Version) is required by: $(Format-MMRequiredBy $k.RequiredBy). " +
                    'Undo the update of that too, or use -Force.'
                $changed = $true
            }
        } while ($changed)
    }
    $plans
}
