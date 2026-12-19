function New-MMHold {
    <#
    .SYNOPSIS
        Makes a hold object: a module name (or pattern) that isn't updated, or only within a range.

    .DESCRIPTION
        Version is as the user gave it: empty (never update), a wildcard version such as '13.*'
        (stay on 13.x), an exact version such as '13.2.0' (stay on it), or a NuGet range such as
        '[13.0, 14.0)'. VersionRange is the NuGet range it means (see ConvertTo-MMHoldRange), or
        '' for a hold with no version.
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Creates an in-memory object; changes no system state.')]
    param(
        [Parameter(Mandatory)][string]$Name,
        [AllowNull()][AllowEmptyString()][string]$Version,
        [AllowNull()][AllowEmptyString()][string]$Reason,
        [AllowNull()][object]$Created
    )
    $when = $null
    if ($Created -is [datetime]) { $when = $Created }
    elseif ($Created) {
        $parsed = [datetime]::MinValue
        if ([datetime]::TryParse([string]$Created, [Globalization.CultureInfo]::InvariantCulture,
                [Globalization.DateTimeStyles]::RoundtripKind, [ref]$parsed)) { $when = $parsed }
    }
    $text = $null
    if ($Version -and $Version.Trim()) { $text = $Version.Trim() }
    [pscustomobject]@{
        PSTypeName   = 'ModuleManager.Hold'
        Name         = $Name.Trim()
        Version      = $text
        VersionRange = ConvertTo-MMHoldRange $text
        Reason       = $(if ($Reason) { $Reason } else { $null })
        Created      = $when
    }
}
