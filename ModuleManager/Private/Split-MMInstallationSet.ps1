function Split-MMInstallationSet {
    <#
    .SYNOPSIS
        Splits the installed versions of one name into modules by GUID (see Group-MMInstallation).
        Returns @{ Items; Guids; Main } per module.
    #>
    param([object[]]$Installation)

    $sets = [System.Collections.Generic.List[object]]::new()
    $unknown = [System.Collections.Generic.List[object]]::new()
    $setOf = @{}

    # Each version's GUID in one form, or '' for none. (Inline rather than a helper: this runs for
    # every installed version each time modules are listed.)
    $guids = [string[]]::new($Installation.Count)
    $managed = $null
    for ($n = 0; $n -lt $Installation.Count; $n++) {
        $i = $Installation[$n]
        $g = [guid]::Empty
        $text = ''
        if ($i.PSObject.Properties['Guid']) { $text = [string]$i.Guid }
        if ($text -and [guid]::TryParse($text, [ref]$g)) { $guids[$n] = $g.ToString() } else { $guids[$n] = '' }
        if (-not $i.Repository) { continue }
        if ($null -eq $managed) {
            $managed = @{ Items = [System.Collections.Generic.List[object]]::new(); Guids = [System.Collections.Generic.List[string]]::new(); Main = $true }
            $sets.Add($managed)
        }
        $managed.Items.Add($i)
        if ($guids[$n] -and -not $managed.Guids.Contains($guids[$n])) { $managed.Guids.Add($guids[$n]) }
    }
    for ($n = 0; $n -lt $Installation.Count; $n++) {
        $i = $Installation[$n]
        if ($i.Repository) { continue }
        $g = $guids[$n]
        if (-not $g) { $unknown.Add($i); continue }
        $set = $null
        foreach ($s in $sets) { if ($s.Guids.Contains($g)) { $set = $s; break } }
        if (-not $set) {
            $set = @{ Items = [System.Collections.Generic.List[object]]::new(); Guids = [System.Collections.Generic.List[string]]::new(); Main = $false }
            $set.Guids.Add($g)
            $sets.Add($set)
        }
        $set.Items.Add($i)
        $setOf[$i.ModuleBase] = $set
    }

    if (-not $sets.Count) {
        $sets.Add(@{ Items = $unknown; Guids = [System.Collections.Generic.List[string]]::new(); Main = $true })
        return $sets.ToArray()
    }
    # With nothing installed from a repository, the main module is the one with the newest version.
    $main = @($sets | Where-Object { $_.Main })[0]
    if (-not $main) {
        foreach ($i in @(Get-MMSortedInstallation @($Installation | Where-Object { $setOf.ContainsKey($_.ModuleBase) }))) { $main = $setOf[$i.ModuleBase]; break }
        $main.Main = $true
    }
    foreach ($i in $unknown) { $main.Items.Add($i) }
    $sets.ToArray()
}
