function Get-MMUpdateType {
    <#
    .SYNOPSIS
        Says whether going from one version to another is a Major, Minor or Patch update.

    .DESCRIPTION
        Major when the first part of the version changes (1.x to 2.0), which by convention is where
        breaking changes go; Minor when the second does; Patch for anything else newer, including a
        newer prerelease of the same version. $null when the second version isn't newer.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()][AllowEmptyString()][string]$Installed,
        [AllowNull()][AllowEmptyString()][string]$Latest
    )
    $from = ConvertTo-MMVersionBound $Installed
    $to = ConvertTo-MMVersionBound $Latest
    if (-not $from -or -not $to) { return $null }
    if ((Compare-MMVersion $to.Version $to.Prerelease $from.Version $from.Prerelease) -le 0) { return $null }
    if ($to.Version.Major -ne $from.Version.Major) { return 'Major' }
    if ($to.Version.Minor -ne $from.Version.Minor) { return 'Minor' }
    'Patch'
}
