function Add-MMHoldInfo {
    <#
    .SYNOPSIS
        Returns a copy of a lookup result with the hold of the request it answers (Held, HoldVersion, HoldReason).

    .DESCRIPTION
        Results are cached without holds, as a hold can be set or removed while they're cached: a
        hold with a version changes the lookup (its range is part of the cache key), but one without
        doesn't. So each result is given the hold of the request it answers when it's handed out.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object]$Result,
        [AllowNull()][object]$Request
    )
    $copy = $Result.PSObject.Copy()
    $held = $false; $version = $null; $reason = $null
    if ($Request -and $Request.PSObject.Properties['Held'] -and $Request.Held) {
        $held = $true
        $version = $Request.HoldVersion
        $reason = $Request.HoldReason
    }
    $copy | Add-Member -NotePropertyName Held -NotePropertyValue $held -Force
    $copy | Add-Member -NotePropertyName HoldVersion -NotePropertyValue $version -Force
    $copy | Add-Member -NotePropertyName HoldReason -NotePropertyValue $reason -Force
    $copy
}
