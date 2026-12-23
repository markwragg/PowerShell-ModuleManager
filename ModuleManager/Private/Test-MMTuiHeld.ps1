function Test-MMTuiHeld {
    <#
    .SYNOPSIS
        Returns $true if a terminal UI row's module is held (see Set-ManagedModuleHold), as of its repository check.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()][object]$Row)
    [bool]($Row -and $Row.Result -and $Row.Result.PSObject.Properties['Held'] -and $Row.Result.Held)
}
