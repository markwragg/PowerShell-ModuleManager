function Receive-MMGalleryLookup {
    <#
    .SYNOPSIS
        Collects finished repository lookups from a lookup job, returning only the new results.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][object]$Job)

    foreach ($task in $Job.Tasks) {
        if ($task.Collected -or -not $task.Handle.IsCompleted) { continue }
        $task.Collected = $true
        $output = @()
        $failure = $null
        try { $output = @($task.PowerShell.EndInvoke($task.Handle)) }
        catch { $failure = $_.Exception.Message }
        finally { $task.PowerShell.Dispose() }

        if ($failure) {
            $taskRange = ''
            if ($task.PSObject.Properties['Range'] -and $task.Range) { $taskRange = [string]$task.Range }
            $output = foreach ($n in $task.Names) {
                [pscustomobject]@{
                    RequestedName = $n; Name = $n; Repository = $task.Repository; Prerelease = $task.Prerelease
                    Status = 'Error'; Version = $null; ModuleVersion = $null; PrereleaseLabel = $null; PublishedDate = $null
                    Dependencies = @(); Error = $failure; VersionRange = $taskRange
                }
            }
        }

        foreach ($o in $output) {
            if ($null -eq $o) { continue }
            $rawDeps = @()
            if ($o.PSObject.Properties['Dependencies']) { $rawDeps = @($o.Dependencies) }
            $deps = @(foreach ($d in $rawDeps) {
                    if (-not $d) { continue }
                    $parts = ([string]$d).Split('|', 2)
                    $range = ''
                    if ($parts.Count -gt 1) { $range = $parts[1] }
                    New-MMDependency -Name $parts[0] -VersionRange $range
                })
            $unlistedVersions = $null
            if ($o.PSObject.Properties['UnlistedVersions'] -and $null -ne $o.UnlistedVersions) { $unlistedVersions = [string[]]@($o.UnlistedVersions) }
            $installedKey = $null
            if ($task.PSObject.Properties['Installed'] -and $task.Installed) { $installedKey = $task.Installed[[string]$o.RequestedName] }
            $guid = $null
            if ($o.PSObject.Properties['Guid'] -and $o.Guid) { $guid = [string]$o.Guid }
            $lookupRange = ''
            if ($o.PSObject.Properties['VersionRange'] -and $o.VersionRange) { $lookupRange = [string]$o.VersionRange }
            $notes = $null
            if ($o.PSObject.Properties['ReleaseNotes'] -and $o.ReleaseNotes) { $notes = [string]$o.ReleaseNotes }
            $newest = $null
            if ($o.PSObject.Properties['NewestVersion'] -and $o.NewestVersion) { $newest = [string]$o.NewestVersion }
            $result = [pscustomobject]@{
                RequestedName   = [string]$o.RequestedName
                Name            = [string]$o.Name
                Repository      = [string]$o.Repository
                Prerelease      = [bool]$o.Prerelease
                Status          = [string]$o.Status
                Version         = $o.Version
                ModuleVersion   = $o.ModuleVersion
                PrereleaseLabel = $o.PrereleaseLabel
                PublishedDate   = $o.PublishedDate
                Dependencies    = $deps
                # The repository module's GUID; $null when the lookup didn't report it.
                Guid            = $guid
                Error           = $o.Error
                # Installed versions the publisher has unlisted; $null when that wasn't checked.
                UnlistedVersions = $unlistedVersions
                # The latest version's release notes, when the repository has them.
                ReleaseNotes    = $notes
                # A held module's (or -NoMajor's) range: Version is the newest inside it, and
                # NewestVersion the newest of all. '' when Version is the newest.
                VersionRange    = $lookupRange
                NewestVersion   = $newest
                # Which versions were installed when it was looked up (see Get-MMCachedResult).
                Installed       = $installedKey
                CachedAt        = [datetime]::UtcNow
            }
            $key = Get-MMCacheKey $result.RequestedName $result.Repository $result.Prerelease $lookupRange
            if ($result.Status -ne 'Error') { $script:MMGalleryCache[$key] = $result }
            $request = $null
            if ($Job.PSObject.Properties['Requests'] -and $Job.Requests) { $request = $Job.Requests[$key] }
            $result = Add-MMHoldInfo -Result $result -Request $request
            $Job.Results.Add($result)
            $result
        }
    }

    $Job.Done = $Job.Results.Count
    if ($Job.Pool -and -not ($Job.Tasks | Where-Object { -not $_.Collected })) {
        $Job.Pool.Close()
        $Job.Pool.Dispose()
        $Job.Pool = $null
        Close-MMLookupLock $Job
    }
}
