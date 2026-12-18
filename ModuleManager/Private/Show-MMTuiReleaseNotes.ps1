function Show-MMTuiReleaseNotes {
    <#
    .SYNOPSIS
        Shows a module's latest release notes in the terminal UI's output pane (N).

    .DESCRIPTION
        The notes of the latest version in the repository (the version the module would be updated
        to), as the repository lookup found them. They replace the pane's last output, and open
        scrolled to the top; [ and ] scroll them, and L or Esc hides them.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only the in-memory state of the terminal UI.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Release notes is a single thing.')]
    param([hashtable]$State, [object]$Row)
    if (-not $Row) { return }
    # The output pane shows an action's output while it runs.
    if (Test-MMTuiBusy $State -AllowLookup) { return }
    $result = $Row.Result
    if (-not $result) {
        if ($State.Job) { Set-MMTuiMessage $State 'Still checking repositories - try again in a moment.' 'Yellow' }
        else { Set-MMTuiMessage $State "No repository details for $($Row.Name): press R to check repositories." 'Yellow' }
        return
    }
    $notes = $null
    if ($result.PSObject.Properties['ReleaseNotes']) { $notes = [string]$result.ReleaseNotes }
    $version = [string]$result.Version
    if (-not $notes) {
        $what = $Row.Name
        if ($version) { $what = "$what $version" }
        Set-MMTuiMessage $State "$what has no release notes in $($result.Repository)." 'Yellow'
        return
    }
    $State.Log.Clear()
    $State.Log.Add(@{ Text = "Release notes: $($Row.Name) $version"; Style = 'Cyan' })
    $State.Log.Add(@{ Text = $notes.Replace("`t", '    '); Style = $null; Markdown = $true })
    $State.LogOpen = $true
    # Scrolled as far back as it goes, to the first line (see Add-MMTuiLogLines).
    $State.LogScroll = [int]::MaxValue
    Set-MMTuiMessage $State "Release notes for $($Row.Name) $version. [ and ] scroll, L hides them."
}
