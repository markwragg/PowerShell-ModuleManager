function Read-MMSetting {
    <#
    .SYNOPSIS
        Reads ModuleManager's settings file, giving empty settings when there isn't one.

    .DESCRIPTION
        Returns @{ Holds = <list of hold objects> }. A file that can't be read or parsed is reported
        with a warning (once per session for the same error) and treated as empty, so a broken
        settings file never stops modules being listed or updated.
    #>
    [CmdletBinding()]
    param()
    $settings = @{ Holds = [System.Collections.Generic.List[object]]::new() }
    $path = Get-MMSettingsPath
    if (-not [IO.File]::Exists($path)) { return $settings }
    try {
        $data = [IO.File]::ReadAllText($path) | ConvertFrom-Json -ErrorAction Stop
        if ($data -and $data.PSObject.Properties['Holds']) {
            foreach ($h in @($data.Holds)) {
                if (-not $h -or -not $h.PSObject.Properties['Name'] -or -not $h.Name) { continue }
                $settings.Holds.Add((New-MMHold -Name $h.Name -Version $(if ($h.PSObject.Properties['Version']) { $h.Version }) `
                            -Reason $(if ($h.PSObject.Properties['Reason']) { $h.Reason }) `
                            -Created $(if ($h.PSObject.Properties['Created']) { $h.Created })))
            }
        }
    }
    catch {
        $message = "Could not read ModuleManager's settings from $path, so no modules are held: $($_.Exception.Message)"
        if ($script:MMSettingsWarning -ne $message) { Write-Warning $message; $script:MMSettingsWarning = $message }
    }
    $settings
}
