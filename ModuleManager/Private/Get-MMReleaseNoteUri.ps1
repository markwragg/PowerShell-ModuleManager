function Get-MMReleaseNoteUri {
    <#
    .SYNOPSIS
        Returns the address of a page (of 100) of a module's versions, with their release notes, on a NuGet v2 feed.
    #>
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Api,
        [Parameter(Mandatory)][string]$Name,
        [int]$Skip
    )
    $escaped = [uri]::EscapeDataString($Name.Replace("'", "''"))
    "$Api/FindPackagesById()?id='$escaped'&`$select=Version,Published,ReleaseNotes&`$skip=$Skip&`$top=100"
}
