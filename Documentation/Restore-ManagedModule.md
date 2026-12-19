# Restore-ManagedModule

## SYNOPSIS
Installs the modules in a list saved by Export-ManagedModule that aren't installed.

## SYNTAX

### Path (Default)
```
Restore-ManagedModule [-Path] <String> [-Name <String[]>] [-Exclude <String[]>] [-Scope <String>]
 [-Repository <String>] [-Latest] [-TrustRepository] [-PassThru] [-ProgressAction <ActionPreference>] [-WhatIf]
 [-Confirm] [<CommonParameters>]
```

### InputObject
```
Restore-ManagedModule -InputObject <Object[]> [-Name <String[]>] [-Exclude <String[]>] [-Scope <String>]
 [-Repository <String>] [-Latest] [-TrustRepository] [-PassThru] [-ProgressAction <ActionPreference>] [-WhatIf]
 [-Confirm] [<CommonParameters>]
```

## DESCRIPTION
Reads the list Export-ManagedModule saved (or objects piped from it), and installs each
module version that isn't installed, from the repository it came from, into the scope
it was installed in.
Versions already installed, in any scope, are skipped.

Each module is installed with the package manager that installed it before (PowerShellGet
or PSResourceGet), when that's available here.
Installing for AllUsers needs an elevated
session; use -Scope CurrentUser to install everything for the current user instead.

With -Latest, the newest version of each module is installed instead of the version in
the list (unless it's already installed).

Modules copied in by hand have no repository to install them from, and are skipped with
a warning, as are modules from a repository that isn't registered here (unless
-Repository says where to install them from).

## EXAMPLES

### EXAMPLE 1
```
Restore-ManagedModule -Path modules.json -WhatIf
```

Shows which modules in modules.json would be installed.

### EXAMPLE 2
```
Restore-ManagedModule -Path modules.json -Scope CurrentUser -Latest
```

Installs the newest version of every module in modules.json for the current user.

## PARAMETERS

### -Path
The file Export-ManagedModule saved.

```yaml
Type: String
Parameter Sets: Path
Aliases:

Required: True
Position: 1
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -InputObject
Module versions to install, as Export-ManagedModule outputs them without -Path.
Anything
with Name and Version properties will do, such as the output of Get-ManagedModule on
another computer.

```yaml
Type: Object[]
Parameter Sets: InputObject
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: True (ByValue)
Accept wildcard characters: False
```

### -Name
Only install these modules from the list.
Wildcards are supported.

```yaml
Type: String[]
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: *
Accept pipeline input: False
Accept wildcard characters: True
```

### -Exclude
Leave out modules with these names.
Wildcards are supported.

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
Install everything into this scope, instead of the scope each was installed in.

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
Install everything from this repository, instead of the repository each came from.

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

### -Latest
Install the newest version of each module, rather than the version in the list.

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
Output each module version installed.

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

### ModuleManager.InstalledVersion
## NOTES

## RELATED LINKS
