function Get-ManagedModuleUpdate {
    <#
    .SYNOPSIS
        Compares the installed version of each module with the latest version in its repository.

    .DESCRIPTION
        For every installed module, looks up the newest version available in the repository
        it was installed from (or PSGallery for modules installed manually) and reports
        whether an update is available.

        Lookups run in parallel and are cached for 30 minutes, so running this again, or
        running Update-ManagedModule afterwards, doesn't query the repository again. Use
        -Refresh to bypass the cache.

        Status values:
          UpdateAvailable  A newer version exists in the repository. UpdateType says whether
                           it's a Major, Minor or Patch update.
          Held             A newer version exists, but a hold (see Set-ManagedModuleHold), or
                           -NoMajor, keeps the module from it. LatestVersion is that version.
          UpToDate         The newest installed version matches the repository.
          LocalNewer       The installed version is newer than the repository version.
          NotInRepository  The module was not found in the repository. This includes a
                           repository module of the same name with a different GUID, which
                           is another publisher's module (such as a community module named
                           after one that ships with Windows). The GUIDs aren't checked for
                           PSResourceGet's lookups, which don't report them.
          Unlisted         The module is in the repository but its publisher has unlisted it
                           (usually because it is deprecated), so it can't be updated.
          VersionUnlisted  The module is listed, but its publisher has unlisted the newest
                           installed version and there's no newer one to update to. Only
                           checked for NuGet v2 feeds, such as the PowerShell Gallery.
          Error            The repository could not be queried.

        A module held at some versions (such as Set-ManagedModuleHold Az -Version 13.*) is
        compared with the newest version the hold allows: LatestVersion is that version, and
        NewestVersion the newest of all.

        Each result has the latest version's release notes (ReleaseNotes), when the repository
        has them. Pipe the results to Get-ManagedModuleReleaseNote for the notes of every version
        an update brings.

    .PARAMETER Name
        One or more module names. Wildcards are supported. Accepts pipeline input from
        Get-ManagedModule. A name (not a wildcard pattern) that isn't installed is an error.

    .PARAMETER Exclude
        Leave out modules with these names. Wildcards are supported.

    .PARAMETER Scope
        Only check modules installed in these scopes.

    .PARAMETER Repository
        Query this repository for every module instead of the one each was installed from.

    .PARAMETER IncludePrerelease
        Consider prerelease versions when finding the latest version. Modules whose newest
        installed version is a prerelease always consider prereleases.

    .PARAMETER Outdated
        Only return modules with an update available.

    .PARAMETER NoMajor
        Leave out major version updates (such as 2.x to 3.0), which by convention are where
        breaking changes go: a module whose newest version is a new major version is compared
        with the newest version of the major version installed instead. If there's none newer
        than the installed version, its status is Held.

    .PARAMETER IgnoreHold
        Leave out holds (see Set-ManagedModuleHold): compare every module with its newest version.

    .PARAMETER Refresh
        Ignore cached results and query the repository again.

    .PARAMETER IncludeSystem
        Include modules that ship with PowerShell or Windows.

    .PARAMETER ThrottleLimit
        The maximum number of concurrent repository queries. Queries made with PowerShellGet's own commands (for a repository that isn't a NuGet v2 feed, or a feed that can't be reached) still run one at a time.

    .EXAMPLE
        Get-ManagedModuleUpdate -Outdated

        Lists only the installed modules that have a newer version available in their repository.

    .EXAMPLE
        Get-ManagedModuleUpdate Pester, PSReadLine

        Compares the installed versions of Pester and PSReadLine with the latest available.

    .EXAMPLE
        Get-ManagedModuleUpdate -Outdated | Update-ManagedModule -WhatIf

        Shows which updates would be installed, without installing anything.

    .EXAMPLE
        Get-ManagedModuleUpdate -Outdated | Where-Object UpdateType -EQ Major

        Lists the modules with a new major version, which may have breaking changes.

    .EXAMPLE
        (Get-ManagedModuleUpdate Pester).ReleaseNotes

        Shows the release notes of the latest version of Pester.

    .EXAMPLE
        Get-ManagedModuleUpdate -Outdated | Get-ManagedModuleReleaseNote

        Gets the release notes of every version each available update brings, not only the latest.
    #>
    [CmdletBinding()]
    [OutputType('ModuleManager.ModuleUpdate')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Repository', Justification = 'Used in the `$lookup scriptblock, which the rule does not look inside.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'IncludePrerelease', Justification = 'Used in the `$lookup scriptblock, which the rule does not look inside.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'IgnoreHold', Justification = 'Used in the `$lookup scriptblock, which the rule does not look inside.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Refresh', Justification = 'Used in the `$lookup scriptblock, which the rule does not look inside.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'ThrottleLimit', Justification = 'Used in the `$lookup scriptblock, which the rule does not look inside.')]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [SupportsWildcards()]
        [string[]]$Name = '*',

        [SupportsWildcards()]
        [string[]]$Exclude,

        [ValidateSet('CurrentUser', 'AllUsers', 'System', 'Other')]
        [string[]]$Scope,

        [string]$Repository,

        [switch]$IncludePrerelease,

        [switch]$Outdated,

        [switch]$NoMajor,

        [switch]$IgnoreHold,

        [switch]$Refresh,

        [switch]$IncludeSystem,

        [ValidateRange(1, 64)]
        [int]$ThrottleLimit = 16
    )

    begin { $names = [System.Collections.Generic.List[string]]::new() }
    process { foreach ($n in $Name) { $names.Add($n) } }
    end {
        if ($names.Count -eq 0) { $names.Add('*') }
        $installs = @(Get-MMInstalledVersion -Name $names -Exclude $Exclude -Scope $Scope -IncludeSystem:$IncludeSystem)
        Write-MMNotFound -Name $names -Found $installs -Scope $Scope -IncludeSystem:$IncludeSystem -Exclude $Exclude -Cmdlet $PSCmdlet
        $modules = @(Group-MMInstallation -Installation $installs)
        if (-not $modules) { return }

        $lookup = {
            param([object[]]$Modules, [hashtable]$VersionRange, [switch]$NoHold)
            $requests = @(New-MMLookupRequest -ModuleInfo $Modules -Repository $Repository -IncludePrerelease:$IncludePrerelease `
                    -IgnoreHold:($IgnoreHold -or $NoHold) -VersionRange $VersionRange)
            $job = Start-MMGalleryLookup -Request $requests -ThrottleLimit $ThrottleLimit -Refresh:$Refresh
            $results = @(Wait-MMGalleryLookup -Job $job)
            $byKey = @{}
            foreach ($r in $results) {
                $range = ''
                if ($r.PSObject.Properties['VersionRange'] -and $r.VersionRange) { $range = [string]$r.VersionRange }
                $byKey[(Get-MMCacheKey $r.RequestedName $r.Repository $r.Prerelease $range)] = $r
            }
            for ($i = 0; $i -lt $Modules.Count; $i++) {
                $req = $requests[$i]
                $result = $byKey[(Get-MMCacheKey $req.Name $req.Repository $req.Prerelease (Get-MMRequestRange $req))]
                if (-not $result) {
                    $result = [pscustomobject]@{
                        Status = 'Error'; Version = $null; PublishedDate = $null; Dependencies = @()
                        Error = 'The repository lookup returned no result.'
                    }
                }
                [pscustomobject]@{ Module = $Modules[$i]; Request = $req; Result = $result; Status = (Get-MMUpdateStatus -Module $Modules[$i] -Result $result) }
            }
        }
        $checked = @(& $lookup $modules)

        # -NoMajor: modules whose update is a new major version are looked up again, for the newest
        # version of the major version they're on. (Held modules are already looked up in their range.)
        if ($NoMajor) {
            $ranges = @{}
            $again = @(foreach ($c in $checked) {
                    if ($c.Status -ne 'UpdateAvailable' -or (Get-MMRequestRange $c.Request)) { continue }
                    if ((Get-MMUpdateType ([string]$c.Module.Version) ([string]$c.Result.Version)) -ne 'Major') { continue }
                    $ranges[$c.Module.Name.ToLowerInvariant()] = "[$((ConvertTo-MMVersion $c.Module.ModuleVersion).Major).*]"
                    $c.Module
                })
            if ($again) {
                $byModule = @{}
                foreach ($c in @(& $lookup $again $ranges -NoHold)) {
                    $c.Request | Add-Member -NotePropertyName HoldVersion -NotePropertyValue "$((ConvertTo-MMVersion $c.Module.ModuleVersion).Major).*" -Force
                    $c.Request | Add-Member -NotePropertyName HoldReason -NotePropertyValue '-NoMajor' -Force
                    $byModule[$c.Module.Key] = $c
                }
                $checked = @(foreach ($c in $checked) {
                        $replacement = $byModule[$c.Module.Key]
                        # Unless that lookup failed, so the module's status is still known.
                        if ($replacement -and $replacement.Status -in 'UpdateAvailable', 'Held') { $replacement } else { $c }
                    })
            }
        }

        foreach ($c in $checked) {
            $m = $c.Module
            $req = $c.Request
            $result = $c.Result
            $status = $c.Status
            if ($Outdated -and $status -ne 'UpdateAvailable') { continue }
            $latestDeps = @()
            if ($result -and $result.PSObject.Properties['Dependencies']) { $latestDeps = @($result.Dependencies) }
            $latestVersion = $result.Version
            $newestVersion = $result.Version
            if ($result.PSObject.Properties['NewestVersion'] -and $result.NewestVersion) { $newestVersion = $result.NewestVersion }
            $published = $result.PublishedDate
            $message = $result.Error
            $notes = $null
            if ($result.PSObject.Properties['ReleaseNotes']) { $notes = $result.ReleaseNotes }
            # A held module shows the version the hold keeps it from. The lookup's details are of the
            # newest version the hold allows, so they're left out when that's another version.
            if ($status -eq 'Held') {
                if ([string]$newestVersion -ne [string]$latestVersion) { $published = $null; $notes = $null; $latestDeps = @() }
                $latestVersion = $newestVersion
            }
            # A different module of the same name (see Get-MMUpdateStatus): none of its details apply.
            $note = Get-MMDifferentModuleNote -Name $m.Name -Status $status -Result $result
            if ($note) { $latestVersion = $null; $newestVersion = $null; $published = $null; $latestDeps = @(); $message = $note; $notes = $null }
            $updateType = $null
            if ($status -eq 'UpdateAvailable') { $updateType = Get-MMUpdateType ([string]$m.Version) ([string]$latestVersion) }
            $hold = $null; $holdReason = $null
            if (($req.PSObject.Properties['Held'] -and $req.Held) -or ($req.PSObject.Properties['HoldReason'] -and $req.HoldReason -eq '-NoMajor')) {
                $hold = $req.HoldVersion
                # A hold with no version holds back every update.
                if (-not $hold) { $hold = '(all)' }
                $holdReason = $req.HoldReason
            }

            [pscustomobject]@{
                PSTypeName         = 'ModuleManager.ModuleUpdate'
                Name               = $m.Name
                InstalledVersion   = $m.Version
                LatestVersion      = $latestVersion
                Status             = $status
                UpdateType         = $updateType
                Repository         = $req.Repository
                Scope              = $m.Scope
                VersionCount       = $m.VersionCount
                PublishedDate      = $published
                IsLoaded           = $m.IsLoaded
                Path               = $m.Path
                Error              = $message
                # The newest version in the repository: the same as LatestVersion unless a hold
                # (or -NoMajor) keeps the module from it.
                NewestVersion      = $newestVersion
                # The versions the module may be updated to (see Set-ManagedModuleHold), and why.
                Hold               = $hold
                HoldReason         = $holdReason
                ReleaseNotes       = $notes
                Dependencies       = $m.Dependencies
                LatestDependencies = $latestDeps
                Installations      = $m.Installations
            }
        }
    }
}
