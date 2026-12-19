function Write-MMSetting {
    <#
    .SYNOPSIS
        Saves ModuleManager's settings file, creating its folder if needed.
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Called by public commands that have already confirmed the change.')]
    param([Parameter(Mandatory)][hashtable]$Settings)
    $path = Get-MMSettingsPath
    $folder = [IO.Path]::GetDirectoryName($path)
    if (-not [IO.Directory]::Exists($folder)) { $null = [IO.Directory]::CreateDirectory($folder) }
    $data = [ordered]@{
        Holds = @(foreach ($h in $Settings.Holds) {
                # Dates as ISO 8601 text: Windows PowerShell's ConvertTo-Json writes them as \/Date(...)\/.
                $created = $null
                if ($h.Created) { $created = ([datetime]$h.Created).ToUniversalTime().ToString('o', [Globalization.CultureInfo]::InvariantCulture) }
                [ordered]@{ Name = $h.Name; Version = $h.Version; Reason = $h.Reason; Created = $created }
            })
    }
    # Written whole and then moved into place, so a failure part-way never leaves half a file.
    $temporary = "$path.tmp"
    [IO.File]::WriteAllText($temporary, (ConvertTo-Json -InputObject $data -Depth 4), [Text.UTF8Encoding]::new($false))
    # [NullString]::Value, as PowerShell passes $null to a string parameter as ''.
    if ([IO.File]::Exists($path)) { [IO.File]::Replace($temporary, $path, [NullString]::Value) }
    else { [IO.File]::Move($temporary, $path) }
}
