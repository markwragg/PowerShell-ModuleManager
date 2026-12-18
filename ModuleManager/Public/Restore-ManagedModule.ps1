function Restore-ManagedModule {
    <#
    .SYNOPSIS
        Installs the modules in a list saved by Export-ManagedModule that aren't installed.

    .DESCRIPTION
        Reads the list Export-ManagedModule saved (or objects piped from it), and installs each
        module version that isn't installed, from the repository it came from, into the scope
        it was installed in. Versions already installed, in any scope, are skipped.

        Each module is installed with the package manager that installed it before (PowerShellGet
        or PSResourceGet), when that's available here. Installing for AllUsers needs an elevated
        session; use -Scope CurrentUser to install everything for the current user instead.

        With -Latest, the newest version of each module is installed instead of the version in
        the list (unless it's already installed).

        Modules copied in by hand have no repository to install them from, and are skipped with
        a warning, as are modules from a repository that isn't registered here (unless
        -Repository says where to install them from).

    .PARAMETER Path
        The file Export-ManagedModule saved.

    .PARAMETER InputObject
        Module versions to install, as Export-ManagedModule outputs them without -Path. Anything
        with Name and Version properties will do, such as the output of Get-ManagedModule on
        another computer.

    .PARAMETER Name
        Only install these modules from the list. Wildcards are supported.

    .PARAMETER Exclude
        Leave out modules with these names. Wildcards are supported.

    .PARAMETER Scope
        Install everything into this scope, instead of the scope each was installed in.

    .PARAMETER Repository
        Install everything from this repository, instead of the repository each came from.

    .PARAMETER Latest
        Install the newest version of each module, rather than the version in the list.

    .PARAMETER TrustRepository
        Don't prompt when installing from an untrusted repository.

    .PARAMETER PassThru
        Output each module version installed.

    .EXAMPLE
        Restore-ManagedModule -Path modules.json -WhatIf

        Shows which modules in modules.json would be installed.

    .EXAMPLE
        Restore-ManagedModule -Path modules.json -Scope CurrentUser -Latest

        Installs the newest version of every module in modules.json for the current user.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium', DefaultParameterSetName = 'Path')]
    [OutputType('ModuleManager.InstalledVersion')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '', Justification = 'ShouldProcess is called by Test-MMShouldProcess, using the $PSCmdlet this cmdlet passes to it.')]
    param(
        [Parameter(Mandatory, Position = 0, ParameterSetName = 'Path')]
        [string]$Path,

        [Parameter(Mandatory, ValueFromPipeline, ParameterSetName = 'InputObject')]
        [object[]]$InputObject,

        [SupportsWildcards()]
        [string[]]$Name = '*',

        [SupportsWildcards()]
        [string[]]$Exclude,

        [ValidateSet('CurrentUser', 'AllUsers')]
        [string]$Scope,

        [string]$Repository,

        [switch]$Latest,

        [switch]$TrustRepository,

        [switch]$PassThru
    )

    begin { $entries = [System.Collections.Generic.List[object]]::new() }
    process {
        if ($PSCmdlet.ParameterSetName -eq 'InputObject') { foreach ($o in $InputObject) { if ($o) { $entries.Add($o) } } }
    }
    end {
        if ($PSCmdlet.ParameterSetName -eq 'Path') {
            $full = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Path)
            try { $data = [IO.File]::ReadAllText($full) | ConvertFrom-Json -ErrorAction Stop }
            catch { $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([IO.IOException]::new("Could not read $full`: $($_.Exception.Message)", $_.Exception), 'ModuleManager.InvalidFile', 'ReadError', $Path)) }
            if (-not $data -or -not $data.PSObject.Properties['Modules']) {
                $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([IO.InvalidDataException]::new("$full isn't a list of modules saved by Export-ManagedModule."), 'ModuleManager.InvalidFile', 'InvalidData', $Path))
            }
            foreach ($m in @($data.Modules)) { if ($m) { $entries.Add($m) } }
        }

        # What each entry says, read the same way whatever it came from.
        $field = { param($o, [string]$p) if ($o.PSObject.Properties[$p] -and $null -ne $o.$p) { [string]$o.$p } }
        $wanted = @(foreach ($e in $entries) {
                $n = & $field $e 'Name'
                if (-not $n -or -not (Test-MMNameMatch $n $Name) -or ($Exclude -and (Test-MMNameMatch $n $Exclude))) { continue }
                # Get-ManagedModule's Scope can name several ('CurrentUser, AllUsers'): the first is the newest version's.
                $entryScope = (& $field $e 'Scope')
                if ($entryScope) { $entryScope = $entryScope.Split(',')[0].Trim() }
                [pscustomobject]@{
                    Name        = $n
                    Version     = & $field $e 'Version'
                    Repository  = & $field $e 'Repository'
                    Scope       = $entryScope
                    InstalledBy = & $field $e 'InstalledBy'
                }
            })
        # With -Latest, each module once.
        if ($Latest) { $wanted = @($wanted | Group-Object -Property { $_.Name.ToLowerInvariant() } | ForEach-Object { $_.Group[0] }) }
        if (-not $wanted) { return }

        $registered = @(Get-MMRegisteredRepository)
        $ready = [System.Collections.Generic.List[object]]::new()
        foreach ($w in $wanted) {
            if ($Repository) { $w.Repository = $Repository }
            if (-not $w.Repository) {
                Write-Warning "Skipping $($w.Name) $($w.Version): it was copied in by hand, so there's no repository to install it from. Use -Repository to say where to find it."
                continue
            }
            if ($registered -notcontains $w.Repository) {
                $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new(
                        [InvalidOperationException]::new("Can't install $($w.Name) $($w.Version) from $($w.Repository): it isn't a registered repository here. Register it, or use -Repository to install from another."),
                        'ModuleManager.RepositoryNotRegistered', 'ObjectNotFound', $w.Name))
                continue
            }
            if (-not $Latest -and -not $w.Version) {
                $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new([ArgumentException]::new("$($w.Name) has no version in the list. Use -Latest to install its newest version."),
                        'ModuleManager.NoVersion', 'InvalidData', $w.Name))
                continue
            }
            $ready.Add($w)
        }
        if (-not $ready.Count) { return }

        # -Latest: the newest version of each, from the repository (as Get-ManagedModuleUpdate looks them up).
        if ($Latest) {
            $requests = @(foreach ($w in $ready) {
                    [pscustomobject]@{ Name = $w.Name; Repository = $w.Repository; Prerelease = $false; InstalledVersion = $null; InstalledVersions = @(); VersionRange = '' }
                })
            $results = @{}
            foreach ($r in @(Wait-MMGalleryLookup -Job (Start-MMGalleryLookup -Request $requests))) { $results[$r.RequestedName.ToLowerInvariant()] = $r }
            $ready = [System.Collections.Generic.List[object]]@(foreach ($w in $ready) {
                    $r = $results[$w.Name.ToLowerInvariant()]
                    if (-not $r -or $r.Status -ne 'Found' -or -not $r.Version) {
                        $why = 'it was not found'
                        if ($r -and $r.Error) { $why = $r.Error }
                        $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new([InvalidOperationException]::new("Can't find the newest version of $($w.Name) in $($w.Repository): $why"),
                                'ModuleManager.NotFound', 'ObjectNotFound', $w.Name))
                        continue
                    }
                    $w.Version = [string]$r.Version
                    $w
                })
        }

        $activity = 'Restoring modules'
        $done = 0
        $tally = @{ Installed = 0; Present = 0 }
        try {
            foreach ($w in $ready) {
                $done++
                # Checked as it goes, as installing one module can install others as its dependencies.
                $bound = ConvertTo-MMVersionBound $w.Version
                $present = @(Get-MMInstalledVersion -Name $w.Name -IncludeSystem | Where-Object {
                        (Compare-MMVersion $_.ModuleVersion $_.Prerelease $bound.Version $bound.Prerelease) -eq 0
                    })
                if ($present) {
                    Write-Verbose "$($w.Name) $($w.Version) is already installed ($($present[0].Scope)); skipping."
                    $tally.Present++
                    continue
                }

                $targetScope = $Scope
                if (-not $targetScope) {
                    $targetScope = 'CurrentUser'
                    if ($w.Scope -eq 'AllUsers') { $targetScope = 'AllUsers' }
                }
                $needsAdmin = $targetScope -eq 'AllUsers' -and -not $script:MMTuiWhatIf -and -not (Test-MMIsAdmin)
                if ($needsAdmin -and -not $WhatIfPreference) {
                    $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new(
                            [UnauthorizedAccessException]::new("Installing $($w.Name) $($w.Version) for all users requires an elevated session. Run as administrator or use -Scope CurrentUser."),
                            'ModuleManager.RequiresElevation', 'PermissionDenied', $w.Name))
                    continue
                }

                $target = "$($w.Name) $($w.Version) ($targetScope, from $($w.Repository)$(if ($needsAdmin) { ', needs administrator' }))"
                if (-not (Test-MMShouldProcess $PSCmdlet $target 'Install module')) { continue }
                Write-Progress -Activity $activity -Status "$done of $($ready.Count): $($w.Name) $($w.Version)" -PercentComplete ([int](100 * ($done - 1) / $ready.Count))
                $installedBy = ''
                if ($w.InstalledBy -in 'PSResourceGet', 'PowerShellGet') { $installedBy = $w.InstalledBy }
                try {
                    Invoke-MMInstall -Name $w.Name -Version $w.Version -Prerelease ($w.Version -match '-') -Repository $w.Repository `
                        -Scope $targetScope -TrustRepository:$TrustRepository -InstalledBy $installedBy
                }
                catch {
                    $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new(
                            [InvalidOperationException]::new("Failed to install $($w.Name) $($w.Version): $($_.Exception.Message)", $_.Exception),
                            'ModuleManager.InstallFailed', 'InvalidResult', $w.Name))
                    continue
                }
                $tally.Installed++
                Write-Verbose "Installed $target"
                if ($PassThru) {
                    Get-MMInstalledVersion -Name $w.Name | Where-Object {
                        (Compare-MMVersion $_.ModuleVersion $_.Prerelease $bound.Version $bound.Prerelease) -eq 0
                    }
                }
            }
        }
        finally { Write-Progress -Activity $activity -Completed }

        # Shown by default, as Uninstall-ManagedModule's summary is; -InformationAction SilentlyContinue hides it.
        if (-not $WhatIfPreference -and -not $script:MMTuiWhatIf) {
            $action = 'Continue'
            if ($PSBoundParameters.ContainsKey('InformationAction')) { $action = $PSBoundParameters['InformationAction'] }
            Write-Information -MessageData "Installed $($tally.Installed) module version(s); $($tally.Present) were already installed." -InformationAction $action
        }
    }
}
