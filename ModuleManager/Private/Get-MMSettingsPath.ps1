function Get-MMSettingsPath {
    <#
    .SYNOPSIS
        Returns the path of ModuleManager's settings file (held modules), which may not exist yet.

    .DESCRIPTION
        $env:MODULEMANAGER_SETTINGS_PATH, if set (tests use it). Otherwise $HOME/.modulemanager/settings.json,
        on every platform, as other modules keep their files in $HOME/.<module name>. The settings are the
        current user's, whichever PowerShell edition reads them.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    if ($env:MODULEMANAGER_SETTINGS_PATH) { return $env:MODULEMANAGER_SETTINGS_PATH }
    [IO.Path]::Combine($HOME, '.modulemanager', 'settings.json')
}
