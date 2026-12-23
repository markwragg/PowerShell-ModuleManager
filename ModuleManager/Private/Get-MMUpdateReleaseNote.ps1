function Get-MMUpdateReleaseNote {
    <#
    .SYNOPSIS
        Gets the release notes of the versions an update brings: each version after the installed one, up to the update.

    .DESCRIPTION
        Outputs one object per version newer than -FromVersion and no newer than -ToVersion, newest
        first, with its Version, Published date (when known) and ReleaseNotes ($null when it has
        none). Prereleases are included with -Prerelease, or when -ToVersion is one. Unlisted
        versions are left out.

        From a NuGet v2 feed (such as the PowerShell Gallery), every version is listed by one
        request per hundred versions. Otherwise PSResourceGet or PowerShellGet lists them. Throws
        if the repository can't be asked.
    #>
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$FromVersion,
        [Parameter(Mandatory)][string]$ToVersion,
        [bool]$Prerelease,
        # The feed's first page of versions, when it's already been fetched (see Get-MMReleaseNotePage).
        [AllowNull()][object[]]$FirstPage
    )

    $from = ConvertTo-MMVersionBound $FromVersion
    $to = ConvertTo-MMVersionBound $ToVersion
    if (-not $from -or -not $to) { throw "'$FromVersion' or '$ToVersion' isn't a version." }
    $allowPre = $Prerelease -or [bool]$to.Prerelease

    # Every version, as @{ Text; Published; Notes }.
    $all = [System.Collections.Generic.List[object]]::new()
    $text = {
        param($Value)
        if ($Value -is [System.Xml.XmlElement]) { $Value = $Value.InnerText }
        if ($null -ne $Value) { $Value = ([string]$Value).Trim() }
        # $null rather than no output: no output stored in a hashtable stays AutomationNull, which
        # Select-Object turns into an empty object that [string] makes $null, not ''.
        if ($Value) { $Value } else { $null }
    }
    $api = Get-MMRepositoryApi -Name $Repository
    if ($api) {
        $skip = 0
        while ($true) {
            if ($skip -eq 0 -and $FirstPage) { $page = $FirstPage }
            else { $page = @(Invoke-RestMethod -Uri (Get-MMReleaseNoteUri -Api $api -Name $Name -Skip $skip) -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop) }
            $count = 0
            foreach ($entry in $page) {
                if ($entry -isnot [System.Xml.XmlElement] -or -not $entry.properties) { continue }
                $count++
                $published = & $text $entry.properties.Published
                # Unlisted versions are published on 1900-01-01.
                if ($published -match '^1900-01-01') { continue }
                $date = $null
                if ($published) { $date = [datetime]::Parse($published, [Globalization.CultureInfo]::InvariantCulture) }
                $all.Add(@{ Text = (& $text $entry.properties.Version); Published = $date; Notes = (& $text $entry.properties.ReleaseNotes) })
            }
            if ($count -lt 100) { break }
            $skip += 100
        }
    }
    else {
        switch (Get-MMBackend) {
            'PSResourceGet' {
                foreach ($r in @(Microsoft.PowerShell.PSResourceGet\Find-PSResource -Name $Name -Version '*' -Repository $Repository -Prerelease:$allowPre -ErrorAction Stop)) {
                    $v = [string]$r.Version
                    if ($r.Prerelease) { $v = "$v-$($r.Prerelease)" }
                    $all.Add(@{ Text = $v; Published = $r.PublishedDate; Notes = (& $text $r.ReleaseNotes) })
                }
            }
            'PowerShellGet' {
                $find = @{ Name = $Name; Repository = $Repository; AllVersions = $true; ErrorAction = 'Stop' }
                if ($allowPre -and (Get-Command -Name PowerShellGet\Find-Module).Parameters.ContainsKey('AllowPrerelease')) { $find.AllowPrerelease = $true }
                foreach ($r in @(PowerShellGet\Find-Module @find)) {
                    $all.Add(@{ Text = [string]$r.Version; Published = $r.PublishedDate; Notes = (& $text $r.ReleaseNotes) })
                }
            }
            default { throw 'Neither PSResourceGet nor PowerShellGet is available to list the versions.' }
        }
    }

    $picked = foreach ($item in $all) {
        $bound = ConvertTo-MMVersionBound $item.Text
        if (-not $bound -or ($bound.Prerelease -and -not $allowPre)) { continue }
        if ((Compare-MMVersion $bound.Version $bound.Prerelease $from.Version $from.Prerelease) -le 0) { continue }
        if ((Compare-MMVersion $bound.Version $bound.Prerelease $to.Version $to.Prerelease) -gt 0) { continue }
        [pscustomobject]@{ Version = $item.Text; Published = $item.Published; ReleaseNotes = $item.Notes; Bound = $bound }
    }
    # Newest first.
    $sorted = [System.Collections.Generic.List[object]]::new()
    foreach ($p in @($picked)) { if ($p) { $sorted.Add($p) } }
    $sorted.Sort([Comparison[object]] { param($a, $b) Compare-MMVersion $b.Bound.Version $b.Bound.Prerelease $a.Bound.Version $a.Bound.Prerelease })
    foreach ($p in $sorted) { $p | Select-Object -Property Version, Published, ReleaseNotes }
}
