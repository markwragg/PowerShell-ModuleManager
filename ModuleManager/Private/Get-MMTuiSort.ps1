function Get-MMTuiSort {
    <#
    .SYNOPSIS
        Returns the sort the terminal UI's list is shown in: @{ Index; Name; Descending }.

    .DESCRIPTION
        That's the sort chosen (State.Sort and State.SortDescending: with S, a header or -Sort),
        except that Reclaimable only applies while its column shows (see Test-MMTuiReclaimShown).
        While it doesn't, such as in another view or on a narrower screen, the list is by name,
        A to Z. The choice is kept, so the list is sorted by Reclaimable again when the column
        comes back. -Width defaults to the width of the last frame drawn.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([hashtable]$State, [int]$Width = $State.Width)
    $index = [int]$State.Sort
    $descending = [bool]$State.SortDescending
    if ($State.Sorts[$index] -eq 'Reclaimable' -and -not (Test-MMTuiReclaimShown $State $Width)) {
        $index = 0
        $descending = $false
    }
    @{ Index = $index; Name = $State.Sorts[$index]; Descending = $descending }
}
