function Get-MMInstallationIndex {
    <#
    .SYNOPSIS
        Indexes installed versions by folder (see Get-MMPathKey), to look many up quickly.

    .DESCRIPTION
        Returns a hashtable of path key -> the installations in that folder, so that commands
        given many -ModuleBase paths (such as from Get-ManagedModuleLocation Az.*) find each one
        without searching every installed version.
    #>
    [CmdletBinding()]
    param([AllowEmptyCollection()][object[]]$Installation)
    $index = @{}
    foreach ($i in $Installation) {
        $key = Get-MMPathKey $i.ModuleBase
        if (-not $index.ContainsKey($key)) { $index[$key] = [System.Collections.Generic.List[object]]::new() }
        $index[$key].Add($i)
    }
    $index
}
