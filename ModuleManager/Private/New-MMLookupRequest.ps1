function New-MMLookupRequest {
    <#
    .SYNOPSIS
        Works out which repository (and prerelease setting) to query for each module.
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only the in-memory state of the terminal UI or an in-memory object, not system state.')]
    param(
        [object[]]$ModuleInfo,
        [string]$Repository,
        [switch]$IncludePrerelease,
        # Leave holds (see Set-ManagedModuleHold) out: look up the newest version of every module.
        [switch]$IgnoreHold,
        # Lower-case name -> NuGet range to look in instead of the newest version (or a hold's
        # range), such as Update-ManagedModule -NoMajor's '[2.*]' for a module on 2.x.
        [hashtable]$VersionRange
    )
    $registered = @(Get-MMRegisteredRepository)
    $holds = @()
    if (-not $IgnoreHold) { $holds = @((Read-MMSetting).Holds) }
    foreach ($m in $ModuleInfo) {
        $repo = 'PSGallery'
        if ($Repository) { $repo = $Repository }
        elseif ($m.Repository -and $registered -contains $m.Repository) { $repo = $m.Repository }
        $installed = $null
        if ($m.PSObject.Properties['Version']) { $installed = [string]$m.Version }
        # Every installed version, to check which the publisher has unlisted. A remote lookup sends
        # them as Versions (see Start-MMTuiLookup).
        $all = @()
        if ($m.PSObject.Properties['Installations']) { $all = @(foreach ($i in @($m.Installations)) { [string]$i.Version }) }
        elseif ($m.PSObject.Properties['Versions']) { $all = @($m.Versions) }
        # A hold with a version is looked up in its range; one without, as usual (it's the status that
        # changes, see Get-MMUpdateStatus).
        $hold = $null
        if ($holds) { $hold = Get-MMHold -Name $m.Name -Holds $holds }
        $range = ''
        if ($hold) { $range = $hold.VersionRange }
        if ($VersionRange -and $VersionRange.ContainsKey($m.Name.ToLowerInvariant())) { $range = [string]$VersionRange[$m.Name.ToLowerInvariant()] }
        [pscustomobject]@{
            Name              = $m.Name
            Repository        = $repo
            Prerelease        = [bool]($IncludePrerelease -or $m.Prerelease)
            # The newest installed version, so the lookup can tell an unlisted module from a missing one.
            InstalledVersion  = $installed
            InstalledVersions = @($all | Where-Object { $_ } | Select-Object -Unique)
            VersionRange      = $range
            Held              = [bool]$hold
            HoldVersion       = $(if ($hold) { $hold.Version })
            HoldReason        = $(if ($hold) { $hold.Reason })
        }
    }
}
