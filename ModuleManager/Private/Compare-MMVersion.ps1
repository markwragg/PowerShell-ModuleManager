function Compare-MMVersion {
    <#
    .SYNOPSIS
        Compares two versions, with optional prerelease labels, using SemVer precedence.

    .DESCRIPTION
        Compares two versions with optional prerelease labels using SemVer precedence rules, except
        that 'beta10' is newer than 'beta9' (see Get-MMPrereleaseKey).
        Returns -1 if A < B, 0 if equal, 1 if A > B.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Position = 0)][AllowNull()][object]$VersionA,
        [Parameter(Position = 1)][AllowNull()][AllowEmptyString()][string]$PrereleaseA,
        [Parameter(Position = 2)][AllowNull()][object]$VersionB,
        [Parameter(Position = 3)][AllowNull()][AllowEmptyString()][string]$PrereleaseB
    )

    $c = (ConvertTo-MMVersion $VersionA).CompareTo((ConvertTo-MMVersion $VersionB))
    if ($c -ne 0) { return [Math]::Sign($c) }

    $aStable = [string]::IsNullOrEmpty($PrereleaseA)
    $bStable = [string]::IsNullOrEmpty($PrereleaseB)
    if ($aStable -and $bStable) { return 0 }
    if ($aStable) { return 1 }   # 1.0.0 > 1.0.0-beta
    if ($bStable) { return -1 }

    [Math]::Sign([string]::CompareOrdinal((Get-MMPrereleaseKey $PrereleaseA), (Get-MMPrereleaseKey $PrereleaseB)))
}
