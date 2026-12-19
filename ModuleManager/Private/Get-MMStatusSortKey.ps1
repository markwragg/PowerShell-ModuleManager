function Get-MMStatusSortKey {
    <#
    .SYNOPSIS
        Gives a terminal UI row's rank in the Status sort (see $script:MMStatusSortOrder).

    .DESCRIPTION
        An update ranks by its kind, Major, Minor or Patch, as the Status column shows it, so
        rows with the same label sort together. A status with no rank goes last.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)][object]$Row
    )

    $status = [string]$Row.Status
    if ($status -eq 'UpdateAvailable' -and $Row.PSObject.Properties['UpdateType'] -and $Row.UpdateType) {
        $typed = "$($Row.UpdateType)Update"
        if ($script:MMStatusSortOrder.ContainsKey($typed)) { $status = $typed }
    }
    if ($status -and $script:MMStatusSortOrder.ContainsKey($status)) { return [int]$script:MMStatusSortOrder[$status] }
    [int]::MaxValue
}
