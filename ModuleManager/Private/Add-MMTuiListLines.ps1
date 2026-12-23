function Add-MMTuiListLines {
    <#
    .SYNOPSIS
        Draws the module list: the column headers and one row per visible module.

    .DESCRIPTION
        When the screen is wide enough, the Multiple versions view has a Reclaimable column: the space
        removing each module's old versions (O) would free (see Update-MMTuiReclaimable).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'The noun describes a set of lines/rows (or metadata, which has no singular form).')]
    param([hashtable]$State, $Lines, [int]$Width, [int]$ListHeight)

    $wide = $Width -ge 100
    $reclaim = Test-MMTuiReclaimShown $State $Width
    $cols = [ordered]@{ Sel = 4; Name = 0; Installed = 16; Latest = 16; Count = 0; Scope = 0; Reclaim = 0; Status = 17 }
    if ($wide) { $cols.Count = 5; $cols.Scope = 13 }
    if ($reclaim) { $cols.Reclaim = 14 }   # 11 for the text, then a space, the sort arrow and a space
    $fixed = 0; foreach ($k in $cols.Keys) { $fixed += $cols[$k] }
    $cols.Name = [Math]::Max(12, $Width - $fixed - 1)

    # The sorted column's header has an arrow for its direction, after its name. Right-aligned
    # headers keep the space after them: # moves left to make room, and Reclaimable has room for
    # a space before it too.
    $sort = Get-MMTuiSort $State $Width
    $sorted = $sort.Name
    $arrow = $script:MMSortGlyph.Ascending
    if ($sort.Descending) { $arrow = $script:MMSortGlyph.Descending }
    $label = { param([string]$Text, [string]$Sort) if ($Sort -eq $sorted) { "$Text $arrow" } else { $Text } }
    $after = { param([string]$Sort) if ($Sort -eq $sorted) { $arrow } else { ' ' } }
    $header = @(
        , @((Format-MMCell '' $cols.Sel), $null)
        , @(((Format-MMCell (& $label 'Name' 'Name') $cols.Name) + ' '), 'Header')
        , @((Format-MMCell 'Installed' $cols.Installed), 'Header')
        , @((Format-MMCell 'Latest' $cols.Latest), 'Header')
    )
    if ($wide) {
        $count = '#'
        if ($sorted -eq 'Versions') { $count = "#$arrow" }
        $header += , @(((Format-MMCell $count ($cols.Count - 1) -Right) + ' '), 'Header')
        $header += , @((Format-MMCell (& $label 'Scope' 'Scope') $cols.Scope), 'Header')
    }
    if ($reclaim) { $header += , @(((Format-MMCell 'Reclaimable' ($cols.Reclaim - 3) -Right) + ' ' + (& $after 'Reclaimable') + ' '), 'Header') }
    $header += , @((Format-MMCell (& $label 'Status' 'Status') $cols.Status), 'Header')

    # For the mouse (see Invoke-MMTuiMouse): the headers of the columns the list can be sorted by,
    # the rows, and the [ ] box.
    $layout = $State.Layout
    $sortBy = @{ Name = 'Name'; Count = 'Versions'; Scope = 'Scope'; Reclaim = 'Reclaimable'; Status = 'Status' }
    $layout.SortColumns = [System.Collections.Generic.List[object]]::new()
    $x = 0
    foreach ($col in $cols.Keys) {
        $colWidth = $cols[$col]
        if ($col -eq 'Name') { $colWidth++ }
        if ($colWidth -and $sortBy.ContainsKey($col)) { $layout.SortColumns.Add(@{ Start = $x; End = $x + $colWidth; Sort = $sortBy[$col] }) }
        $x += $colWidth
    }
    $layout.HeaderY = $Lines.Count
    $layout.ListTop = $Lines.Count + 1
    $layout.ListRows = $ListHeight
    $layout.CheckWidth = $cols.Sel
    $Lines.Add((Format-MMTuiLine $header $Width))

    # Keep the cursor in view
    if ($State.Cursor -lt $State.Top) { $State.Top = $State.Cursor }
    if ($State.Cursor -ge $State.Top + $ListHeight) { $State.Top = $State.Cursor - $ListHeight + 1 }
    $State.Top = [Math]::Max(0, [Math]::Min($State.Top, [Math]::Max(0, $State.Visible.Count - $ListHeight)))

    for ($i = 0; $i -lt $ListHeight; $i++) {
        $index = $State.Top + $i
        if ($index -ge $State.Visible.Count) {
            if ($i -eq 0 -and $State.Visible.Count -eq 0) {
                # The first scan, before there's anything to list (see Show-ModuleManager).
                $empty = '  No modules match the current view/filter.'
                if ($State.Scanning) {
                    $empty = '  Scanning installed modules'
                    if ($State.Remote) { $empty += " on $($State.Remote.Name)" }
                    $empty += '... (this can take a few seconds when there are many)'
                }
                $Lines.Add((Format-MMTuiLine @(, @($empty, 'Dim')) $Width))
            }
            else { $Lines.Add((' ' * $Width)) }
            continue
        }
        $row = $State.Visible[$index]
        $info = $row.Info
        $isCursor = ($index -eq $State.Cursor) -and $State.Mode -ne 'filter'
        $mark = '[ ]'; $markStyle = 'Dim'
        if ($row.Selected) { $mark = '[x]'; $markStyle = 'Selected' }
        elseif ($State.DSelected.Count) {
            # Some versions of this module (or, for a collapsed family, of its members) are selected.
            foreach ($member in (Get-MMTuiFamily $State $row)) {
                foreach ($inst in @($member.Info.Installations)) {
                    if ($State.DSelected.ContainsKey($inst.ModuleBase)) { $mark = '[-]'; $markStyle = 'Selected'; break }
                }
                if ($mark -eq '[-]') { break }
            }
        }
        $nameText = $row.Name
        if ($info.IsLoaded) { $nameText = "$nameText *" }
        $statusInfo = $script:MMStatusDisplay[$row.Status]
        if ($row.Status -eq 'UpdateAvailable' -and $row.PSObject.Properties['UpdateType'] -and $row.UpdateType) {
            $typeInfo = $script:MMStatusDisplay["$($row.UpdateType)Update"]
            if ($typeInfo) { $statusInfo = $typeInfo }
        }
        # Held shows on its own only when there's a newer version the hold keeps it from.
        if ($row.Status -eq 'UpToDate' -and (Test-MMTuiHeld $row)) { $statusInfo = @("$($statusInfo[0]), held", $statusInfo[1]) }
        # The Latest column is coloured like the row's own update (before a collapsed family's count replaces it).
        $latestStyle = $null
        if ($row.Status -eq 'UpdateAvailable') { $latestStyle = $statusInfo[1] }
        if ($State.Group) {
            $glyph = $script:MMGlyph
            if ($row.Indent) {
                $branch = $glyph.Branch
                if ($row.Last) { $branch = $glyph.LastBranch }
                $nameText = "  $branch $nameText"
            }
            elseif ($row.Children.Count) {
                if (-not $row.Open) {
                    $nameText = "$($glyph.Collapsed) $nameText (+$($row.Children.Count))"
                    # A collapsed family shows how many of its modules have updates.
                    $familyUpdates = 0
                    foreach ($member in @($row) + @($row.Children)) { if ($member.Status -eq 'UpdateAvailable') { $familyUpdates++ } }
                    if ($familyUpdates -gt 1 -or ($familyUpdates -eq 1 -and $row.Status -ne 'UpdateAvailable')) {
                        $statusInfo = @("$familyUpdates updates", 'Yellow')
                    }
                }
                else { $nameText = "$($glyph.Expanded) $nameText" }
            }
            else { $nameText = "  $nameText" }
        }
        $nameStyle = $null
        if ($row.Selected) { $nameStyle = 'Bold' }

        # The cells, padded here rather than with Format-MMCell, as calling a function for each of
        # them every frame is slow; only text too long for its column goes through it, to be cut.
        $reclaimText = ''
        if ($reclaim) { $reclaimText = Get-MMTuiReclaimText $State $row }
        $cells = [string[]]@(" $mark", $nameText, $info.Version, $row.Latest, $info.VersionCount, $info.Scope, $statusInfo[0], $reclaimText)
        $cellWidths = $cols.Sel, $cols.Name, $cols.Installed, $cols.Latest, ($cols.Count - 1), $cols.Scope, $cols.Status, ($cols.Reclaim - 3)
        for ($c = 0; $c -lt $cells.Count; $c++) {
            $cw = $cellWidths[$c]
            if ($cw -le 0) { $cells[$c] = '' }
            elseif ($cells[$c].Length -gt $cw) { $cells[$c] = Format-MMCell $cells[$c] $cw }
            elseif ($c -eq 4 -or $c -eq 7) { $cells[$c] = $cells[$c].PadLeft($cw) }   # the version count and reclaimable space are right-aligned
            else { $cells[$c] = $cells[$c].PadRight($cw) }
        }
        $segs = @(
            , @($cells[0], $markStyle)
            , @(($cells[1] + ' '), $nameStyle)
            , @($cells[2], $null)
            , @($cells[3], $latestStyle)
        )
        if ($wide) {
            $countStyle = $null
            if ($info.VersionCount -gt 1) { $countStyle = 'Magenta' }
            $segs += , @(($cells[4] + ' '), $countStyle)
            $segs += , @($cells[5], $null)
        }
        if ($reclaim) {
            $reclaimStyle = $null
            if ($reclaimText -eq '...') { $reclaimStyle = 'Dim' }
            $segs += , @(($cells[7] + '   '), $reclaimStyle)
        }
        $segs += , @($cells[6], $statusInfo[1])
        $base = ''
        if ($isCursor) { $base = 'Cursor' }
        $Lines.Add((Format-MMTuiLine $segs $Width $base))
    }
}
