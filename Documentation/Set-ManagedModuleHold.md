# Set-ManagedModuleHold

## SYNOPSIS
Holds a module back from updates, or keeps it within a range of versions.

## SYNTAX

```
Set-ManagedModuleHold [-Name] <String[]> [[-Version] <String>] [-Reason <String>] [-PassThru]
 [-ProgressAction <ActionPreference>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## DESCRIPTION
A held module isn't updated by Update-ManagedModule, or the terminal UI, beyond the
versions the hold allows.
Get-ManagedModuleUpdate reports it as Held when the
repository's newest version is outside them.

With -Version, the module is still updated within those versions.
For example, holding Az
at 13.* updates it to the newest 13.x version, but not to 14.0.
Without -Version it isn't
updated at all.

Holds are kept for the current user, in $HOME/.modulemanager/settings.json, and apply in
every PowerShell session and edition.
Setting a hold on a name that already has one replaces it.

## EXAMPLES

### EXAMPLE 1
```
Set-ManagedModuleHold Pester -Version 4.* -Reason 'Our tests need Pester 4'
```

Keeps Pester on 4.x: it's updated to the newest 4.x version, but not to 5.0 or later.

### EXAMPLE 2
```
Set-ManagedModuleHold Az.*
```

Stops every Az module being updated.

### EXAMPLE 3
```
Set-ManagedModuleHold PSReadLine -Version 2.3.6
```

Keeps PSReadLine at 2.3.6.

## PARAMETERS

### -Name
The module name to hold.
Wildcards are supported, such as Az.* to hold every Az module;
a hold on a module's exact name wins over one on a pattern.
The module doesn't have to be
installed.

```yaml
Type: String[]
Parameter Sets: (All)
Aliases:

Required: True
Position: 1
Default value: None
Accept pipeline input: True (ByPropertyName)
Accept wildcard characters: True
```

### -Version
The versions the module may be updated to:
  13.*            any 13.x version
  13.2.*          any 13.2.x version
  13.2.0          exactly 13.2.0 (it stays there)
  \[13.0, 14.0)    a NuGet version range
Without -Version, the module isn't updated at all.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: 2
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Reason
A note saying why, shown by Get-ManagedModuleHold and in Update-ManagedModule's verbose
messages.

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

### -PassThru
Output the hold.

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

### ModuleManager.Hold
## NOTES

## RELATED LINKS
