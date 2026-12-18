function Get-MMCachedResult {
    <#
    .SYNOPSIS
        Returns the cached repository lookup result for a request, if it hasn't expired.

    .DESCRIPTION
        A result looked up when other versions were installed isn't used (see Get-MMInstalledKey),
        as whether the module or its versions are unlisted may have changed.
    #>
    param([object]$Request)
    $range = ''
    if ($Request.PSObject.Properties['VersionRange']) { $range = [string]$Request.VersionRange }
    $key = Get-MMCacheKey $Request.Name $Request.Repository $Request.Prerelease $range
    $hit = $script:MMGalleryCache[$key]
    if (-not $hit -or ([datetime]::UtcNow - $hit.CachedAt) -ge $script:MMCacheLifetime) { return $null }
    if ($hit.PSObject.Properties['Installed'] -and $null -ne $hit.Installed -and $hit.Installed -ne (Get-MMInstalledKey $Request)) { return $null }
    $hit
}
