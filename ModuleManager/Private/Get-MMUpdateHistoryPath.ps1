function Get-MMUpdateHistoryPath {
    <#
    .SYNOPSIS
        Returns the path of the record of updates (see Update-MMUpdateHistory), which may not exist yet.

    .DESCRIPTION
        updates.json, beside the settings file. Separate from it, as holds are the user's own
        settings, which writing this after every update shouldn't put at risk.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    [IO.Path]::Combine([IO.Path]::GetDirectoryName((Get-MMSettingsPath)), 'updates.json')
}
