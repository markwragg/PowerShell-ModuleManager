function Invoke-MMTuiCommand {
    <#
    .SYNOPSIS
        Runs a short script block on the computer the terminal UI is managing, waiting for its output.

    .DESCRIPTION
        For what's kept on each computer, such as holds. The script block runs in ModuleManager's
        scope, here or on the remote computer, and only sees what's in -ArgumentList.
    #>
    param([hashtable]$State, [scriptblock]$ScriptBlock, [object[]]$ArgumentList = @())
    if ($State.Remote) { return Invoke-MMRemote -Remote $State.Remote -ScriptBlock $ScriptBlock -ArgumentList $ArgumentList }
    & $ScriptBlock @ArgumentList
}
