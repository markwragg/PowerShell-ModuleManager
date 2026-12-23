function Remove-ManagedModuleHold {
    <#
    .SYNOPSIS
        Removes holds, so the modules are updated as usual again.

    .DESCRIPTION
        Removes holds set with Set-ManagedModuleHold from the settings file. A hold is removed by
        the name it was set for: a hold set on a pattern (such as Az.*) is removed by that pattern,
        not by the name of a module it covers. A name with no hold is an error, unless it has
        wildcards.

    .PARAMETER Name
        The held names to remove, as Get-ManagedModuleHold lists them. Wildcards are supported:
        Remove-ManagedModuleHold * removes every hold. Accepts pipeline input from
        Get-ManagedModuleHold.

    .EXAMPLE
        Remove-ManagedModuleHold Pester

        Pester is updated to its newest version again.

    .EXAMPLE
        Get-ManagedModuleHold Az* | Remove-ManagedModuleHold

        Removes the holds on Az modules.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [SupportsWildcards()]
        [string[]]$Name
    )
    begin {
        # Not if the file can't be read, as saving it would then lose the holds in it.
        try { $settings = Read-MMSetting -ForUpdate }
        catch { $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([IO.InvalidDataException]::new($_.Exception.Message), 'ModuleManager.InvalidSettings', 'InvalidData', $null)) }
        $changed = $false
    }
    process {
        foreach ($n in $Name) {
            $matching = @($settings.Holds | Where-Object { $_.Name -like $n })
            if (-not $matching -and -not [WildcardPattern]::ContainsWildcardCharacters($n)) {
                $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new(
                        [System.Management.Automation.ItemNotFoundException]::new("There is no hold on '$n'. Get-ManagedModuleHold lists the holds."),
                        'ModuleManager.NotFound', 'ObjectNotFound', $n))
                continue
            }
            foreach ($h in $matching) {
                if (-not $PSCmdlet.ShouldProcess($h.Name, 'Remove hold')) { continue }
                $null = $settings.Holds.Remove($h)
                $changed = $true
            }
        }
    }
    end {
        if ($changed) { Write-MMSetting -Settings $settings }
    }
}
