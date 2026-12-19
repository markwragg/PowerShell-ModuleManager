function Get-MMCacheKey {
    <#
    .SYNOPSIS
        Builds the repository lookup cache key for a module name, repository, prerelease setting and
        version range (a held module's, or -NoMajor's; '' for the newest version).
    #>
    param([string]$Name, [string]$Repository, [bool]$Prerelease, [string]$Range)
    "$Repository|$Name|$Prerelease|$Range".ToLowerInvariant()
}
