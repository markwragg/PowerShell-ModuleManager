function Update-MMTuiHold {
    <#
    .SYNOPSIS
        Shows changed holds in the terminal UI: clears the selection and checks the modules again.

    .DESCRIPTION
        A hold can change which version a module is looked up at. The check uses cached results, so
        only modules that need another lookup are asked for. -Message stays on the status line when
        it's done.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only the in-memory state of the terminal UI or an in-memory object, not system state.')]
    param([hashtable]$State, [string[]]$Name, [string]$Message)
    foreach ($r in $State.Rows) { $r.Selected = $false }
    # Their results are for the holds as they were.
    foreach ($n in $Name) { $State.Gallery.Remove($n.ToLowerInvariant()) }
    Set-MMTuiMessage $State $Message 'Green'
    try { Start-MMTuiLookup $State -Message $Message }
    catch { Set-MMTuiMessage $State "$Message Could not check repositories: $($_.Exception.Message)" 'Yellow' }
}
