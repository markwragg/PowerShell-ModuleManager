function Read-MMSetting {
    <#
    .SYNOPSIS
        Reads ModuleManager's settings file, giving empty settings when there isn't one.

    .DESCRIPTION
        Returns @{ Holds = <list of hold objects> }. A file that can't be read or parsed is reported
        with a warning (once per session for the same error) and treated as empty, so a broken
        settings file never stops modules being listed or updated. A hold that can't be read (such
        as one edited by hand with a version that isn't one) is left out, with a warning, and the
        others still apply.

        With -ForUpdate, for commands that save the settings again, it throws instead of leaving
        anything out, as saving would then delete what couldn't be read.
    #>
    [CmdletBinding()]
    param([switch]$ForUpdate)
    $settings = @{ Holds = [System.Collections.Generic.List[object]]::new() }
    $path = Get-MMSettingsPath
    if (-not [IO.File]::Exists($path)) { return $settings }
    $message = $null
    $bad = [System.Collections.Generic.List[string]]::new()
    try {
        $data = [IO.File]::ReadAllText($path) | ConvertFrom-Json -ErrorAction Stop
        if ($data -and $data.PSObject.Properties['Holds']) {
            foreach ($h in @($data.Holds)) {
                if (-not $h -or -not $h.PSObject.Properties['Name'] -or -not $h.Name) { continue }
                try {
                    $hold = New-MMHold -Name $h.Name -Version $(if ($h.PSObject.Properties['Version']) { $h.Version }) `
                        -Reason $(if ($h.PSObject.Properties['Reason']) { $h.Reason }) `
                        -Created $(if ($h.PSObject.Properties['Created']) { $h.Created })
                }
                catch { $bad.Add("$($h.Name) ($($_.Exception.Message))"); continue }
                $settings.Holds.Add($hold)
            }
        }
    }
    catch {
        if ($ForUpdate) { throw "Could not read ModuleManager's settings from $path, so nothing was changed. Correct the file, or delete it to start again: $($_.Exception.Message)" }
        $message = "Could not read ModuleManager's settings from $path, so no modules are held: $($_.Exception.Message)"
    }
    if ($bad.Count) {
        if ($ForUpdate) { throw "Could not read every hold in $path, so nothing was changed. Correct or remove these in the file: $($bad -join '; ')" }
        $message = "Could not read these holds in $path, so they don't apply: $($bad -join '; ')"
    }
    if ($message -and $script:MMSettingsWarning -ne $message) { Write-Warning $message; $script:MMSettingsWarning = $message }
    $settings
}
