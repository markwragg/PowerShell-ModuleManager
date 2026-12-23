function Get-MMPrereleaseKey {
    <#
    .SYNOPSIS
        Returns text for a prerelease label that sorts, by character code, in the order of the labels.

    .DESCRIPTION
        Follows SemVer precedence, except that numbers inside an identifier are compared as numbers,
        so 'beta10' is newer than 'beta9'. SemVer needs 'beta.10' for that, but the PowerShell Gallery
        doesn't allow dots in a label. Upper and lower case are the same.

        Also runs in lookup runspaces (see Start-MMGalleryLookup), so it uses nothing else from the module.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory, Position = 0)][string]$Label)

    $lower = $Label.ToLowerInvariant()
    $pad = [System.Text.RegularExpressions.MatchEvaluator] { param($m) $m.Value.PadLeft(20, '0') }
    $parts = foreach ($part in $lower.Split('.')) {
        # Numeric identifiers sort before alphanumeric ones.
        $kind = '1'
        if ($part -match '^[0-9]+$') { $kind = '0' }
        $kind + [regex]::Replace($part, '[0-9]+', $pad)
    }
    # [char]1 and [char]2 sort below any character a label can have, so a label sorts below one it's
    # the start of. The label itself, last, keeps 'beta1' and 'beta01' different.
    [string]::Join([string][char]2, [string[]]@($parts)) + [char]1 + $lower
}
