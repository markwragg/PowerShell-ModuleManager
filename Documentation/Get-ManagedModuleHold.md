# Get-ManagedModuleHold

## SYNOPSIS
Lists the modules held back from updates.

## SYNTAX

```
Get-ManagedModuleHold [[-Name] <String[]>] [-ProgressAction <ActionPreference>] [<CommonParameters>]
```

## DESCRIPTION
Lists the holds Set-ManagedModuleHold saved: each module name (or pattern), the versions it
may be updated to (none when Version is empty), and why.

## EXAMPLES

### EXAMPLE 1
```
Get-ManagedModuleHold
```

Lists every hold.

### EXAMPLE 2
```
Get-ManagedModuleHold | Remove-ManagedModuleHold
```

Removes every hold.

## PARAMETERS

### -Name
Only list holds whose name matches these.
Wildcards are supported.
A hold on a pattern,
such as Az.*, is listed for a name it covers, such as Az.Accounts.

```yaml
Type: String[]
Parameter Sets: (All)
Aliases:

Required: False
Position: 1
Default value: *
Accept pipeline input: True (ByPropertyName, ByValue)
Accept wildcard characters: True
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
