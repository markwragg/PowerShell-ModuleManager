function Update-MMTuiVisible {
    <#
    .SYNOPSIS
        Works out which rows the terminal UI shows, and in what order, keeping the cursor on the same
        module.

    .DESCRIPTION
        Applies view, filter and sort, and keeps the cursor on the same module.
        With grouping on, family members are listed under their parent (see Set-MMTuiFamily):
        only when the family is expanded, or when a view or filter matches them.

        With -IfChanged it does nothing when none of what it works from has changed since it last
        ran: the rows, their statuses (see Update-MMTuiStatus), the view, sort and its direction, grouping, expanded
        families, filter, whether the Reclaimable column shows and whether it's worked out. That's most key presses (moving the cursor, selecting), and sorting
        takes a while with many modules.

        -Width is the screen width the list will be drawn at, which decides whether the Reclaimable
        column shows (see Get-MMTuiSort); it defaults to the width of the last frame drawn.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only the in-memory state of the terminal UI or an in-memory object, not system state.')]
    param([hashtable]$State, [switch]$IfChanged, [int]$Width = $State.Width)

    # Reclaimable is only the sort while its column shows; otherwise the list is by name, until it
    # shows again (see Get-MMTuiSort).
    $reclaimShown = Test-MMTuiReclaimShown $State $Width
    $sort = Get-MMTuiSort $State $Width
    $reclaimDone = $false
    if ($State.Reclaim) { $reclaimDone = $State.Reclaim.Done }

    # The filter goes last, as it can contain any character. Sorting by Reclaimable is done again
    # once it's all worked out.
    $key = "$($State.View)|$($sort.Index)|$($sort.Descending)|$reclaimShown|$reclaimDone|$($State.InScope)|$($State.Group)|$($State.StatusVersion)|$([string]::Join('/', [string[]]@($State.Expanded.Keys)))|$($State.Filter)"
    $last = $State.VisibleKey
    if ($IfChanged -and $last -and [object]::ReferenceEquals($last.Rows, $State.Rows) -and $last.Key -ceq $key) { return }
    $State.VisibleKey = @{ Rows = $State.Rows; Key = $key }

    $view = $State.Views[$State.View]
    $scope = $State.Scopes[$State.InScope]
    $f = $State.Filter
    # n: matches only names and d: only descriptions; without a prefix the filter matches either.
    $inName = $inDescription = $true
    if ($f -match '^(?<p>[nd]):') {
        $inName = $Matches.p -eq 'n'
        $inDescription = -not $inName
        $f = $f.Substring(2)
    }
    # Wildcards work in the filter, but text that isn't a valid pattern (such as a [ with no ]) is
    # matched as it is.
    $like = "*$f*"
    try { $null = 'a' -like $like } catch { $like = "*$([WildcardPattern]::Escape($f))*" }
    $match = {
        param($r)
        switch ($view) {
            'Updates' { if ($r.Status -ne 'UpdateAvailable') { return $false } }
            'Multiple versions' { if ($r.Info.VersionCount -le 1) { return $false } }
            'Loaded' { if (-not $r.Info.IsLoaded) { return $false } }
        }
        # A module is in a scope when any of its versions is (its Scope lists them, such as
        # 'CurrentUser, AllUsers').
        if ($scope -ne 'All' -and $scope -notin @($r.Info.Scope -split ', ')) { return $false }
        if ($f -and -not (($inName -and $r.Name -like $like) -or ($inDescription -and $r.Info.Description -like $like))) { return $false }
        $true
    }
    $narrowed = ($view -ne 'All') -or ($scope -ne 'All') -or [bool]$f

    foreach ($r in $State.Rows) { $r.Indent = 0; $r.Last = $false; $r.Open = $false }

    $grouped = $State.Group
    $top = [System.Collections.Generic.List[object]]::new()
    $shownChildren = @{}
    foreach ($r in $State.Rows) {
        if ($grouped -and $r.Parent) { continue }
        $kids = @()
        if ($grouped -and $r.Children.Count) {
            $expanded = $State.Expanded.ContainsKey($r.Name.ToLowerInvariant())
            $matching = @($r.Children | Where-Object { & $match $_ })
            if ($narrowed) { $kids = $matching }       # show the members the view/filter found
            elseif ($expanded) { $kids = @($r.Children) }
            if (-not (& $match $r) -and -not $matching) { continue }
        }
        elseif (-not (& $match $r)) { continue }
        $r.Open = $kids.Count -gt 0
        $top.Add($r)
        $shownChildren[$r.Key] = $kids
    }

    # Sort the top level, and the members shown under each family; a family sorts by its most
    # urgent status (a member has no children, so it sorts by its own).
    $statusKey = {
        $s = Get-MMStatusSortKey $_
        if ($grouped) {
            foreach ($c in $_.Children) { $cs = Get-MMStatusSortKey $c; if ($cs -lt $s) { $s = $cs } }
        }
        $s
    }
    $sortName = $sort.Name
    # The sorted column goes the way its header shows; ties are by name, A to Z. Key last, so
    # different modules of the same name keep the same order (the main one first, see
    # Group-MMInstallation): Sort-Object in Windows PowerShell doesn't keep the order of ties.
    $down = $sort.Descending
    $byName = @{ Expression = 'Name'; Descending = $false }
    $byKey = @{ Expression = 'Key'; Descending = $false }
    $sortRows = {
        param($in)
        switch ($sortName) {
            'Status' { @($in | Sort-Object @{ Expression = $statusKey; Descending = $down }, $byName, $byKey) }
            'Versions' { @($in | Sort-Object @{ Expression = { $_.Info.VersionCount }; Descending = $down }, $byName, $byKey) }
            'Scope' { @($in | Sort-Object @{ Expression = { $_.Info.Scope }; Descending = $down }, $byName, $byKey) }
            # Modules still being worked out go last either way.
            'Reclaimable' {
                @($in | Sort-Object @{ Expression = { $null -eq (Get-MMTuiReclaimSize $State $_) }; Descending = $false },
                    @{ Expression = { [long](Get-MMTuiReclaimSize $State $_) }; Descending = $down }, $byName, $byKey)
            }
            default { @($in | Sort-Object @{ Expression = 'Name'; Descending = $down }, $byKey) }
        }
    }
    $rows = & $sortRows $top.ToArray()

    $visible = [System.Collections.Generic.List[object]]::new()
    foreach ($r in $rows) {
        $visible.Add($r)
        $kids = @(& $sortRows @($shownChildren[$r.Key]))
        for ($i = 0; $i -lt $kids.Count; $i++) {
            $kids[$i].Indent = 1
            $kids[$i].Last = ($i -eq $kids.Count - 1)
            $visible.Add($kids[$i])
        }
    }
    $State.Visible = $visible.ToArray()

    if ($State.CurrentName) {
        for ($i = 0; $i -lt $State.Visible.Count; $i++) {
            if ($State.Visible[$i].Key -eq $State.CurrentName) { $State.Cursor = $i; break }
        }
    }
    Set-MMTuiCursor $State $State.Cursor
}
