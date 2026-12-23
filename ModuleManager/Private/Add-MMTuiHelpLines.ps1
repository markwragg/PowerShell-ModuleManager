function Add-MMTuiHelpLines {
    <#
    .SYNOPSIS
        Draws the terminal UI's help screen, scrolled to $State.HelpTop.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'The noun describes a set of lines/rows (or metadata, which has no singular form).')]
    param([hashtable]$State, $Lines, [int]$Width, [int]$ListHeight)

    $keyWidth = 20
    $textWidth = [Math]::Max(10, $Width - $keyWidth - 1)
    $content = [System.Collections.Generic.List[object]]::new()
    foreach ($section in (Get-MMTuiHelp -Detail:($State.HelpReturn -eq 'details'))) {
        if ($content.Count) { $content.Add(@(, @('', $null))) }
        $content.Add(@(, @(" $($section.Title)", 'Header')))
        foreach ($row in $section.Rows) {
            $label = Format-MMCell "   $($row[0])" $keyWidth
            foreach ($segments in @(ConvertTo-MMTuiMarkdownLine -Text $row[1] -Width $textWidth)) {
                $content.Add(@(, @($label, 'Key')) + $segments)
                $label = ' ' * $keyWidth
            }
        }
    }

    # The view is $ListHeight + 1 lines, as the list and its header are.
    $height = $ListHeight + 1
    $State.HelpTop = [Math]::Max(0, [Math]::Min($State.HelpTop, $content.Count - $height))
    for ($i = 0; $i -lt $height; $i++) {
        $index = $State.HelpTop + $i
        if ($index -lt $content.Count) { $Lines.Add((Format-MMTuiLine $content[$index] $Width)) } else { $Lines.Add(' ' * $Width) }
    }
}
