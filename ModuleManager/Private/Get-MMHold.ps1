function Get-MMHold {
    <#
    .SYNOPSIS
        Returns the hold that applies to a module, or $null.

    .DESCRIPTION
        A hold on the exact name wins over one on a wildcard pattern; among patterns, the first saved.
        -Holds is the list to look in (read once by the caller for many modules); without it, the
        settings file is read.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [AllowNull()][AllowEmptyCollection()][object[]]$Holds
    )
    if ($null -eq $Holds) { $Holds = @((Read-MMSetting).Holds) }
    $pattern = $null
    foreach ($h in $Holds) {
        if (-not $h) { continue }
        if ($h.Name -eq $Name) { return $h }
        if (-not $pattern -and [WildcardPattern]::ContainsWildcardCharacters($h.Name) -and $Name -like $h.Name) { $pattern = $h }
    }
    $pattern
}
