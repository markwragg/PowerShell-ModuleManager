function Undo-ManagedModuleUpdate {
    <#
    .SYNOPSIS
        Undoes the last update of one or more modules, going back to the version before it.

    .DESCRIPTION
        Puts back the version a module had before it was last updated, then removes the newer one.
        If the earlier version isn't installed any more (such as after updating with
        -RemoveOldVersions), it's installed again first, from the repository and with the package
        manager it came from, into the scope the module is in now.

        Update-ManagedModule, and the terminal UI, record what each update replaced, for the last
        few updates of each module, in $HOME/.modulemanager/updates.json. For a module with no
        recorded update (such as one updated with Update-Module), it goes back to the next version
        down that's installed. Use -Version to go back to any other version.

        Undoing an update again goes back to the version before that.

        Modules that were updated as dependencies of another aren't undone with it unless you name
        them too, such as with Az*. Modules undone together are checked together, so they can
        depend on each other.

        Nothing is changed for a module when a version that would be removed:
          - is needed by another installed module, or is loaded (unless you use -Force).
          - ships with PowerShell or Windows.
          - is installed for all users, and the session isn't elevated.

        The module would be updated again the next time you update everything. Use -Hold to hold
        it back from updates, as Set-ManagedModuleHold does.

    .PARAMETER Name
        One or more module names. Accepts pipeline input from Get-ManagedModule. Wildcards are
        supported, but only match modules with a recorded update.

    .PARAMETER Exclude
        Leave out modules with these names. Wildcards are supported.

    .PARAMETER Version
        Go back to this version, such as '5.7.1', instead of the one before the last update.
        Every newer version is removed.

    .PARAMETER Repository
        If the earlier version has to be installed, install it from this repository instead of the
        one it came from.

    .PARAMETER Hold
        Hold the modules back from updates afterwards. Use Remove-ManagedModuleHold to release them.

    .PARAMETER TrustRepository
        Don't prompt when installing from an untrusted repository.

    .PARAMETER Force
        Remove the newer version even if it's loaded, or required by other installed modules.

    .PARAMETER PassThru
        Output the inventory entry of each module, with the version that was undone (UndoneVersion).

    .EXAMPLE
        Undo-ManagedModuleUpdate Pester

        Goes back to the version of Pester before its last update, and removes the newer one.

    .EXAMPLE
        Undo-ManagedModuleUpdate Pester -Hold

        The same, and stops Pester being updated until the hold is removed.

    .EXAMPLE
        Undo-ManagedModuleUpdate Az* -WhatIf

        Shows which Az modules have an update that can be undone, and which version each would go back to.

    .EXAMPLE
        Undo-ManagedModuleUpdate PSReadLine -Version 2.3.6

        Goes back to PSReadLine 2.3.6, installing it if it isn't installed, and removes every newer version.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    [OutputType('ModuleManager.ModuleInfo')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '', Justification = 'ShouldProcess is called by Test-MMShouldProcess, using the $PSCmdlet this cmdlet passes to it.')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [SupportsWildcards()]
        [string[]]$Name,

        [SupportsWildcards()]
        [string[]]$Exclude,

        [ValidatePattern('^\s*\d+(\.\d+){0,3}(-[0-9A-Za-z.-]+)?\s*$')]
        [string]$Version,

        [string]$Repository,

        [switch]$Hold,

        [switch]$TrustRepository,

        [switch]$Force,

        [switch]$PassThru
    )

    begin { $names = [System.Collections.Generic.List[string]]::new() }
    process { foreach ($n in $Name) { $names.Add($n) } }
    end {
        if (-not $names.Count) { return }
        $plans = @(Get-MMUndoPlan -Name $names.ToArray() -Exclude $Exclude -Version $Version.Trim() -Repository $Repository -Force:$Force)
        if (-not $plans) {
            Write-Warning "No recorded update matches '$($names -join ', ')'. Give a module's exact name to go back to an earlier version without one."
            return
        }

        $information = 'Continue'
        if ($PSBoundParameters.ContainsKey('InformationAction')) { $information = $PSBoundParameters['InformationAction'] }
        $activity = 'Undoing updates'
        $ready = [System.Collections.Generic.List[object]]::new()
        $undone = [System.Collections.Generic.List[object]]::new()
        $done = 0
        try {
            foreach ($p in $plans) {
                $done++
                if ($p.Problem) {
                    Write-Error -Message $p.Problem -Category InvalidOperation -TargetObject $p.Name -ErrorId $p.ErrorId
                    continue
                }
                $steps = "removes $(@($p.Remove | ForEach-Object { $_.Version } | Select-Object -Unique) -join ', ')"
                if ($p.Install) { $steps = "installs $($p.Previous) from $($p.Repository), then $steps" }
                if (-not $script:MMTuiWhatIf -and @($p.Remove | Where-Object { $_.Scope -eq 'AllUsers' }).Count -and -not (Test-MMIsAdmin)) { $steps += ', needs administrator' }
                if (-not (Test-MMShouldProcess $PSCmdlet "$($p.Name) $($p.Version) -> $($p.Previous) ($steps)" 'Undo module update')) { continue }

                # The earlier version goes in first, so a failure leaves the module as it was.
                if ($p.Install) {
                    Write-Progress -Activity $activity -Status "$done of $($plans.Count): installing $($p.Name) $($p.Previous)" -PercentComplete ([int](100 * ($done - 1) / $plans.Count))
                    $bound = ConvertTo-MMVersionBound $p.Previous
                    $isThere = { @(Get-MMInstalledVersion -Name $p.Name | Where-Object { (Compare-MMVersion $_.ModuleVersion $_.Prerelease $bound.Version $bound.Prerelease) -eq 0 }).Count }
                    try {
                        # Another module's earlier version may have brought this one with it.
                        if (-not (& $isThere)) {
                            Invoke-MMInstall -Name $p.Name -Version $p.Previous -Prerelease ($p.Previous -match '-') -Repository $p.Repository `
                                -Scope $p.Scope -TrustRepository:$TrustRepository -InstalledBy $p.InstalledBy
                            if (-not (& $isThere)) { throw 'the package manager reported no error, but it is not installed.' }
                        }
                    }
                    catch {
                        Write-Error -Message "Failed to undo the update of $($p.Name): could not install $($p.Previous): $($_.Exception.Message)" -Category InvalidResult `
                            -TargetObject $p.Name -ErrorId 'ModuleManager.InstallFailed'
                        continue
                    }
                }
                $ready.Add($p)
            }
            if (-not $ready.Count) { return }

            # Removed together, so versions that depend on each other can go.
            Write-Progress -Activity $activity -Status 'Removing the newer versions' -PercentComplete 100
            $bases = @($ready | ForEach-Object { $_.Remove } | ForEach-Object { $_.ModuleBase })
            $removed = @{}
            foreach ($r in @(Uninstall-ManagedModule -ModuleBase $bases -Force:$Force -PassThru -Confirm:$false -WhatIf:$false -InformationAction $information)) {
                $removed[(Get-MMPathKey $r.ModuleBase)] = $true
            }
            # One that couldn't be removed has been reported, and is still the version in use.
            foreach ($p in $ready) {
                if (-not @($p.Remove | Where-Object { -not $removed.ContainsKey((Get-MMPathKey $_.ModuleBase)) }).Count) { $undone.Add($p) }
            }
        }
        finally { Write-Progress -Activity $activity -Completed }
        if (-not $undone.Count) { return }

        Update-MMUpdateHistory -Undone $undone.ToArray()
        if ($Hold) {
            foreach ($p in $undone) {
                # A hold that already stops it being updated is left as it is.
                $existing = Get-MMHold -Name $p.Name
                if ($existing) {
                    $bound = ConvertTo-MMVersionBound $p.Version
                    if (-not $existing.Version -or -not (Test-MMVersionInRange $bound.Version $bound.Prerelease (ConvertTo-MMHoldRange $existing.Version))) { continue }
                }
                try { Set-ManagedModuleHold -Name $p.Name -Reason "Undid the update to $($p.Version)" -Confirm:$false -WhatIf:$false -ErrorAction Stop }
                catch {
                    Write-Error -Message "Undid the update of $($p.Name), but could not hold it: $($_.Exception.Message)" -Category WriteError `
                        -TargetObject $p.Name -ErrorId 'ModuleManager.HoldFailed'
                }
            }
        }

        $list = @($undone | Select-Object -First 4 | ForEach-Object { "$($_.Name) $($_.Version) -> $($_.Previous)" }) -join ', '
        if ($undone.Count -gt 4) { $list += " and $($undone.Count - 4) more" }
        Write-Information -MessageData "Undid the update of $($undone.Count) module(s): $list" -InformationAction $information
        if ($PassThru) {
            foreach ($p in $undone) {
                Get-ManagedModule -Name $p.Name | Add-Member -NotePropertyName UndoneVersion -NotePropertyValue $p.Version -Force -PassThru
            }
        }
    }
}
