function ConvertTo-MMTuiMarkdownLine {
    <#
    .SYNOPSIS
        Turns markdown text (such as release notes) into terminal UI lines of styled segments.

    .DESCRIPTION
        Outputs one line at a time, each an array of (text, styleName) segments for Format-MMTuiLine,
        no wider than $Width. A little of markdown is shown as it's meant to look: `code` in cyan and
        **bold** in bold, without their markers, and # headings in bold, without the #s. Lines are
        wrapped at spaces, and the lines a bulleted or numbered item wraps onto are indented to its
        text. Anything else, such as links, is shown as it is.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Outputs lines one at a time.')]
    [OutputType([object[]])]
    param([AllowEmptyString()][string]$Text, [int]$Width)

    $Width = [Math]::Max(10, $Width)
    $inline = [regex]::new('(`+)(.+?)\1|\*\*(.+?)\*\*')
    foreach ($raw in ($Text -split '\r?\n')) {
        # Without escape sequences or control characters (the text is a publisher's), so it wraps to the right width.
        $line = (ConvertTo-MMSafeText $raw).TrimEnd()
        if (-not $line) { , @(, @('', $null)); continue }

        $lineStyle = $null
        if ($line -match '^\s{0,3}#{1,6}\s+(.*?)(\s+#+)?$') { $line = $Matches[1]; $lineStyle = 'Bold' }

        # Leading spaces, and a bullet or number, are kept as they are; lines it wraps onto line up with the text after them.
        $prefix = ''
        if ($line -match '^(\s*(?:[*+-]|\d+[.)])\s+)') { $prefix = $Matches[1] }
        elseif ($line -match '^(\s+)') { $prefix = $Matches[1] }
        $body = $line.Substring($prefix.Length)
        $indent = ' ' * [Math]::Min($prefix.Length, [int]($Width / 2))

        # The body as styled runs, without the markers.
        $runs = [System.Collections.Generic.List[object]]::new()
        $at = 0
        foreach ($m in $inline.Matches($body)) {
            if ($m.Index -gt $at) { $runs.Add(@($body.Substring($at, $m.Index - $at), $lineStyle)) }
            if ($m.Groups[2].Success) { $runs.Add(@($m.Groups[2].Value, 'Cyan')) }
            else { $runs.Add(@($m.Groups[3].Value, 'Bold')) }
            $at = $m.Index + $m.Length
        }
        if ($at -lt $body.Length) { $runs.Add(@($body.Substring($at), $lineStyle)) }

        # Words (with their style), wrapped at spaces. A word wider than a line is split.
        $segments = [System.Collections.Generic.List[object]]::new()
        if ($prefix) { $segments.Add(@($prefix, $lineStyle)) }
        $used = $prefix.Length
        $space = $false
        foreach ($run in $runs) {
            foreach ($token in [regex]::Split([string]$run[0], '(\s+)')) {
                if (-not $token) { continue }
                if ($token -match '^\s+$') { $space = $used -gt $indent.Length; continue }
                $word = $token
                while ($word) {
                    $gap = 0
                    if ($space) { $gap = 1 }
                    if ($used + $gap + $word.Length -gt $Width -and $used -gt $indent.Length) {
                        , $segments.ToArray()
                        $segments = [System.Collections.Generic.List[object]]::new()
                        $segments.Add(@($indent, $null))
                        $used = $indent.Length
                        $space = $false
                        $gap = 0
                    }
                    if ($gap) { $segments.Add(@(' ', $null)); $used++ }
                    $take = [Math]::Min($word.Length, $Width - $used)
                    $segments.Add(@($word.Substring(0, $take), $run[1]))
                    $used += $take
                    $word = $word.Substring($take)
                    $space = $false
                }
                $space = $false
            }
        }
        , $segments.ToArray()
    }
}
