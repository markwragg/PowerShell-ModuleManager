function ConvertFrom-MMVersionRange {
    <#
    .SYNOPSIS
        Parses a NuGet-style version range into its lower and upper bounds.

    .DESCRIPTION
        Parses a NuGet-style version range into its bounds:
          '1.0'         1.0 or later (NuGet treats a bare version as a minimum)
          '[1.0]'       exactly 1.0
          '[1.0, )'     1.0 or later
          '[1.0, 2.0)'  1.0 or later, below 2.0
          '(, 2.0]'     up to and including 2.0
          '(, 2.*]'     any 2.x or earlier, below 3.0 (a manifest's MaximumVersion = '2.*')
        An empty range, or '*', matches any version. Results are cached because the same
        ranges are checked many times when working out what a removal would break.
    #>
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string]$Range)

    $text = ''
    if ($Range) { $text = $Range.Trim() }
    $cached = $script:MMRangeCache[$text]
    if ($cached) { return $cached }

    $result = @{ Any = $false; Min = $null; MinInclusive = $true; Max = $null; MaxInclusive = $true }
    $minText = $null
    $maxText = $null
    if ($text -eq '' -or $text -eq '*') { $result.Any = $true }
    elseif ($text[0] -in '[', '(') {
        $result.MinInclusive = $text[0] -eq '['
        $result.MaxInclusive = $text[-1] -eq ']'
        $inner = $text.Substring(1, $text.Length - 2)
        if ($inner.IndexOf(',') -lt 0) { $minText = $inner; $maxText = $inner }
        else { $minText, $maxText = $inner.Split(',', 2) }
    }
    else { $minText = $text }

    if (-not $result.Any) {
        $result.Min = ConvertTo-MMVersionBound $minText
        $result.Max = ConvertTo-MMVersionBound $maxText

        # A wildcard bound, such as a manifest's MaximumVersion = '2.*' (any 2.x) or a NuGet
        # floating version: as a minimum it's 2.0, and as a maximum it's below 3.0.0-0, the
        # lowest version 3.0.0 can have, so 3.0.0's prereleases are left out too. A wildcard
        # in the first part ('*') is no bound at all.
        foreach ($side in 'Min', 'Max') {
            $boundText = $minText
            if ($side -eq 'Max') { $boundText = $maxText }
            if (-not $boundText -or $boundText.IndexOf('*') -lt 0) { continue }
            $parts = [System.Collections.Generic.List[int]]::new()
            foreach ($p in $boundText.Trim().Split('-')[0].Split('.')) {
                $n = 0
                if (-not [int]::TryParse($p, [ref]$n)) { break }
                $parts.Add($n)
            }
            if (-not $parts.Count) { $result[$side] = $null; continue }
            if ($side -eq 'Max') {
                $parts[$parts.Count - 1]++
                $result.MaxInclusive = $false
            }
            $version = ConvertTo-MMVersion ($parts -join '.')
            $pre = $null
            if ($side -eq 'Max') { $pre = '0' }
            else { $result.MinInclusive = $true }
            $result[$side] = @{ Version = $version; Prerelease = $pre; Text = $boundText.Trim() }
        }

        if (-not $result.Min -and -not $result.Max) { $result.Any = $true }
    }

    $script:MMRangeCache[$text] = $result
    $result
}
