function Set-ManagedModuleHold {
    <#
    .SYNOPSIS
        Holds a module back from updates, or keeps it within a range of versions.

    .DESCRIPTION
        A held module isn't updated by Update-ManagedModule, or the terminal UI, beyond the
        versions the hold allows. Get-ManagedModuleUpdate reports it as Held when the
        repository's newest version is outside them.

        With -Version, the module is still updated within those versions. For example, holding Az
        at 13.* updates it to the newest 13.x version, but not to 14.0. Without -Version it isn't
        updated at all.

        Holds are kept for the current user, in $HOME/.modulemanager/settings.json, and apply in
        every PowerShell session and edition. Setting a hold on a name that already has one replaces it.

    .PARAMETER Name
        The module name to hold. Wildcards are supported, such as Az.* to hold every Az module;
        a hold on a module's exact name wins over one on a pattern. The module doesn't have to be
        installed.

    .PARAMETER Version
        The versions the module may be updated to:
          13.*            any 13.x version
          13.2.*          any 13.2.x version
          13.2.0          exactly 13.2.0 (it stays there)
          [13.0, 14.0)    a NuGet version range
        Without -Version, the module isn't updated at all.

    .PARAMETER Reason
        A note saying why, shown by Get-ManagedModuleHold and in Update-ManagedModule's verbose
        messages.

    .PARAMETER PassThru
        Output the hold.

    .EXAMPLE
        Set-ManagedModuleHold Pester -Version 4.* -Reason 'Our tests need Pester 4'

        Keeps Pester on 4.x: it's updated to the newest 4.x version, but not to 5.0 or later.

    .EXAMPLE
        Set-ManagedModuleHold Az.*

        Stops every Az module being updated.

    .EXAMPLE
        Set-ManagedModuleHold PSReadLine -Version 2.3.6

        Keeps PSReadLine at 2.3.6.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('ModuleManager.Hold')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [SupportsWildcards()]
        [string[]]$Name,

        [Parameter(Position = 1)]
        [string]$Version,

        [string]$Reason,

        [switch]$PassThru
    )

    begin {
        # Checked once, before anything is saved.
        try { $null = ConvertTo-MMHoldRange $Version }
        catch { $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([ArgumentException]::new($_.Exception.Message), 'ModuleManager.InvalidVersion', 'InvalidArgument', $Version)) }
        # Not if the file can't be read, as saving it would then lose the holds in it.
        try { $settings = Read-MMSetting -ForUpdate }
        catch { $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([IO.InvalidDataException]::new($_.Exception.Message), 'ModuleManager.InvalidSettings', 'InvalidData', $null)) }
        $changed = $false
    }
    process {
        foreach ($n in $Name) {
            if (-not $n -or -not $n.Trim()) { continue }
            $hold = New-MMHold -Name $n -Version $Version -Reason $Reason -Created ([datetime]::UtcNow)
            $what = 'Hold back from updates'
            if ($hold.Version) { $what = "Hold at $($hold.Version)" }
            if (-not $PSCmdlet.ShouldProcess($hold.Name, $what)) { continue }
            $existing = @($settings.Holds | Where-Object { $_.Name -eq $hold.Name })
            foreach ($e in $existing) { $null = $settings.Holds.Remove($e) }
            $settings.Holds.Add($hold)
            $changed = $true
            if ($PassThru) { $hold }
        }
    }
    end {
        if ($changed) { Write-MMSetting -Settings $settings }
    }
}
