# Remove-ManagedModuleHold

## SYNOPSIS
Removes holds, so the modules are updated as usual again.

## SYNTAX

```
Remove-ManagedModuleHold [-Name] <String[]> [-ProgressAction <ActionPreference>] [-WhatIf] [-Confirm]
 [<CommonParameters>]
```

## DESCRIPTION
Removes holds set with Set-ManagedModuleHold from the settings file.
A hold is removed by
the name it was set for: a hold set on a pattern (such as Az.*) is removed by that pattern,
not by the name of a module it covers.
A name with no hold is an error, unless it has
wildcards.

## EXAMPLES

### EXAMPLE 1
```
Remove-ManagedModuleHold Pester
```

Pester is updated to its newest version again.

### EXAMPLE 2
```
Get-ManagedModuleHold Az* | Remove-ManagedModuleHold
```

Removes the holds on Az modules.

## PARAMETERS

### -Name
The held names to remove, as Get-ManagedModuleHold lists them.
Wildcards are supported:
Remove-ManagedModuleHold * removes every hold.
Accepts pipeline input from
Get-ManagedModuleHold.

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

## NOTES

## RELATED LINKS
