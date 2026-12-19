# Get-ManagedModuleUpdate

## SYNOPSIS
Compares the installed version of each module with the latest version in its repository.

## SYNTAX

```
Get-ManagedModuleUpdate [[-Name] <String[]>] [-Exclude <String[]>] [-Scope <String[]>] [-Repository <String>]
 [-IncludePrerelease] [-Outdated] [-NoMajor] [-IgnoreHold] [-Refresh] [-IncludeSystem] [-ThrottleLimit <Int32>]
 [-ProgressAction <ActionPreference>] [<CommonParameters>]
```

## DESCRIPTION
For every installed module, looks up the newest version available in the repository
it was installed from (or PSGallery for modules installed manually) and reports
whether an update is available.

Lookups run in parallel and are cached for 30 minutes, so running this again, or
running Update-ManagedModule afterwards, doesn't query the repository again.
Use
-Refresh to bypass the cache.

Status values:
  UpdateAvailable  A newer version exists in the repository.
UpdateType says whether
                   it's a Major, Minor or Patch update.
  Held             A newer version exists, but a hold (see Set-ManagedModuleHold), or
                   -NoMajor, keeps the module from it.
LatestVersion is that version.
  UpToDate         The newest installed version matches the repository.
  LocalNewer       The installed version is newer than the repository version.
  NotInRepository  The module was not found in the repository.
This includes a
                   repository module of the same name with a different GUID, which
                   is another publisher's module (such as a community module named
                   after one that ships with Windows).
The GUIDs aren't checked for
                   PSResourceGet's lookups, which don't report them.
  Unlisted         The module is in the repository but its publisher has unlisted it
                   (usually because it is deprecated), so it can't be updated.
  VersionUnlisted  The module is listed, but its publisher has unlisted the newest
                   installed version and there's no newer one to update to.
Only
                   checked for NuGet v2 feeds, such as the PowerShell Gallery.
  Error            The repository could not be queried.

A module held at some versions (such as Set-ManagedModuleHold Az -Version 13.*) is
compared with the newest version the hold allows: LatestVersion is that version, and
NewestVersion the newest of all.

Each result has the latest version's release notes (ReleaseNotes), when the repository
has them.
Pipe the results to Get-ManagedModuleReleaseNote for the notes of every version
an update brings.

## EXAMPLES

### EXAMPLE 1
```
Get-ManagedModuleUpdate -Outdated
```

Lists only the installed modules that have a newer version available in their repository.

### EXAMPLE 2
```
Get-ManagedModuleUpdate Pester, PSReadLine
```

Compares the installed versions of Pester and PSReadLine with the latest available.

### EXAMPLE 3
```
Get-ManagedModuleUpdate -Outdated | Update-ManagedModule -WhatIf
```

Shows which updates would be installed, without installing anything.

### EXAMPLE 4
```
Get-ManagedModuleUpdate -Outdated | Where-Object UpdateType -EQ Major
```

Lists the modules with a new major version, which may have breaking changes.

### EXAMPLE 5
```
(Get-ManagedModuleUpdate Pester).ReleaseNotes
```

Shows the release notes of the latest version of Pester.

### EXAMPLE 6
```
Get-ManagedModuleUpdate -Outdated | Get-ManagedModuleReleaseNote
```

Gets the release notes of every version each available update brings, not only the latest.

## PARAMETERS

### -Name
One or more module names.
Wildcards are supported.
Accepts pipeline input from
Get-ManagedModule.
A name (not a wildcard pattern) that isn't installed is an error.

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

### -Repository
Query this repository for every module instead of the one each was installed from.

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
Consider prerelease versions when finding the latest version.
Modules whose newest
installed version is a prerelease always consider prereleases.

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

### -Outdated
Only return modules with an update available.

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
Leave out major version updates (such as 2.x to 3.0), which by convention are where
breaking changes go: a module whose newest version is a new major version is compared
with the newest version of the major version installed instead.
If there's none newer
than the installed version, its status is Held.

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
Leave out holds (see Set-ManagedModuleHold): compare every module with its newest version.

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
Ignore cached results and query the repository again.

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

### -ThrottleLimit
The maximum number of concurrent repository queries.
Queries made with PowerShellGet's own commands (for a repository that isn't a NuGet v2 feed, or a feed that can't be reached) still run one at a time.

```yaml
Type: Int32
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: 16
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

### ModuleManager.ModuleUpdate
## NOTES

## RELATED LINKS
