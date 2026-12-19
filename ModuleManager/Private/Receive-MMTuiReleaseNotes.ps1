function Receive-MMTuiReleaseNotes {
    <#
    .SYNOPSIS
        Shows the update release notes Show-MMTuiReleaseNotes fetches, once they've arrived. Returns $true when the screen changed.

    .DESCRIPTION
        Each version's notes, newest first, under a heading with its version and date. Consecutive
        versions with the same notes (many modules publish a link to their change log every time)
        are shown once, under a heading such as "5.3.0 - 5.4.1". If they couldn't be fetched, the
        latest version's notes from the repository check are shown, with the reason. Nothing is
        shown if an action has taken over the output pane meanwhile.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only the in-memory state of the terminal UI.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Release notes is a single thing.')]
    [OutputType([bool])]
    param([hashtable]$State)
    $job = $State['Notes']
    if (-not $job -or -not $job.Handle.IsCompleted) { return $false }
    $State.Notes = $null
    $versions = @()
    $failure = $null
    try {
        $versions = @($job.PowerShell.EndInvoke($job.Handle) | Where-Object { $_ })
        if ($job.PowerShell.Streams.Error.Count) { $failure = [string]$job.PowerShell.Streams.Error[0] }
    }
    catch { $failure = $_.Exception.Message }
    finally { $job.PowerShell.Dispose() }
    if ($State.Task) { return $false }

    $row = $job.Row
    $State.Log.Clear()
    $State.Log.Add(@{ Text = $job.Title; Style = 'Cyan' })

    if ($job['Single']) {
        # One version's notes, which were only a link to its change log (see Show-MMTuiReleaseNotes).
        $link = $null
        if ($row.Result -and $row.Result.PSObject.Properties['ReleaseNotes']) { $link = [string]$row.Result.ReleaseNotes }
        $found = $versions | Where-Object { $_.PSObject.Properties['Source'] -and $_.Source } | Select-Object -First 1
        if ($found) {
            $heading = [string]$found.Version
            if ($found.Published -is [datetime]) { $heading = "$heading ($($found.Published.ToString('yyyy-MM-dd')))" }
            $State.Log.Add(@{ Text = "$heading, from $($found.Source)"; Style = 'Bold' })
            $State.Log.Add(@{ Text = ([string]$found.ReleaseNotes).Replace("`t", '    '); Style = $null; Markdown = $true })
        }
        else {
            $why = ''
            if ($failure) { $why = " ($failure)" }
            $State.Log.Add(@{ Text = "Couldn't find $($job.Version)'s notes in the change log$why, so this is the link the repository has."; Style = 'Yellow' })
            $State.Log.Add(@{ Text = ''; Style = $null })
            $State.Log.Add(@{ Text = $link; Style = $null; Markdown = $true })
        }
        $State.LogScroll = [int]::MaxValue
        if (-not $State.LogOpen) { Set-MMTuiMessage $State "The release notes for $($row.Name) $($job.Version) are ready: press L to show them." }
        else { Set-MMTuiMessage $State "Release notes for $($row.Name) $($job.Version). [ and ] scroll, L hides them." }
        return $true
    }

    if ($failure -or -not $versions) {
        $why = 'the repository listed none of the versions in between'
        if ($failure) { $why = $failure }
        $State.Log.Add(@{ Text = "Couldn't fetch the release notes of every version in the update ($why), so these are only $($job.Version)'s."; Style = 'Yellow' })
        $State.Log.Add(@{ Text = ''; Style = $null })
        $notes = $null
        if ($row.Result -and $row.Result.PSObject.Properties['ReleaseNotes']) { $notes = [string]$row.Result.ReleaseNotes }
        if ($notes) { $State.Log.Add(@{ Text = $notes.Replace("`t", '    '); Style = $null; Markdown = $true }) }
        else { $State.Log.Add(@{ Text = 'No release notes.'; Style = 'Dim' }) }
    }
    else {
        # Runs of versions with the same notes, newest first.
        $groups = [System.Collections.Generic.List[object]]::new()
        foreach ($v in $versions) {
            $notes = [string]$v.ReleaseNotes
            if ($groups.Count -and $groups[$groups.Count - 1].Notes -ceq $notes) { $groups[$groups.Count - 1].Oldest = $v; continue }
            $groups.Add(@{ Notes = $notes; Newest = $v; Oldest = $v })
        }
        $first = $true
        foreach ($g in $groups) {
            if (-not $first) { $State.Log.Add(@{ Text = ''; Style = $null }) }
            $first = $false
            $heading = [string]$g.Newest.Version
            if ($g.Oldest -ne $g.Newest) { $heading = "$($g.Oldest.Version) - $heading" }
            if ($g.Newest.Published -is [datetime]) { $heading = "$heading ($($g.Newest.Published.ToString('yyyy-MM-dd')))" }
            # Notes read from the module's change log (see Resolve-MMChangelogNote) say so, as they're the file as it is now.
            if ($g.Newest.PSObject.Properties['Source'] -and $g.Newest.Source) { $heading = "$heading, from $($g.Newest.Source)" }
            $State.Log.Add(@{ Text = $heading; Style = 'Bold' })
            if ($g.Notes) { $State.Log.Add(@{ Text = $g.Notes.Replace("`t", '    '); Style = $null; Markdown = $true }) }
            else { $State.Log.Add(@{ Text = 'No release notes.'; Style = 'Dim' }) }
        }
    }
    # Scrolled as far back as it goes, to the first line (see Add-MMTuiLogLines). The pane was opened
    # when they were asked for, so if it's been closed since, it stays closed.
    $State.LogScroll = [int]::MaxValue
    if (-not $State.LogOpen) {
        Set-MMTuiMessage $State "The release notes for $($row.Name)'s update are ready: press L to show them."
        return $true
    }
    $count = @($versions).Count
    $what = "$count versions"
    if ($count -eq 1) { $what = '1 version' }
    if ($failure -or -not $versions) { Set-MMTuiMessage $State "Release notes for $($row.Name) $($job.Version). [ and ] scroll, L hides them." }
    else { Set-MMTuiMessage $State "Release notes for the $what in $($row.Name)'s update. [ and ] scroll, L hides them." }
    $true
}
