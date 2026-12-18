function Export-ManagedModule {
    <#
    .SYNOPSIS
        Saves a list of the installed modules, to install the same ones elsewhere with Restore-ManagedModule.

    .DESCRIPTION
        Lists each installed module's name, version, repository, scope and the package manager
        that installed it, and saves the list as JSON in -Path. Restore-ManagedModule reads the
        file and installs whatever isn't installed, such as on a new computer or after reinstalling
        Windows.

        By default only the newest version of each module is listed; -AllVersions lists every
        version. Modules that ship with PowerShell or Windows are never listed. Modules copied
        in by hand are listed with no repository, and Restore-ManagedModule skips them with a
        warning, as there's nowhere to install them from.

        Without -Path, the list is output instead, and can be piped to Restore-ManagedModule (for
        example, from another computer with Invoke-Command).

    .PARAMETER Path
        The file to save the list in. An existing file is replaced.

    .PARAMETER Name
        Only list these modules. Wildcards are supported.

    .PARAMETER Exclude
        Leave out modules with these names. Wildcards are supported.

    .PARAMETER Scope
        Only list modules installed in these scopes.

    .PARAMETER AllVersions
        List every installed version, not just the newest of each module.

    .PARAMETER PassThru
        With -Path, output the list too.

    .EXAMPLE
        Export-ManagedModule -Path modules.json

        Saves the newest version of every module to modules.json. On another computer,
        Restore-ManagedModule -Path modules.json installs them.

    .EXAMPLE
        Export-ManagedModule -Scope CurrentUser -Exclude Az* -Path modules.json

        Saves the modules installed for the current user, other than Az.

    .EXAMPLE
        Invoke-Command -ComputerName Server1 { Export-ManagedModule } | Restore-ManagedModule -WhatIf

        Shows which of Server1's modules aren't installed here.
    #>
    [CmdletBinding()]
    [OutputType('ModuleManager.ExportedModule')]
    param(
        [Parameter(Position = 0)]
        [string]$Path,

        [Parameter(ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [SupportsWildcards()]
        [string[]]$Name = '*',

        [SupportsWildcards()]
        [string[]]$Exclude,

        [ValidateSet('CurrentUser', 'AllUsers', 'Other')]
        [string[]]$Scope,

        [switch]$AllVersions,

        [switch]$PassThru
    )

    begin { $names = [System.Collections.Generic.List[string]]::new() }
    process { foreach ($n in $Name) { $names.Add($n) } }
    end {
        if ($names.Count -eq 0) { $names.Add('*') }
        $installs = @(Get-MMInstalledVersion -Name $names -Exclude $Exclude -Scope $Scope)
        Write-MMNotFound -Name $names -Found $installs -Scope $Scope -Exclude $Exclude -Cmdlet $PSCmdlet

        $list = @(foreach ($m in @(Group-MMInstallation -Installation $installs)) {
                $versions = @($m.Installations | Select-Object -First 1)
                if ($AllVersions) { $versions = @($m.Installations) }
                $seen = @{}
                foreach ($i in $versions) {
                    # Copies of a version in more than one scope are listed once, for the first scope.
                    if ($seen.ContainsKey([string]$i.Version)) { continue }
                    $seen[[string]$i.Version] = $true
                    [pscustomobject]@{
                        PSTypeName  = 'ModuleManager.ExportedModule'
                        Name        = $i.Name
                        Version     = [string]$i.Version
                        Repository  = $i.Repository
                        Scope       = $i.Scope
                        InstalledBy = $i.InstalledBy
                    }
                }
            })

        $manual = @($list | Where-Object { -not $_.Repository })
        if ($manual) {
            Write-Warning ("$($manual.Count) module(s) were copied in by hand rather than installed from a repository, so Restore-ManagedModule can't install them: " +
                "$(Format-MMRequiredBy @($manual | ForEach-Object { "$($_.Name) $($_.Version)" }) -Limit 5).")
        }

        if (-not $Path) { return $list }
        $data = [ordered]@{
            # The file's format, should it change.
            ModuleManagerExport = 1
            Created             = [datetime]::UtcNow.ToString('o', [Globalization.CultureInfo]::InvariantCulture)
            PSEdition           = $PSVersionTable.PSEdition
            Modules             = @(foreach ($e in $list) {
                    [ordered]@{ Name = $e.Name; Version = $e.Version; Repository = $e.Repository; Scope = $e.Scope; InstalledBy = $e.InstalledBy }
                })
        }
        $full = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Path)
        [IO.File]::WriteAllText($full, (ConvertTo-Json -InputObject $data -Depth 4), [Text.UTF8Encoding]::new($false))
        Write-Verbose "Saved $($list.Count) module version(s) to $full"
        if ($PassThru) { $list }
    }
}
