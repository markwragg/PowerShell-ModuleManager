function Request-MMTuiUndo {
    <#
    .SYNOPSIS
        Asks to undo the last update of the targeted modules, then undoes it.

    .DESCRIPTION
        y goes back to the version before the last update, as Undo-ManagedModuleUpdate does, and h
        also holds the modules back from updates. Modules whose update can't be undone are skipped,
        saying why if that's all of them.
    #>
    param([hashtable]$State, [object[]]$Rows)
    if (Test-MMTuiBusy $State) { return }
    $names = @($Rows | Where-Object { $_ } | ForEach-Object { $_.Name } | Select-Object -Unique)
    if (-not $names) { return }

    # Worked out where the modules are. An action gets administrator rights if it needs them, so
    # not having them isn't a problem here.
    try {
        $plans = @(Invoke-MMTuiCommand $State -ArgumentList @($names, [string]$State.Options.Repository) -ScriptBlock {
                param([string[]]$Name, [string]$Repository)
                foreach ($p in @(Get-MMUndoPlan -Name $Name -Repository $Repository -IgnoreElevation)) {
                    $untrusted = @()
                    if ($p.Install -and -not $p.Problem) { $untrusted = @(Get-MMUntrustedRepository -Name $p.Repository) }
                    [pscustomobject]@{
                        Name = $p.Name; Version = $p.Version; Previous = $p.Previous; Install = $p.Install; Problem = $p.Problem; Untrusted = $untrusted
                        Scopes = @($p.Remove | ForEach-Object { [pscustomobject]@{ Scope = $_.Scope } })
                    }
                }
            })
    }
    catch { Set-MMTuiMessage $State "Can't undo updates: $($_.Exception.Message)" 'Red'; return }

    $ready = @($plans | Where-Object { -not $_.Problem })
    $skipped = @($plans | Where-Object { $_.Problem })
    if (-not $ready) {
        $message = 'Nothing to undo for the selected module(s).'
        if ($skipped.Count -eq 1) { $message = $skipped[0].Problem }
        elseif ($skipped) { $message = "Nothing to undo for the $($skipped.Count) selected modules. The first: $($skipped[0].Problem)" }
        Set-MMTuiMessage $State $message 'Yellow'
        return
    }

    $list = ($ready | Select-Object -First 4 | ForEach-Object { "$($_.Name) $($_.Version) -> $($_.Previous)" }) -join ', '
    if ($ready.Count -gt 4) { $list += " and $($ready.Count - 4) more" }
    $prompt = "Undo the update of $($ready.Count) module(s): $list"
    $install = @($ready | Where-Object Install)
    if ($install) {
        $prompt += " - installs $($install.Count) earlier version(s) again"
        # Nothing can answer the package manager's prompt during the action, as for updates.
        $untrusted = @($ready | ForEach-Object { $_.Untrusted } | Where-Object { $_ } | Sort-Object -Unique)
        if ($untrusted) { $prompt += ", from untrusted repository $($untrusted -join ', ')" }
    }
    $prompt += ' ? h also holds back from updates.'
    if ($skipped) { $prompt += " Skips $($skipped.Count) that can't be undone." }
    $elevate = Test-MMTuiNeedsElevation $State -Installation @($ready | ForEach-Object { $_.Scopes })
    if ($elevate) { $prompt += " $script:MMElevationNote" }

    $data = @{ Names = @($ready | ForEach-Object { $_.Name }); Trust = [bool]($install -and $untrusted); Elevate = $elevate }
    Request-MMTuiConfirm $State $prompt -Data $data -Choices 'yh' -Action {
        param($State, $Data, $Choice)
        $run = @{ Names = $Data.Names; Trust = $Data.Trust; Hold = ($Choice -eq 'h') }
        $title = "Undoing the update of $($Data.Names.Count) module(s)"
        Invoke-MMTuiAction $State $title -Data $run -Elevated:$Data.Elevate -Action {
            param($Data, $Options)
            $failed = @()
            $undone = @(Undo-ManagedModuleUpdate -Name $Data.Names -Repository $Options.Repository -TrustRepository:$Data.Trust -Hold:$Data.Hold `
                    -Confirm:$false -PassThru -InformationAction SilentlyContinue -ErrorAction SilentlyContinue -ErrorVariable failed | ForEach-Object {
                        Write-MMTuiOutput "  Undid    $($_.Name) $($_.UndoneVersion) -> $($_.Version)" 'Green'
                        $_
                    })
            $failed = @(Select-MMOwnError $failed)
            foreach ($e in $failed) { Write-MMTuiOutput "  Failed   $($e.Exception.Message)" 'Red' }
            Write-MMTuiOutput "$($undone.Count) undone, $($failed.Count) failed."
        } -OnComplete {
            param($State, $Data)
            foreach ($r in $State.Rows) { $r.Selected = $false }
            if ($Data.Hold -and -not $State.Options['WhatIf']) { Update-MMTuiHold $State -Name $Data.Names -Message $State.Message }
        }
    }
}
