function Update-MMUpdateHistory {
    <#
    .SYNOPSIS
        Adds updates to the record that Undo-ManagedModuleUpdate uses, or takes out those it has undone.

    .DESCRIPTION
        The last few updates of each module are kept. A failure gives a warning, once per session for
        the same error, as the update itself has worked.
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Called by public commands that have already confirmed the change.')]
    param(
        # Updates to add, as Read-MMUpdateHistory returns them (without Date).
        [AllowEmptyCollection()][object[]]$Add = @(),
        # Modules put back to an earlier version (Name and Previous): their updates to anything newer are taken out.
        [AllowEmptyCollection()][object[]]$Undone = @()
    )
    if (-not $Add -and -not $Undone) { return }
    $keep = 5
    try {
        $records = [System.Collections.Generic.List[object]]::new()
        foreach ($r in @(Read-MMUpdateHistory)) { $records.Add($r) }
        foreach ($a in $Add) {
            $records.Add([pscustomobject][ordered]@{
                    Name = $a.Name; From = [string]$a.From; To = [string]$a.To
                    Date = [datetime]::UtcNow.ToString('o', [Globalization.CultureInfo]::InvariantCulture)
                    Repository = $a.Repository; InstalledBy = $a.InstalledBy
                })
            $mine = @($records | Where-Object { $_.Name -eq $a.Name })
            if ($mine.Count -gt $keep) { foreach ($old in $mine[0..($mine.Count - $keep - 1)]) { $null = $records.Remove($old) } }
        }
        foreach ($u in $Undone) {
            $previous = ConvertTo-MMVersionBound $u.Previous
            foreach ($r in @($records | Where-Object { $_.Name -eq $u.Name })) {
                $to = ConvertTo-MMVersionBound $r.To
                if ((Compare-MMVersion $to.Version $to.Prerelease $previous.Version $previous.Prerelease) -gt 0) { $null = $records.Remove($r) }
            }
        }
        Write-MMJsonFile -Path (Get-MMUpdateHistoryPath) -Data ([ordered]@{ Updates = $records.ToArray() })
    }
    catch {
        $message = "Could not save the record of updates that Undo-ManagedModuleUpdate uses: $($_.Exception.Message)"
        if ($script:MMHistoryWarning -ne $message) { Write-Warning $message; $script:MMHistoryWarning = $message }
    }
}
