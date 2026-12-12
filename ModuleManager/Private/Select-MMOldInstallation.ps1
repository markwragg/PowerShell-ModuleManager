function Select-MMOldInstallation {
    <#
    .SYNOPSIS
        Returns the installations of one module that are older than its newest -Keep versions.

    .DESCRIPTION
        Takes one module's installations, newest first (as Group-MMInstallation sorts them), and
        returns those that aren't among its newest -Keep distinct versions. Copies of the same
        version installed in more than one scope are one version, so a copy of a version that is
        kept is never returned: removing old versions must not remove, say, the all users copy of
        the newest version because there is also a current user copy.
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()][object[]]$Installation,
        [int]$Keep = 1
    )
    $kept = @{}
    foreach ($i in $Installation) {
        $key = "$(ConvertTo-MMVersion $i.ModuleVersion)-$(([string]$i.Prerelease).ToLowerInvariant())"
        if ($kept.ContainsKey($key)) { continue }
        if ($kept.Count -lt $Keep) { $kept[$key] = $true; continue }
        $i
    }
}
