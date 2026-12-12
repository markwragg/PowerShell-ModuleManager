function Close-MMLookupLock {
    <#
    .SYNOPSIS
        Disposes a repository lookup job's lock (see Start-MMGalleryLookup) once its runspaces are done.
    #>
    [CmdletBinding()]
    param([object]$Job)
    if (-not $Job -or -not $Job.PSObject.Properties['Lock'] -or -not $Job.Lock) { return }
    try { $Job.Lock.Dispose() } catch { Write-Debug $_ }
    $Job.Lock = $null
}
