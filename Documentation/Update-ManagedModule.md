# Update-ManagedModule

## SYNOPSIS
Installs the latest version of one or more modules.

## SYNTAX

```
Update-ManagedModule [-Name] <String[]> [-Exclude <String[]>] [-Scope <String>] [-Repository <String>]
 [-IncludePrerelease] [-NoMajor] [-IgnoreHold] [-RemoveOldVersions] [-TrustRepository] [-PassThru]
 [-ProgressAction <ActionPreference>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## DESCRIPTION
Checks each module against its repository (using cached results from
Get-ManagedModuleUpdate where available) and installs the newest version alongside
the existing ones.
Modules that are already up to date are skipped.

Given the results of Get-ManagedModuleUpdate from the pipeline, it installs the versions
they list, so what was asked for there (such as -NoMajor) applies here too.
With
-Repository, -IncludePrerelease, -NoMajor or -IgnoreHold here, the modules are checked again.

By default the new version is installed into the same scope as the newest
version you already have.
Installing for AllUsers requires an elevated session.

Each module is updated with the package manager that installed it (PowerShellGet or
Microsoft.PowerShell.PSResourceGet), when that is available, so the module is still
recognised by that package manager's own commands, such as Update-Module or
Update-PSResource.
Modules with no install record are updated with PSResourceGet when
available, otherwise PowerShellGet.
You're warned when a module has to be updated with the
other package manager: when the one that installed it isn't available, or for a
prerelease when that is PowerShellGet 1.x, which can't install prereleases.

Dependencies:
  - The package manager installs any dependencies the new version needs.
  - When several modules are updated together, modules are updated after the modules
    they depend on (for example Az.Accounts, then the Az.* modules, then Az).
  - A module that an earlier update in the same run already installed as a dependency
    is skipped.
-Verbose and -PassThru show which module each one came with.
  - If a module loaded in this session is older than a new version needs (for example
    Az.Accounts), you're warned before anything is installed, because the new version
    can't be used until you start a new session.
  - -RemoveOldVersions runs once at the end, for every module that was updated
    (including dependencies), and keeps any old version another installed module still
    depends on.

## EXAMPLES

### EXAMPLE 1
```
Update-ManagedModule Pester
```

Installs the latest version of Pester alongside the existing versions, in the same scope.

### EXAMPLE 2
```
Get-ManagedModuleUpdate -Outdated | Update-ManagedModule -RemoveOldVersions
```

Updates every module that has a newer version available, then removes the old versions.

### EXAMPLE 3
```
Update-ManagedModule * -NoMajor -Exclude Pester
```

Updates every module except Pester, staying on the major version each is on.

### EXAMPLE 4
```
Update-ManagedModule * -WhatIf
```

Shows what would be updated without installing anything.

### EXAMPLE 5
```
Get-ManagedModuleUpdate -Outdated | Update-ManagedModule -RemoveOldVersions -WhatIf
```

Shows which modules would be updated, and which old versions would then be removed and
how much space that would free, without changing anything.

## PARAMETERS

### -Name
One or more module names.
Wildcards are supported.
Accepts pipeline input from
Get-ManagedModule and Get-ManagedModuleUpdate.
A name (not a wildcard pattern) that isn't
installed is an error.

```yaml
Type: String[]
Parameter Sets: (All)
Aliases:

Required: True
Position: 1
Default value: None
Accept pipeline input: True (ByPropertyName, ByValue)
Accept wildcard characters: True
```

### -Exclude
Leave out modules with these names.
Wildcards are supported.
For example,
Update-ManagedModule * -Exclude Az* updates everything but Az.

```yaml
Type: String[]
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: True
```

### -Scope
Install the new version into this scope instead of the existing one.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Repository
Install from this repository instead of the one the module came from.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -IncludePrerelease
Allow updating to a prerelease version.

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: False
Accept pipeline input: False
Accept wildcard characters: False
```

### -NoMajor
Don't update to a new major version (such as 2.x to 3.0), which by convention is where
breaking changes go: update to the newest version of the major version installed instead,
if there's a newer one.

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: False
Accept pipeline input: False
Accept wildcard characters: False
```

### -IgnoreHold
Update held modules too (see Set-ManagedModuleHold), to their newest version.

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: False
Accept pipeline input: False
Accept wildcard characters: False
```

### -RemoveOldVersions
After updating, uninstall the older versions of the updated modules (and of any
dependencies installed with them), except versions other installed modules depend on.
With -WhatIf, also says which old versions it would remove (not including those of
dependencies the updates would install, which can't be known until they're installed).

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: False
Accept pipeline input: False
Accept wildcard characters: False
```

### -TrustRepository
Don't prompt when installing from an untrusted repository.

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: False
Accept pipeline input: False
Accept wildcard characters: False
```

### -PassThru
Output the inventory entry of each updated module.
Modules installed as a dependency of
another update have an UpdatedAsDependencyOf property naming that module.
Each module is
output as soon as it's updated, or, with -RemoveOldVersions, once the old versions have
been removed, so it shows the versions that are left.

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: False
Accept pipeline input: False
Accept wildcard characters: False
```

### -WhatIf
Shows what would happen if the cmdlet runs.
The cmdlet is not run.

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases: wi

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Confirm
Prompts you for confirmation before running the cmdlet.

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases: cf

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -ProgressAction
{{Fill ProgressAction Description}}

```yaml
Type: ActionPreference
Parameter Sets: (All)
Aliases: proga

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable.
For more information, see about_CommonParameters (http://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

### ModuleManager.ModuleInfo
## NOTES

## RELATED LINKS
