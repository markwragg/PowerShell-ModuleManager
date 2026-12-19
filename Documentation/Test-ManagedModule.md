# Test-ManagedModule

## SYNOPSIS
Checks installed modules for problems: missing dependencies, broken or leftover folders, and modules OneDrive keeps online only.

## SYNTAX

```
Test-ManagedModule [[-Name] <String[]>] [-Exclude <String[]>] [-Scope <String[]>] [-AllVersions]
 [-IncludeSystem] [-ProgressAction <ActionPreference>] [<CommonParameters>]
```

## DESCRIPTION
Outputs one object per problem found, with its Severity (Error, Warning or Information),
the kind of Issue, the module, and a Message saying what's wrong and what to do.
Outputs
nothing when everything is fine.

Issues:
  MissingDependency      (Error) A module needs another module, or a version of it, that
                         isn't installed, so loading it fails.
Checked for the newest
                         version of each module, or every version with -AllVersions.
  NoManifest             (Error) A version folder has no module manifest, so PowerShell
                         can't load it and Get-ManagedModule doesn't list it: usually
                         what's left of a failed install or uninstall.
  OnlineOnly             (Error) Files of a module in a OneDrive folder are online-only
                         (Files On-Demand), so loading it downloads them, and fails
                         offline.
One issue per module: Version lists the versions.
  OneDrive               (Warning) A module folder on PSModulePath is in OneDrive, which
                         syncs every module to the cloud and can make files online-only.
  Leftover               (Warning) A temporary folder left by a move or uninstall that
                         was stopped part-way (*.mmmove-* or *.mmremove-*).
  EmptyFolder            (Information) A module or version folder with nothing in it.

## EXAMPLES

### EXAMPLE 1
```
Test-ManagedModule
```

Checks every module, and lists the problems found.

### EXAMPLE 2
```
Test-ManagedModule | Where-Object Severity -EQ Error
```

Lists only the problems that stop a module loading.

### EXAMPLE 3
```
Test-ManagedModule Az.* -AllVersions
```

Checks that every installed version of the Az modules has the modules it needs.

## PARAMETERS

### -Name
Only check these modules.
Wildcards are supported.
OneDrive and leftover folders are
checked whatever the names.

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
Only check modules installed in these scopes.
Dependencies are looked for in every scope.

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
Check the dependencies of every installed version, not just the newest of each module.
An old version that needs a version of another module that has since been removed is
reported too.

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

### -IncludeSystem
Also check modules that ship with PowerShell or Windows.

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

### ModuleManager.HealthIssue
## NOTES

## RELATED LINKS
