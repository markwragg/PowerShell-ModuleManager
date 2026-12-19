function ConvertTo-MMSafeText {
    <#
    .SYNOPSIS
        Removes terminal escape sequences and control characters from text from outside ModuleManager, so it can be written to the terminal safely.

    .DESCRIPTION
        Text such as release notes, change logs and module descriptions comes from publishers. Written
        to the terminal as it is, escape sequences in it could change colours, move the cursor, set
        the window title or add disguised links. Whole sequences (CSI, such as ESC [ 31m, and OSC,
        such as ESC ] 8 ;; link ESC \) are removed, then any other control character (C0 and C1,
        and DEL). Tabs, carriage returns and line feeds become spaces. Text without control
        characters is returned as it is, quickly.
    #>
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if (-not $Text -or -not $script:MMControlCharacter.IsMatch($Text)) { return $Text }
    $Text = $script:MMEscapeSequence.Replace($Text, '')
    $Text = $Text -replace '[\t\r\n]', ' '
    $script:MMControlCharacter.Replace($Text, '')
}
