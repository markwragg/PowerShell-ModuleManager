# Get-ManagedModuleReleaseNote

## SYNOPSIS
Gets the release notes of every version an update brings, from the one after the installed version to the latest.

## SYNTAX

```
Get-ManagedModuleReleaseNote [-Name] <String[]> [-Exclude <String[]>] [-FromVersion <String>]
 [-ToVersion <String>] [-Repository <String>] [-IncludePrerelease] [-IgnoreHold] [-NoChangelog] [-Refresh]
 [-IncludeSystem] [-ProgressAction <ActionPreference>] [<CommonParameters>]
```

## DESCRIPTION
For each module, outputs one object per version newer than the installed version and no
newer than the latest version in its repository, newest first, with the version's
publish date and release notes.
Use it to read what changed in every version an update
brings, not only the latest.
A module with no update (up to date, or newer than the
repository) gets the latest version's release notes.

The installed and latest versions come from Get-ManagedModuleUpdate, so holds (see
Set-ManagedModuleHold) are taken into account as they are there: a module held within a
version range gets the notes up to the newest version the hold allows (or the newest of
all with -IgnoreHold), and a module a hold keeps from every newer version gets the notes
up to the newest version.
Pipe Get-ManagedModuleUpdate to this command to use its
results, or give -FromVersion and -ToVersion for other versions.
With both, and
-Repository, the module doesn't need to be installed.

Many modules publish a link to their change log on GitHub (such as CHANGELOG.md) as every
version's release notes.
Such a link is replaced with the version's section of the change
log, and Source says which file it's from.
Use -NoChangelog to keep the links.

The release notes are fetched from the repository when you run this, which takes a
second or two per module, and aren't cached.

## EXAMPLES

### EXAMPLE 1
```
Get-ManagedModuleReleaseNote Pester
```

Gets the release notes of every version of Pester after the installed version, up to the latest.

### EXAMPLE 2
```
Get-ManagedModuleUpdate -Outdated | Get-ManagedModuleReleaseNote
```

Gets the release notes of every update available.

### EXAMPLE 3
```
Get-ManagedModuleReleaseNote Pester -FromVersion 5.0.0 -ToVersion 5.7.1 -Repository PSGallery
```

Gets the release notes of Pester 5.0.1 to 5.7.1 from the PowerShell Gallery, whether or not Pester is installed.

### EXAMPLE 4
```
Get-ManagedModuleReleaseNote Az.Accounts | Format-List Version, Published, ReleaseNotes
```

Shows each version's notes in full.

## PARAMETERS

### -Name
One or more module names.
Wildcards are supported.
Accepts pipeline input from
Get-ManagedModuleUpdate and Get-ManagedModule.
A name (not a wildcard pattern) that isn't
installed is an error, unless -FromVersion, -ToVersion and -Repository are all given.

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

### -FromVersion
Get the release notes of the versions after this one, instead of after the installed
version.
Takes the InstalledVersion property of Get-ManagedModuleUpdate's results from
the pipeline.

```yaml
Type: String
Parameter Sets: (All)
Aliases: InstalledVersion

Required: False
Position: Named
Default value: None
Accept pipeline input: True (ByPropertyName)
Accept wildcard characters: False
```

### -ToVersion
Get the release notes of the versions up to and including this one, instead of up to the
latest version.
Takes the LatestVersion property of Get-ManagedModuleUpdate's results
from the pipeline.

```yaml
Type: String
Parameter Sets: (All)
Aliases: LatestVersion

Required: False
Position: Named
Default value: None
Accept pipeline input: True (ByPropertyName)
Accept wildcard characters: False
```

### -Repository
Get the release notes from this repository instead of the one each module was installed from.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: True (ByPropertyName)
Accept wildcard characters: False
```

### -IncludePrerelease
Include prerelease versions.
Modules whose installed version, or -ToVersion, is a
prerelease always include them.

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
Leave out holds (see Set-ManagedModuleHold) when finding the latest version, so a module
held within a version range gets the notes up to its newest version.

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

### -NoChangelog
Keep release notes that are only a link to a change log on GitHub as they are, rather
than reading the version's section of the change log.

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

### -Refresh
Check the repository for the latest version again, instead of using a result cached by
Get-ManagedModuleUpdate in the last 30 minutes.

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
Include modules that ship with PowerShell or Windows.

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

### ModuleManager.ReleaseNote
## NOTES

## RELATED LINKS
