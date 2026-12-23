function Read-MMUpdateHistory {
    <#
    .SYNOPSIS
        Returns the recorded updates, oldest first: what Undo-ManagedModuleUpdate can put back.

    .DESCRIPTION
        Each has the module's Name, the version it was updated From and To, the Date, and the
        Repository and package manager (InstalledBy) that the From version came from. A file that
        can't be read gives none, with a verbose message.
    #>
    [CmdletBinding()]
    param()
    $path = Get-MMUpdateHistoryPath
    if (-not [IO.File]::Exists($path)) { return }
    try {
        $data = [IO.File]::ReadAllText($path) | ConvertFrom-Json -ErrorAction Stop
        if (-not $data -or -not $data.PSObject.Properties['Updates']) { return }
        foreach ($u in @($data.Updates)) {
            $record = [ordered]@{}
            foreach ($p in 'Name', 'From', 'To', 'Date', 'Repository', 'InstalledBy') {
                $value = $null
                if ($u -and $u.PSObject.Properties[$p]) { $value = $u.$p }
                # PowerShell 7 reads the date as a date, and Windows PowerShell as text.
                if ($value -is [datetime]) { $value = $value.ToUniversalTime().ToString('o', [Globalization.CultureInfo]::InvariantCulture) }
                $record[$p] = $value
            }
            if ($record.Name -and $record.From -and $record.To) { [pscustomobject]$record }
        }
    }
    catch { Write-Verbose "Could not read the record of updates in $path`: $($_.Exception.Message)" }
}
