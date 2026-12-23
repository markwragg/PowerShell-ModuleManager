function Get-MMArgumentCompletion {
    <#
    .SYNOPSIS
        Returns the tab completions for an argument of one of ModuleManager's commands.

    .DESCRIPTION
        -Kind is what the argument is (see MMCompletion in _Initialize.ps1, which registers this):

          Name         Installed modules
          Hold         Names and patterns that are held
          Version      The installed versions of the modules in -Name, newest first
          HoldVersion  The same, after the major and minor versions they're in ('5.*', '5.7.*')
          Repository   Registered repositories

        Never throws or writes anything, as that would appear in the middle of the command being typed.
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.CompletionResult])]
    param(
        [Parameter(Mandatory)][ValidateSet('Name', 'Hold', 'Version', 'HoldVersion', 'Repository')][string]$Kind,
        [AllowNull()][AllowEmptyString()][string]$Word,
        # The other arguments typed so far.
        [AllowNull()][System.Collections.IDictionary]$Bound
    )

    $WarningPreference = 'SilentlyContinue'
    $VerbosePreference = 'SilentlyContinue'
    if ($null -eq $Bound) { $Bound = @{} }
    # The word includes the quote it was started with, if there is one.
    $quote = ''
    if ($Word -match '^[''"]') { $quote = $Word.Substring(0, 1); $Word = $Word.Substring(1).TrimEnd($quote) }
    $pattern = "$Word*"
    try { $null = 'a' -like $pattern } catch { $pattern = "$([WildcardPattern]::Escape($Word))*" }

    $values = @()
    try {
        $values = @(switch ($Kind) {
                'Name' { Get-MMInstalledName -Pattern $pattern -IncludeSystem:($Bound.Contains('IncludeSystem') -and $Bound['IncludeSystem']) }
                # -ForUpdate throws for a file that can't be read, rather than giving the warning
                # that the next command should show.
                'Hold' { (Read-MMSetting -ForUpdate).Holds | ForEach-Object { $_.Name } | Sort-Object }
                'Repository' { Get-MMRegisteredRepository }
                default {
                    $names = @()
                    if ($Bound.Contains('Name')) { $names = @($Bound['Name'] | Where-Object { $_ -and "$_".Trim('*') }) }
                    if ($names) {
                        $installed = @(Get-MMSortedInstallation @(Get-MMInstalledVersion -Name $names))
                        if ($Kind -eq 'HoldVersion') {
                            foreach ($i in $installed) { "$($i.ModuleVersion.Major).*" }
                            foreach ($i in $installed) { "$($i.ModuleVersion.Major).$($i.ModuleVersion.Minor).*" }
                        }
                        foreach ($i in $installed) { $i.Version }
                    }
                }
            })
    }
    catch { Write-Debug $_ }

    $seen = @{}
    foreach ($value in $values) {
        $text = [string]$value
        if (-not $text -or $seen.ContainsKey($text) -or $text -notlike $pattern) { continue }
        $seen[$text] = $true
        $insert = $text
        if ($quote -eq '"') { $insert = '"' + $text.Replace('`', '``').Replace('$', '`$').Replace('"', '`"') + '"' }
        elseif ($quote -or $text -match '[^\w.*-]') { $insert = "'$($text.Replace("'", "''"))'" }
        [System.Management.Automation.CompletionResult]::new($insert, $text, 'ParameterValue', $text)
    }
}
