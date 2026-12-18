function Write-MMNotFound {
    <#
    .SYNOPSIS
        Writes an error for each module name (not a wildcard pattern) that matched nothing installed.

    .DESCRIPTION
        Get-Module and friends say nothing when a name matches no module, so a mistyped name in
        Update-ManagedModule silently did nothing. Wildcard patterns that match nothing are left
        alone, as they are in PowerShell's own commands.

        When a name was left out only because of -Scope, or because the module ships with PowerShell
        or Windows (System), the error says so.
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()][string[]]$Name,
        # The modules or versions found, with a Name property.
        [AllowEmptyCollection()][object[]]$Found,
        [string[]]$Scope,
        [switch]$IncludeSystem,
        [string[]]$Exclude,
        [Parameter(Mandatory)][System.Management.Automation.PSCmdlet]$Cmdlet
    )

    $foundNames = @{}
    foreach ($f in $Found) { if ($f -and $f.Name) { $foundNames[([string]$f.Name).ToLowerInvariant()] = $true } }

    $missing = @(foreach ($n in $Name) {
            if (-not $n -or [WildcardPattern]::ContainsWildcardCharacters($n)) { continue }
            if ($foundNames.ContainsKey($n.ToLowerInvariant())) { continue }
            # Left out on purpose.
            if ($Exclude -and (Test-MMNameMatch -Name $n -Pattern $Exclude)) { continue }
            $n
        })
    if (-not $missing) { return }

    # Only looked for again when something's missing, to say why.
    $elsewhere = @{}
    foreach ($i in @(Get-MMInstalledVersion -Name $missing -IncludeSystem)) {
        $key = $i.Name.ToLowerInvariant()
        if (-not $elsewhere.ContainsKey($key)) { $elsewhere[$key] = [System.Collections.Generic.List[string]]::new() }
        if (-not $elsewhere[$key].Contains($i.Scope)) { $elsewhere[$key].Add($i.Scope) }
    }

    foreach ($n in $missing) {
        $message = "No installed module named '$n' was found."
        $scopes = $elsewhere[$n.ToLowerInvariant()]
        if ($scopes) {
            $hints = [System.Collections.Generic.List[string]]::new()
            if ($Scope -and @($scopes | Where-Object { $Scope -notcontains $_ }).Count) {
                $hints.Add("it's installed for $($scopes -join ', '), not $($Scope -join ', ')")
            }
            elseif ($scopes -contains 'System' -and -not $IncludeSystem) {
                $hints.Add('it ships with PowerShell or Windows (scope System): use -IncludeSystem to include it')
            }
            if ($hints.Count) { $message = "No installed module named '$n' was found: $($hints -join '; ')." }
        }
        $Cmdlet.WriteError([System.Management.Automation.ErrorRecord]::new(
                [System.Management.Automation.ItemNotFoundException]::new($message),
                'ModuleManager.NotFound', 'ObjectNotFound', $n))
    }
}
