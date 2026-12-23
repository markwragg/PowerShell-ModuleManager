function Invoke-MMTuiHelpKey {
    <#
    .SYNOPSIS
        Handles a key press in the terminal UI's help screen: scrolls it, or goes back.
    #>
    param([hashtable]$State, [ConsoleKeyInfo]$Key)
    $page = [Math]::Max(1, $State.ListHeight)
    # Drawing it limits how far it scrolls (see Add-MMTuiHelpLines).
    switch ($Key.Key) {
        ([ConsoleKey]::UpArrow) { $State.HelpTop = [Math]::Max(0, $State.HelpTop - 1); return }
        ([ConsoleKey]::DownArrow) { $State.HelpTop++; return }
        ([ConsoleKey]::PageUp) { $State.HelpTop = [Math]::Max(0, $State.HelpTop - $page); return }
        { $_ -in [ConsoleKey]::PageDown, [ConsoleKey]::Spacebar } { $State.HelpTop += $page; return }
        ([ConsoleKey]::Home) { $State.HelpTop = 0; return }
        ([ConsoleKey]::End) { $State.HelpTop = 9999; return }
        { $_ -in [ConsoleKey]::Escape, [ConsoleKey]::Enter, [ConsoleKey]::LeftArrow, [ConsoleKey]::Backspace, [ConsoleKey]::F1 } { $State.Mode = $State.HelpReturn; return }
    }
    switch ([char]::ToLowerInvariant($Key.KeyChar)) {
        'k' { $State.HelpTop = [Math]::Max(0, $State.HelpTop - 1) }
        'j' { $State.HelpTop++ }
        { $_ -in 'q', '?' } { $State.Mode = $State.HelpReturn }
    }
}
