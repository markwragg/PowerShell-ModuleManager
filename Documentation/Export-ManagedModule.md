# Export-ManagedModule

## SYNOPSIS
Saves a list of the installed modules, to install the same ones elsewhere with Restore-ManagedModule.

## SYNTAX

```
Export-ManagedModule [[-Path] <String>] [-Name <String[]>] [-Exclude <String[]>] [-Scope <String[]>]
 [-AllVersions] [-PassThru] [-ProgressAction <ActionPreference>] [<CommonParameters>]
```

## DESCRIPTION
Lists each installed module's name, version, repository, scope and the package manager
that installed it, and saves the list as JSON in -Path.
Restore-ManagedModule reads the
file and installs whatever isn't installed, such as on a new computer or after reinstalling
Windows.

By default only the newest version of each module is listed; -AllVersions lists every
version.
Modules that ship with PowerShell or Windows are never listed.
Modules copied
in by hand are listed with no repository, and Restore-ManagedModule skips them with a
warning, as there's nowhere to install them from.

Without -Path, the list is output instead, and can be piped to Restore-ManagedModule (for
example, from another computer with Invoke-Command).

## EXAMPLES

### EXAMPLE 1
```
Export-ManagedModule -Path modules.json
```

Saves the newest version of every module to modules.json.
On another computer,
Restore-ManagedModule -Path modules.json installs them.

### EXAMPLE 2
```
Export-ManagedModule -Scope CurrentUser -Exclude Az* -Path modules.json
```

Saves the modules installed for the current user, other than Az.

### EXAMPLE 3
```
Invoke-Command -ComputerName Server1 { Export-ManagedModule } | Restore-ManagedModule -WhatIf
```

Shows which of Server1's modules aren't installed here.

## PARAMETERS

### -Path
The file to save the list in.
An existing file is replaced.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: 1
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Name
Only list these modules.
Wildcards are supported.

```yaml
Type: String[]
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: *
Accept pipeline input: True (ByPropertyName, ByValue)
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
Only list modules installed in these scopes.

```yaml
Type: String[]
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -AllVersions
List every installed version, not just the newest of each module.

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
With -Path, output the list too.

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

### ModuleManager.ExportedModule
## NOTES

## RELATED LINKS
