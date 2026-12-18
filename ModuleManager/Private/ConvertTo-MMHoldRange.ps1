function ConvertTo-MMHoldRange {
    <#
    .SYNOPSIS
        Converts the version a module is held at into the NuGet range of versions it may update to.

    .DESCRIPTION
          ''               ''            (no version: never updated)
          '13.*'           '[13.*]'      (13.0 or later, below 14.0)
          '13.2.0'         '[13.2.0]'    (exactly 13.2.0)
          '[13.0, 14.0)'   unchanged     (a NuGet range)
        Throws for text that isn't a version, wildcard version or range.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()][AllowEmptyString()][string]$Version)

    if (-not $Version -or -not $Version.Trim()) { return '' }
    $text = $Version.Trim()
    $bound = '\d+(?:\.(?:\d+|\*)){0,3}(?:-[0-9A-Za-z.-]+)?|\*'
    if ($text -match "^[\[\(]\s*(?:$bound)?\s*(?:,\s*(?:$bound)?\s*)?[\]\)]$") { return $text }
    if ($text -match "^(?:$bound)$") { return "[$text]" }
    throw "'$Version' isn't a version, a wildcard version such as '13.*', or a version range such as '[13.0, 14.0)'."
}
