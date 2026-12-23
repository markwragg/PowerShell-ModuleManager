function Get-MMInstalledName {
    <#
    .SYNOPSIS
        Lists the names of installed modules that match a wildcard pattern, for tab completion.

    .DESCRIPTION
        Only looks at file and folder names, so it's quick enough for a key press even before
        anything has been scanned (Get-MMInstalledVersion reads every version's manifest).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Pattern = '*', [switch]$IncludeSystem)

    $names = [System.Collections.Generic.SortedSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($root in (Get-MMModuleRoot)) {
        if (-not $root.Exists -or ($root.Scope -eq 'System' -and -not $IncludeSystem)) { continue }
        $folders = @()
        try { $folders = [IO.Directory]::GetDirectories($root.Path) } catch { Write-Debug $_; continue }
        foreach ($folder in $folders) {
            $name = [IO.Path]::GetFileName($folder)
            if ($names.Contains($name) -or $name -notlike $Pattern) { continue }
            # A module has its files in its folder, or in a folder for each version.
            $isModule = $false
            foreach ($ext in 'psd1', 'psm1', 'dll') { if ([IO.File]::Exists([IO.Path]::Combine($folder, "$name.$ext"))) { $isModule = $true; break } }
            if (-not $isModule) {
                $children = @()
                try { $children = [IO.Directory]::GetDirectories($folder) } catch { Write-Debug $_ }
                foreach ($child in $children) {
                    $version = $null
                    if ([version]::TryParse([IO.Path]::GetFileName($child), [ref]$version) -and [IO.File]::Exists([IO.Path]::Combine($child, "$name.psd1"))) { $isModule = $true; break }
                }
            }
            if ($isModule) { $null = $names.Add($name) }
        }
    }
    $names
}
