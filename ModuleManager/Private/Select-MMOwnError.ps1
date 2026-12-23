function Select-MMOwnError {
    <#
    .SYNOPSIS
        Picks the errors worth showing out of those a command collected with -ErrorVariable.

    .DESCRIPTION
        -ErrorVariable also collects errors that were caught along the way (such as the package
        manager's own error behind each 'Failed to update' error), so this returns the module's own
        errors, or if there are none, each distinct message once.
    #>
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyCollection()][object[]]$ErrorRecord)
    $records = @($ErrorRecord | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
    $own = @($records | Where-Object { $_.FullyQualifiedErrorId -like 'ModuleManager.*' })
    if ($own) { return $own }
    $records | Group-Object -Property { $_.Exception.Message } | ForEach-Object { $_.Group[0] }
}
