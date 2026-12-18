function Get-MMSettingsPath {
    <#
    .SYNOPSIS
        Returns the path of ModuleManager's settings file (held modules), which may not exist yet.

    .DESCRIPTION
        $env:MODULEMANAGER_SETTINGS_PATH, if set (tests use it). Otherwise, on Windows,
        %APPDATA%\ModuleManager\settings.json, and elsewhere $XDG_CONFIG_HOME/ModuleManager/settings.json
        (~/.config by default). The settings are the current user's, whichever PowerShell edition reads them.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    if ($env:MODULEMANAGER_SETTINGS_PATH) { return $env:MODULEMANAGER_SETTINGS_PATH }
    if ($script:MMIsWindows) { $base = [Environment]::GetFolderPath('ApplicationData') }
    elseif ($env:XDG_CONFIG_HOME) { $base = $env:XDG_CONFIG_HOME }
    else { $base = [IO.Path]::Combine($HOME, '.config') }
    [IO.Path]::Combine($base, 'ModuleManager', 'settings.json')
}
