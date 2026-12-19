function Stop-MMTuiReleaseNotes {
    <#
    .SYNOPSIS
        Stops fetching update release notes (see Show-MMTuiReleaseNotes), if they're still being fetched.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only the in-memory state of the terminal UI.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Release notes is a single thing.')]
    param([hashtable]$State)
    $job = $State['Notes']
    $State.Notes = $null
    if (-not $job -or -not $job.PowerShell) { return }
    try { $job.PowerShell.Stop() } catch { Write-Debug $_ }
    try { $job.PowerShell.Dispose() } catch { Write-Debug $_ }
}
