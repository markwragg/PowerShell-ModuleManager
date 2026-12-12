function Get-MMSortedInstallation {
    <#
    .SYNOPSIS
        Sorts installed versions newest first (or oldest first with -Ascending).

    .DESCRIPTION
        Orders by version, then a release above its prereleases, then prerelease label with
        numeric runs zero-padded so that 'preview10' sorts after 'preview9' (SemVer-like).
        Versions that are the same keep the order they were given in.

        Each installation gets one text key that sorts in that order, and the keys are sorted
        with Array.Sort: Sort-Object with calculated properties was most of the time it took
        to list modules (see Group-MMInstallation).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)][AllowEmptyCollection()][object[]]$InputObject,
        [switch]$Ascending
    )
    if (-not $InputObject) { return }
    $count = $InputObject.Count
    if ($count -eq 1) { return $InputObject }

    # Each key ends with the installation's position (reversed for a descending sort, so ties keep
    # their input order), which is read back once the keys are sorted.
    $keys = [string[]]::new($count)
    for ($n = 0; $n -lt $count; $n++) {
        $i = $InputObject[$n]
        $v = $i.ModuleVersion
        if ($v -isnot [version] -or $v.Build -lt 0 -or $v.Revision -lt 0) { $v = ConvertTo-MMVersion $v }
        $pre = [string]$i.Prerelease
        $label = '1'   # a release sorts above its prereleases
        if ($pre) { $label = '0' + $script:MMDigitRun.Replace($pre.ToLowerInvariant(), $script:MMDigitPad) }
        # Ties keep their input order once the descending sort is reversed. [char]1 sorts below
        # any character a label can have, so a label sorts below one it's the start of.
        $tie = $n
        if (-not $Ascending) { $tie = 9999999 - $n }
        $keys[$n] = '{0:D10}{1:D10}{2:D10}{3:D10}{4}{5}{6:D7}' -f $v.Major, $v.Minor, $v.Build, $v.Revision, $label, [char]1, $tie
    }
    [Array]::Sort($keys, [StringComparer]::Ordinal)
    if (-not $Ascending) { [Array]::Reverse($keys) }
    foreach ($k in $keys) {
        $tie = [int]$k.Substring($k.Length - 7)
        if (-not $Ascending) { $tie = 9999999 - $tie }
        $InputObject[$tie]
    }
}
