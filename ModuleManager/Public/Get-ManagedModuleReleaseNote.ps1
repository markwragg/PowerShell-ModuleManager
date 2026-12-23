function Get-ManagedModuleReleaseNote {
    <#
    .SYNOPSIS
        Gets the release notes of every version an update brings, from the one after the installed version to the latest.

    .DESCRIPTION
        For each module, outputs one object per version newer than the installed version and no
        newer than the latest version in its repository, newest first, with the version's
        publish date and release notes. Use it to read what changed in every version an update
        brings, not only the latest. A module with no update (up to date, or newer than the
        repository) gets the latest version's release notes.

        The installed and latest versions come from Get-ManagedModuleUpdate, so holds (see
        Set-ManagedModuleHold) are taken into account as they are there: a module held within a
        version range gets the notes up to the newest version the hold allows (or the newest of
        all with -IgnoreHold), and a module a hold keeps from every newer version gets the notes
        up to the newest version. Pipe Get-ManagedModuleUpdate to this command to use its
        results, or give -FromVersion and -ToVersion for other versions. With both, and
        -Repository, the module doesn't need to be installed.

        Many modules publish a link to their change log on GitHub (such as CHANGELOG.md) as every
        version's release notes. Such a link is replaced with the version's section of the change
        log, and Source says which file it's from. Use -NoChangelog to keep the links.

        The release notes are fetched from the repository when you run this, for several modules
        at a time, and aren't cached.

    .PARAMETER Name
        One or more module names. Wildcards are supported. Accepts pipeline input from
        Get-ManagedModuleUpdate and Get-ManagedModule. A name (not a wildcard pattern) that isn't
        installed is an error, unless -FromVersion, -ToVersion and -Repository are all given.

    .PARAMETER Exclude
        Leave out modules with these names. Wildcards are supported.

    .PARAMETER FromVersion
        Get the release notes of the versions after this one, instead of after the installed
        version. Takes the InstalledVersion property of Get-ManagedModuleUpdate's results from
        the pipeline.

    .PARAMETER ToVersion
        Get the release notes of the versions up to and including this one, instead of up to the
        latest version. Takes the LatestVersion property of Get-ManagedModuleUpdate's results
        from the pipeline.

    .PARAMETER Repository
        Get the release notes from this repository instead of the one each module was installed from.

    .PARAMETER IncludePrerelease
        Include prerelease versions. Modules whose installed version, or -ToVersion, is a
        prerelease always include them.

    .PARAMETER IgnoreHold
        Leave out holds (see Set-ManagedModuleHold) when finding the latest version, so a module
        held within a version range gets the notes up to its newest version.

    .PARAMETER NoChangelog
        Keep release notes that are only a link to a change log on GitHub as they are, rather
        than reading the version's section of the change log.

    .PARAMETER Refresh
        Check the repository for the latest version again, instead of using a result cached by
        Get-ManagedModuleUpdate in the last 30 minutes.

    .PARAMETER IncludeSystem
        Include modules that ship with PowerShell or Windows.

    .EXAMPLE
        Get-ManagedModuleReleaseNote Pester

        Gets the release notes of every version of Pester after the installed version, up to the latest.

    .EXAMPLE
        Get-ManagedModuleUpdate -Outdated | Get-ManagedModuleReleaseNote

        Gets the release notes of every update available.

    .EXAMPLE
        Get-ManagedModuleReleaseNote Pester -FromVersion 5.0.0 -ToVersion 5.7.1 -Repository PSGallery

        Gets the release notes of Pester 5.0.1 to 5.7.1 from the PowerShell Gallery, whether or not Pester is installed.

    .EXAMPLE
        Get-ManagedModuleReleaseNote Az.Accounts | Format-List Version, Published, ReleaseNotes

        Shows each version's notes in full.
    #>
    [CmdletBinding()]
    [OutputType('ModuleManager.ReleaseNote')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [SupportsWildcards()]
        [string[]]$Name,

        [SupportsWildcards()]
        [string[]]$Exclude,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('InstalledVersion')]
        [string]$FromVersion,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('LatestVersion')]
        [string]$ToVersion,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$Repository,

        [switch]$IncludePrerelease,

        [switch]$IgnoreHold,

        [switch]$NoChangelog,

        [switch]$Refresh,

        [switch]$IncludeSystem
    )

    begin {
        # Each module to get the notes of: @{ Name; Repository; From; To }. Those missing a version or
        # repository (or named by a wildcard pattern) are looked up with Get-ManagedModuleUpdate first.
        $requests = [System.Collections.Generic.List[hashtable]]::new()
    }
    process {
        foreach ($n in $Name) {
            if (-not $n -or ($Exclude | Where-Object { $n -like $_ })) { continue }
            $requests.Add(@{ Name = $n; Repository = $Repository; From = $FromVersion; To = $ToVersion })
        }
    }
    end {
        $targets = [System.Collections.Generic.List[hashtable]]::new()
        $lookups = [System.Collections.Generic.List[hashtable]]::new()
        foreach ($r in $requests) {
            if ($r.From -and $r.To -and $r.Repository -and -not [WildcardPattern]::ContainsWildcardCharacters($r.Name)) { $targets.Add($r) }
            else { $lookups.Add($r) }
        }

        # One Get-ManagedModuleUpdate call per repository asked for (none: each module's own).
        foreach ($group in @($lookups | Group-Object -Property { [string]$_.Repository })) {
            $check = @{ Name = @($group.Group | ForEach-Object { $_.Name } | Select-Object -Unique); IncludePrerelease = $IncludePrerelease; IgnoreHold = $IgnoreHold; Refresh = $Refresh; IncludeSystem = $IncludeSystem; Exclude = $Exclude }
            if ($group.Name) { $check.Repository = $group.Name }
            foreach ($u in @(Get-ManagedModuleUpdate @check)) {
                $request = $group.Group | Where-Object { $u.Name -like $_.Name } | Select-Object -First 1
                $from = $request.From
                if (-not $from) { $from = [string]$u.InstalledVersion }
                $to = $request.To
                if (-not $to) { $to = [string]$u.LatestVersion }
                if (-not $to -or $u.Status -in 'NotInRepository', 'Unlisted', 'Error') {
                    $why = "its status is $($u.Status)"
                    if ($u.Error) { $why = $u.Error.TrimEnd('.') }
                    Write-Error -Message "Can't get the release notes of $($u.Name) from $($u.Repository): $why." -Category ObjectNotFound -TargetObject $u.Name
                    continue
                }
                $targets.Add(@{ Name = $u.Name; Repository = [string]$u.Repository; From = $from; To = $to })
            }
        }

        $pages = Get-MMReleaseNotePage -Module $targets.ToArray()
        $done = @{}
        foreach ($t in $targets) {
            $key = "$($t.Name)|$($t.Repository)|$($t.From)|$($t.To)".ToLowerInvariant()
            if ($done.ContainsKey($key)) { continue }
            $done[$key] = $true

            $from = ConvertTo-MMVersionBound $t.From
            $to = ConvertTo-MMVersionBound $t.To
            if (-not $from -or -not $to) {
                Write-Error -Message "Can't get the release notes of $($t.Name): '$($t.From)' or '$($t.To)' isn't a version." -Category InvalidArgument -TargetObject $t.Name
                continue
            }
            $prerelease = $IncludePrerelease -or [bool]$from.Prerelease
            $firstPage = $pages["$($t.Repository)|$($t.Name)".ToLowerInvariant()]
            try {
                if ((Compare-MMVersion $to.Version $to.Prerelease $from.Version $from.Prerelease) -gt 0) {
                    $notes = @(Get-MMUpdateReleaseNote -Name $t.Name -Repository $t.Repository -FromVersion $t.From -ToVersion $t.To -Prerelease $prerelease -FirstPage $firstPage)
                    $what = "after $($t.From) up to $($t.To)"
                }
                else {
                    # No update: the notes of -ToVersion (the latest version) alone.
                    $notes = @(Get-MMUpdateReleaseNote -Name $t.Name -Repository $t.Repository -FromVersion '0.0' -ToVersion $t.To -Prerelease ($prerelease -or [bool]$to.Prerelease) -FirstPage $firstPage |
                            Where-Object { $b = ConvertTo-MMVersionBound $_.Version; (Compare-MMVersion $b.Version $b.Prerelease $to.Version $to.Prerelease) -eq 0 } |
                            Select-Object -First 1)
                    $what = $t.To
                }
            }
            catch {
                Write-Error -Message "Can't get the release notes of $($t.Name) from $($t.Repository): $_" -Category ConnectionError -TargetObject $t.Name
                continue
            }
            if (-not $notes) {
                Write-Warning "$($t.Repository) has no listed versions of $($t.Name) $what."
                continue
            }
            if ($NoChangelog) { $notes = @($notes | Select-Object -Property *, @{ Name = 'Source'; Expression = { $null } }) }
            else { $notes = @(Resolve-MMChangelogNote -Note $notes) }

            foreach ($n in $notes) {
                [pscustomobject]@{
                    PSTypeName   = 'ModuleManager.ReleaseNote'
                    Name         = $t.Name
                    Version      = $n.Version
                    Published    = $n.Published
                    ReleaseNotes = $n.ReleaseNotes
                    # The change log the notes are from, when the version's notes were a link to it.
                    Source       = $n.Source
                    Repository   = $t.Repository
                }
            }
        }
    }
}
