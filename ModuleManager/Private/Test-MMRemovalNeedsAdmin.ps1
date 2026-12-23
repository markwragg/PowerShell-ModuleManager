function Test-MMRemovalNeedsAdmin {
    <#
    .SYNOPSIS
        Returns $true if this session can't remove versions installed for all users.

    .DESCRIPTION
        They're refused (see Remove-MMInstallation) unless the session is elevated. With -WhatIf
        nothing is removed, so they're treated as if they could be. $WhatIfPreference is the
        calling cmdlet's, as this runs in its scope.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()
    -not $WhatIfPreference -and -not $script:MMTuiWhatIf -and -not (Test-MMIsAdmin)
}
