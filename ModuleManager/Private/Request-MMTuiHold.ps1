function Request-MMTuiHold {
    <#
    .SYNOPSIS
        Asks to hold the targeted modules back from updates, or to release them if they're all held.

    .DESCRIPTION
        y holds them altogether, and m within the major version each has installed, as
        Set-ManagedModuleHold does without a version and with one such as '5.*'. If only some of them
        are held, the others are held too.

        A module can be held by a pattern (such as Az.*). Releasing it removes that hold, for every
        module it covers, so the prompt says how many that is.
    #>
    param([hashtable]$State, [object[]]$Rows)
    if (Test-MMTuiBusy $State) { return }
    # Different modules can share a name, and a hold is by name.
    $rows = @($Rows | Where-Object { $_ } | Group-Object -Property { $_.Name.ToLowerInvariant() } | ForEach-Object { $_.Group[0] })
    if (-not $rows) { return }

    # Read again rather than taken from the repository check, as they can be changed elsewhere.
    try { $holds = @(Invoke-MMTuiHoldCommand $State { (Read-MMSetting -ForUpdate).Holds }) }
    catch { Set-MMTuiMessage $State "Can't change holds: $($_.Exception.Message)" 'Red'; return }

    $free = @($rows | Where-Object { -not (Get-MMHold -Name $_.Name -Holds $holds) })
    if ($free) {
        $list = ($free | Select-Object -First 4 | ForEach-Object { "$($_.Name) $($_.Info.Version)" }) -join ', '
        if ($free.Count -gt 4) { $list += " and $($free.Count - 4) more" }
        $items = @(foreach ($r in $free) { [pscustomobject]@{ Name = $r.Name; Major = "$((ConvertTo-MMVersionBound ([string]$r.Info.Version)).Version.Major).*" } })
        $within = 'the major version each has'
        if ($items.Count -eq 1) { $within = $items[0].Major }
        $prompt = "Hold $($free.Count) module(s) back from updates: $list ? m still allows updates within $within."
        if ($free.Count -lt $rows.Count) { $prompt += " Skips $($rows.Count - $free.Count) already held." }
        Request-MMTuiConfirm $State $prompt -Data @{ Items = $items } -Choices 'ym' -Action {
            param($State, $Data, $Choice)
            # A list of names for each version to hold them at.
            $groups = @($Data.Items | Group-Object -Property { if ($Choice -eq 'm') { $_.Major } else { '' } })
            $names = @($Data.Items | ForEach-Object { $_.Name })
            $what = "$($names.Count) modules"
            if ($names.Count -eq 1) { $what = $names[0] }
            if ($Choice -eq 'm') {
                $at = 'their major versions'
                if ($groups.Count -eq 1) { $at = $groups[0].Name }
                $what += " at $at"
            }
            if ($State.Options['WhatIf']) { Set-MMTuiMessage $State "What if: hold $what." 'Yellow'; return }
            try {
                foreach ($g in $groups) {
                    Invoke-MMTuiHoldCommand $State -ArgumentList @(@($g.Group | ForEach-Object { $_.Name }), $g.Name) -ScriptBlock {
                        param([string[]]$Name, [string]$Version)
                        Set-ManagedModuleHold -Name $Name -Version $Version -Confirm:$false -ErrorAction Stop
                    }
                }
            }
            catch { Set-MMTuiMessage $State "Could not hold $what`: $($_.Exception.Message)" 'Red'; return }
            Update-MMTuiHold $State -Name $names -Message "Held $what. Press H to release."
        }
        return
    }

    $release = @($rows | ForEach-Object { (Get-MMHold -Name $_.Name -Holds $holds).Name } | Select-Object -Unique)
    # Every module listed that loses its hold, with those the user didn't target.
    $covered = @($State.Rows | Where-Object { $h = Get-MMHold -Name $_.Name -Holds $holds; $h -and $h.Name -in $release } | ForEach-Object { $_.Name } | Select-Object -Unique)
    $describe = {
        param($HoldName)
        $hold = $holds | Where-Object { $_.Name -eq $HoldName } | Select-Object -First 1
        $about = @(
            if ($hold.Version) { "at $($hold.Version)" }
            if ([WildcardPattern]::ContainsWildcardCharacters($HoldName)) { "$(@($covered | Where-Object { (Get-MMHold -Name $_ -Holds $holds).Name -eq $HoldName }).Count) module(s)" }
            if ($hold.Reason) { $hold.Reason }
        )
        if ($about) { "$HoldName ($($about -join ', '))" } else { $HoldName }
    }
    $list = @($release | Select-Object -First 4 | ForEach-Object { & $describe $_ }) -join ', '
    if ($release.Count -gt 4) { $list += " and $($release.Count - 4) more" }
    $left = @($holds | Where-Object { $_.Name -notin $release })
    $data = @{
        Release = $release
        Covered = $covered
        # Those a wider hold still covers once their own is removed.
        Still   = @($covered | Where-Object { Get-MMHold -Name $_ -Holds $left })
    }
    Request-MMTuiConfirm $State "Release $($release.Count) hold(s): $list ?" -Data $data -Action {
        param($State, $Data)
        $what = "$($Data.Release.Count) holds"
        if ($Data.Release.Count -eq 1) { $what = "the hold on $($Data.Release[0])" }
        if ($State.Options['WhatIf']) { Set-MMTuiMessage $State "What if: release $what." 'Yellow'; return }
        try {
            Invoke-MMTuiHoldCommand $State -ArgumentList @(, $Data.Release) -ScriptBlock {
                param([string[]]$Name)
                # Escaped, so releasing Az.* leaves a hold on Az.Accounts alone.
                Remove-ManagedModuleHold -Name @($Name | ForEach-Object { [WildcardPattern]::Escape($_) }) -Confirm:$false -ErrorAction Stop
            }
        }
        catch { Set-MMTuiMessage $State "Could not release $what`: $($_.Exception.Message)" 'Red'; return }
        $message = "Released $what."
        if ($Data.Still) { $message += " $($Data.Still.Count) module(s) are still held by another hold." }
        Update-MMTuiHold $State -Name $Data.Covered -Message $message
    }
}
