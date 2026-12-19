function Get-MMRequestRange {
    <#
    .SYNOPSIS
        Returns a lookup request's version range ('' for the newest version).

    .DESCRIPTION
        A held module's range (see New-MMLookupRequest), or the major version Update-ManagedModule
        -NoMajor stays on. Requests made by older code (such as a remote computer's) have none.
    #>
    param([AllowNull()][object]$Request)
    if ($Request -and $Request.PSObject.Properties['VersionRange'] -and $Request.VersionRange) { return [string]$Request.VersionRange }
    ''
}
