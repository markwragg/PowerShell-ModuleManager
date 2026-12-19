function Update-MMTuiStatus {
    <#
    .SYNOPSIS
        Applies repository lookup results to the terminal UI rows.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only the in-memory state of the terminal UI or an in-memory object, not system state.')]
    param([hashtable]$State)
    $checking = [bool]$State.Job
    # So Update-MMTuiVisible -IfChanged knows to sort again.
    $State.StatusVersion++
    foreach ($row in $State.Rows) {
        $result = $State.Gallery[$row.Name.ToLowerInvariant()]
        if ($result) {
            $row.Result = $result
            $row.Status = Get-MMUpdateStatus -Module $row.Info -Result $result
            # A different module of the same name (see Get-MMUpdateStatus) has no latest version to show.
            if ($row.Status -eq 'NotInRepository') { $row.Latest = '' } else { $row.Latest = [string]$result.Version }
            # A held module shows the newest version, which the hold keeps it from.
            if ($row.Status -eq 'Held' -and $result.PSObject.Properties['NewestVersion'] -and $result.NewestVersion) { $row.Latest = [string]$result.NewestVersion }
            $type = $null
            if ($row.Status -eq 'UpdateAvailable') { $type = Get-MMUpdateType ([string]$row.Info.Version) $row.Latest }
            $row | Add-Member -NotePropertyName UpdateType -NotePropertyValue $type -Force
        }
        else {
            if ($checking) { $row.Status = 'Checking' } else { $row.Status = 'Unknown' }
            $row.Latest = ''
            $row | Add-Member -NotePropertyName UpdateType -NotePropertyValue $null -Force
        }
    }
}
