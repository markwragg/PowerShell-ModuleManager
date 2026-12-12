function Get-MMInstalledKey {
    <#
    .SYNOPSIS
        Describes which versions of a module a repository lookup request was made for.

    .DESCRIPTION
        Whether a module, or an installed version of it, is unlisted depends on which versions
        were installed when it was looked up. Each cached result records this text, and a cached
        result is only used for a request with the same text (see Get-MMCachedResult), so that
        installing or removing a version looks the module up again.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([object]$Request)
    $newest = ''
    if ($Request.PSObject.Properties['InstalledVersion'] -and $Request.InstalledVersion) { $newest = [string]$Request.InstalledVersion }
    $all = @()
    if ($Request.PSObject.Properties['InstalledVersions']) {
        $all = @(@($Request.InstalledVersions) | Where-Object { $_ } | ForEach-Object { ([string]$_).ToLowerInvariant() } | Sort-Object -Unique)
    }
    "$($newest.ToLowerInvariant())|$($all -join ',')"
}
