function Get-MMReleaseNotePage {
    <#
    .SYNOPSIS
        Fetches the first page of several modules' versions, with their release notes, at the same time.

    .DESCRIPTION
        Takes hashtables with a Name and Repository. Returns a hashtable of 'repository|name' (lower
        case) -> the feed's entries, for Get-MMUpdateReleaseNote's -FirstPage. Waiting for the feed
        is most of the time it takes, so several are asked for at once.

        Modules whose repository isn't a NuGet v2 feed, and requests that fail, are left out:
        Get-MMUpdateReleaseNote then asks for them itself, and reports any error.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [AllowEmptyCollection()][object[]]$Module,
        [ValidateRange(1, 64)][int]$ThrottleLimit = 8
    )

    $pages = @{}
    $uris = [ordered]@{}
    foreach ($m in $Module) {
        $api = Get-MMRepositoryApi -Name $m.Repository
        if ($api) { $uris["$($m.Repository)|$($m.Name)".ToLowerInvariant()] = Get-MMReleaseNoteUri -Api $api -Name $m.Name }
    }
    # One is no quicker this way.
    if ($uris.Count -lt 2) { return $pages }

    $activity = 'Fetching release notes'
    $tasks = [System.Collections.Generic.List[object]]::new()
    $pool = [runspacefactory]::CreateRunspacePool(1, $ThrottleLimit)
    try {
        $pool.Open()
        foreach ($key in $uris.Keys) {
            $ps = [powershell]::Create()
            $ps.RunspacePool = $pool
            [void]$ps.AddScript({
                    param($Uri)
                    $ProgressPreference = 'SilentlyContinue'
                    Invoke-RestMethod -Uri $Uri -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
                }.ToString()).AddArgument($uris[$key])
            $tasks.Add(@{ Key = $key; PowerShell = $ps; Handle = $ps.BeginInvoke() })
        }
        while ($true) {
            $done = @($tasks | Where-Object { $_.Handle.IsCompleted }).Count
            if ($done -eq $tasks.Count) { break }
            Write-Progress -Activity $activity -Status "$done of $($tasks.Count) modules" -PercentComplete ([int](100 * $done / $tasks.Count))
            Start-Sleep -Milliseconds 50
        }
        foreach ($t in $tasks) {
            try {
                $entries = @($t.PowerShell.EndInvoke($t.Handle))
                # A failed request doesn't always throw here, and would look like a module with no versions.
                if ($t.PowerShell.HadErrors) { throw "$($t.PowerShell.Streams.Error | Select-Object -First 1)" }
                $pages[$t.Key] = $entries
            }
            catch { Write-Verbose "Could not fetch $($uris[$t.Key]): $($_.Exception.Message)" }
        }
    }
    finally {
        # Also stops any still running, such as when Ctrl+C is pressed.
        foreach ($t in $tasks) { $t.PowerShell.Dispose() }
        $pool.Dispose()
        Write-Progress -Activity $activity -Completed
    }
    $pages
}
