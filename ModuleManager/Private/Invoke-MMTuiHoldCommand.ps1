function Invoke-MMTuiHoldCommand {
    <#
    .SYNOPSIS
        Runs a script block that reads or changes holds, on the computer the terminal UI is managing.

    .DESCRIPTION
        Holds are kept in a settings file on each computer. The script block runs in ModuleManager's
        scope, here or on the remote computer, and only sees what's in -ArgumentList.
    #>
    param([hashtable]$State, [scriptblock]$ScriptBlock, [object[]]$ArgumentList = @())
    if ($State.Remote) { return Invoke-MMRemote -Remote $State.Remote -ScriptBlock $ScriptBlock -ArgumentList $ArgumentList }
    & $ScriptBlock @ArgumentList
}
