function New-MMTuiState {
    <#
    .SYNOPSIS
        Creates the state of a terminal UI session.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only the in-memory state of the terminal UI or an in-memory object, not system state.')]
    param([hashtable]$Options)
    @{
        Options      = $Options
        Remote       = $null
        NuGetOffered = $false
        Rows         = @()
        Visible      = @()
        Gallery      = @{}
        Job          = $null
        # Shown when the repository check is done, if there is one (see Start-MMTuiLookup).
        LookupMessage = ''
        Mode         = 'list'
        # The help screen (?): its first line shown, and the mode to go back to.
        HelpTop      = 0
        HelpReturn   = 'list'
        Cursor       = 0
        Top          = 0
        CurrentName  = $null
        Filter       = ''
        Views        = @('All', 'Updates', 'Multiple versions', 'Loaded')
        View         = 0
        Sorts        = @('Name', 'Status', 'Versions', 'Scope', 'Reclaimable')
        Sort         = 0
        # Clicking the sorted column's header again reverses it (see Invoke-MMTuiMouse); S and a
        # click on another header sort ascending.
        SortDescending = $false
        # Shows only the modules with a version in this scope (C cycles it; see Update-MMTuiVisible).
        Scopes       = @('All', 'AllUsers', 'CurrentUser', 'System', 'Other')
        InScope      = 0
        Group        = $true
        Expanded     = @{}
        Message      = ''
        MessageStyle = 'Dim'
        Confirm      = $null
        Detail       = $null
        DCursor      = 0
        DTop         = 0
        DSelected    = @{}
        # Details view: each version's size in bytes by folder ($null if it couldn't be read; see
        # Update-MMTuiDetailSize), and each version's dependencies (see Get-MMTuiDependencyInfo).
        # Both are cleared when the modules are rescanned.
        Sizes        = @{}
        # Multiple versions view: the old versions removing them (O) would remove, by module (see
        # Update-MMTuiReclaimable). Cleared when the modules are rescanned.
        Reclaim      = $null
        # Update release notes being fetched (see Show-MMTuiReleaseNotes).
        Notes        = $null
        DepIndex     = $null
        DepInfo      = @{}
        Task         = $null
        Log          = [System.Collections.Generic.List[object]]::new()
        LogOpen      = $false
        LogScroll    = 0
        LogBody      = 0
        Progress     = $null
        Width        = 0
        Height       = 0
        ListHeight   = 0
        # Bumped when row statuses change, and what the visible rows were last worked out from
        # (see Update-MMTuiVisible -IfChanged).
        StatusVersion = 0
        VisibleKey   = $null
        # The lines last drawn (see Write-MMTuiFrame); $null draws the whole screen next time.
        Screen       = $null
        Spinner      = 0
        Scanning     = $false
        Quit         = $false
        # Mouse input (see Enable-MMTuiMouse, Read-MMTuiInput and Invoke-MMTuiMouse): how it arrives,
        # keys read while looking for a mouse report, the last click (for double-clicks), and where
        # the last frame drew what (set by Get-MMTuiFrame).
        Mouse        = $null
        PendingKeys  = [System.Collections.Generic.Queue[object]]::new()
        # Input read in a batch and found not to be pasted, still to be handled, and until when keys
        # are taken as the rest of a paste (see Read-MMTuiInput). Redraw asks for the screen to be
        # drawn again although no input is returned (to show that a paste was ignored).
        InputQueue   = [System.Collections.Generic.Queue[object]]::new()
        PasteUntil   = $null
        PastedKeys   = 0
        Redraw       = $false
        LastClick    = $null
        Layout       = @{}
    }
}
