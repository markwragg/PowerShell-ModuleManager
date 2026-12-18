function Get-ManagedModuleHold {
    <#
    .SYNOPSIS
        Lists the modules held back from updates.

    .DESCRIPTION
        Lists the holds Set-ManagedModuleHold saved: each module name (or pattern), the versions it
        may be updated to (none when Version is empty), and why.

    .PARAMETER Name
        Only list holds whose name matches these. Wildcards are supported. A hold on a pattern,
        such as Az.*, is listed for a name it covers, such as Az.Accounts.

    .EXAMPLE
        Get-ManagedModuleHold

        Lists every hold.

    .EXAMPLE
        Get-ManagedModuleHold | Remove-ManagedModuleHold

        Removes every hold.
    #>
    [CmdletBinding()]
    [OutputType('ModuleManager.Hold')]
    param(
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [SupportsWildcards()]
        [string[]]$Name = '*'
    )
    begin {
        $holds = @((Read-MMSetting).Holds)
        $seen = @{}
    }
    process {
        foreach ($h in $holds) {
            if ($seen.ContainsKey($h.Name)) { continue }
            $match = $false
            foreach ($n in $Name) {
                if ($h.Name -like $n -or ([WildcardPattern]::ContainsWildcardCharacters($h.Name) -and -not [WildcardPattern]::ContainsWildcardCharacters($n) -and $n -like $h.Name)) { $match = $true; break }
            }
            if ($match) { $seen[$h.Name] = $true; $h }
        }
    }
}
