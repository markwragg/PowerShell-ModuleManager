function Write-MMSetting {
    <#
    .SYNOPSIS
        Saves ModuleManager's settings file, creating its folder if needed.
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Called by public commands that have already confirmed the change.')]
    param([Parameter(Mandatory)][hashtable]$Settings)
    $data = [ordered]@{
        Holds = @(foreach ($h in $Settings.Holds) {
                # Dates as ISO 8601 text: Windows PowerShell's ConvertTo-Json writes them as \/Date(...)\/.
                $created = $null
                if ($h.Created) { $created = ([datetime]$h.Created).ToUniversalTime().ToString('o', [Globalization.CultureInfo]::InvariantCulture) }
                [ordered]@{ Name = $h.Name; Version = $h.Version; Reason = $h.Reason; Created = $created }
            })
    }
    Write-MMJsonFile -Path (Get-MMSettingsPath) -Data $data
}
