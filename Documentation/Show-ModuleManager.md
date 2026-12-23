# Show-ModuleManager

## SYNOPSIS
Opens an interactive terminal UI for browsing, updating and uninstalling modules.

## SYNTAX

### Local (Default)
```
Show-ModuleManager [[-Name] <String[]>] [-Exclude <String[]>] [-Scope <String[]>] [-IncludeSystem]
 [-IncludePrerelease] [-Repository <String>] [-NoUpdateCheck] [-NoMouse] [-NoGroup] [-View <String>]
 [-Sort <String>] [-Descending] [-ThrottleLimit <Int32>] [-ProgressAction <ActionPreference>] [-WhatIf]
 [-Confirm] [<CommonParameters>]
```

### ComputerName
```
Show-ModuleManager [[-Name] <String[]>] [-Exclude <String[]>] [-Scope <String[]>] [-IncludeSystem]
 [-IncludePrerelease] [-Repository <String>] [-NoUpdateCheck] [-NoMouse] [-NoGroup] [-View <String>]
 [-Sort <String>] [-Descending] [-ThrottleLimit <Int32>] -ComputerName <String> [-Credential <PSCredential>]
 [-ConfigurationName <String>] [-ProgressAction <ActionPreference>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

### Session
```
Show-ModuleManager [[-Name] <String[]>] [-Exclude <String[]>] [-Scope <String[]>] [-IncludeSystem]
 [-IncludePrerelease] [-Repository <String>] [-NoUpdateCheck] [-NoMouse] [-NoGroup] [-View <String>]
 [-Sort <String>] [-Descending] [-ThrottleLimit <Int32>] -Session <PSSession>
 [-ProgressAction <ActionPreference>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

### Edition
```
Show-ModuleManager [[-Name] <String[]>] [-Exclude <String[]>] [-Scope <String[]>] [-IncludeSystem]
 [-IncludePrerelease] [-Repository <String>] [-NoUpdateCheck] [-NoMouse] [-NoGroup] [-View <String>]
 [-Sort <String>] [-Descending] [-ThrottleLimit <Int32>] -Edition <String> [-ProgressAction <ActionPreference>]
 [-WhatIf] [-Confirm] [<CommonParameters>]
```

## DESCRIPTION
Shows every installed module with its installed version, the latest version in its
repository, how many versions are installed and where.
The update check runs in the
background, so you can use the list straight away.

Press ?
(or F1) for a list of the keys.
The help bar shows the ones that fit.

Keys (module list):
  Up/Down, PgUp/PgDn, Home/End   Move
  Space                          Select / deselect module (a collapsed family: all of it)
  A                              Select every module in view with an update (press again to
                                 clear).
In the Multiple versions view: every module with
                                 old versions, so V to that view, A, O removes them all
  Right                          Expand a module family, or show versions and paths
  Left                           Collapse the module family
  Enter                          Show installed versions and paths
  U                              Update selected modules (or the current one).
Answer o
                                 to also remove their old versions
  X or Delete                   Uninstall everything selected: modules (all versions) and
                                 versions selected in the details view
  O                              Remove old versions, keeping the newest
  M                              Move selected modules (or the current one) to the other
                                 scope: CurrentUser or AllUsers
  H                              Hold selected modules (or the current one) back from
                                 updates, or release them if they're all held
  L                            Show or hide the output pane
  \[ and \]                        Scroll the output pane back and forward
  /                              Filter by name or description.
Start the filter with n:
                                 to match only names, or d: only descriptions
  V                              Cycle view: All, Updates, Multiple versions, Loaded
  S                              Cycle sort: Name, Status, Versions, Scope (an expanded
                                 family's members are sorted under it)
  C                              Cycle scope: All, AllUsers, CurrentUser, System, Other
                                 (skipping scopes with no modules).
Shows the modules
                                 with a version in that scope
  G                              Turn grouping of module families on or off
  R                              Rescan and re-check repositories
  Esc                            Close the output pane, then clear selection, then filter
  Q                              Quit (Ctrl+C while an operation is running stops it)

Keys (details view):
  Space                          Select / deselect a version (selections are kept when you
                                 go back, so you can pick versions of several modules)
  X or Delete                    Uninstall the selected versions, of every module (or the
                                 current one)
  O                              Remove all but the newest version
  U                              Update this module (o also removes its old versions)
  H                              Hold this module back from updates, or release it
  P                             Open the module's project page (or its PowerShell
                                 Gallery page) in the browser
  Esc, Left or Backspace         Back to the list

The details view shows each version's size, and the module's project and gallery pages
(click one to open it).
Under the versions is what the version under the cursor depends on
(with the installed version that satisfies each dependency) and which installed modules
depend on it and accept that version.
Only the modules in the list are looked at, so a
dependency outside it (such as a system module, without -IncludeSystem) shows as not found.

Modules and versions their publisher has unlisted (withdrawn, often because they're deprecated)
are flagged.
A module unlisted from its repository shows Unlisted in the list and a warning in
the details view.
Unlisted installed versions are marked in the details view, with a warning
when the cursor is on one, and a module whose newest installed version is unlisted (with no
newer version to update to) shows Version unlisted.
Versions are checked in NuGet v2 feeds,
such as the PowerShell Gallery; other repositories can only report a whole module unlisted.

Mouse: click a module to move to it, and double-click it (or click Enter in the help bar) for
its versions and paths; right-click goes back.
Click the \[ \] box to select it, a family's arrow
to expand or collapse the family, and a column header (Name, #, Scope, Status) to sort by it,
or view:, sort: or scope: in the title bar to cycle them.
Click a key in the help bar to press it, and
y or N to answer a confirmation.
The wheel scrolls the list, the details and the output pane;
right-click, or L hide in its header, hides the pane.
While modman has the mouse, select text
in the terminal with Shift held down.
-NoMouse leaves the mouse to the terminal.

Text pasted into the terminal is ignored (except into the filter), so a paste can't run
keys as commands.
Some terminals paste on right-click instead of passing it on, such as
VS Code's on Windows: set terminal.integrated.rightClickBehavior to "default" (a menu)
or "nothing" in VS Code's settings to stop that.

When you update, the confirmation offers y (update) or o (update, then remove the old
versions of the modules that were updated, and of dependencies installed with them,
keeping the newest), so you don't need to press O afterwards.
As with O, old versions that
other installed modules depend on are kept, and so are loaded ones.

When you hold modules, the confirmation offers y (no updates at all) or m (still update
within the major version installed).
These are the holds Set-ManagedModuleHold sets, where
you can also give other versions and a reason, so they apply to Update-ManagedModule too.
A
module held by a pattern, such as Az.*, is released by removing that hold, for every module
it covers; the confirmation says how many.

Modules marked with * are loaded in the current session.
When you uninstall or remove old
versions and some of them are loaded, the confirmation offers y (leave the loaded versions
installed) or f (unload them from the session first, so they're removed too).
Modules that
use .NET assemblies, ModuleManager itself and the package manager can't be unloaded safely,
so they're skipped with the reason; remove them from a new session.

On Windows, actions that need administrator rights (moving modules, and updating,
uninstalling or removing old versions of modules installed for all users) run as
administrator when this session isn't: the confirmation says so, Windows asks for
permission, and the action runs in a hidden elevated PowerShell process while the UI stays
as it is.
Choosing No at the Windows prompt changes nothing.

With -WhatIf, nothing is changed: WHATIF shows in the title bar, and updates, uninstalls,
moves and removing old versions run as usual but only say, in the output pane, what they
would change (holds say so on the status line).
Confirmations still ask first, and nothing runs as administrator.

The terminal UI always asks before changing anything, so -Confirm (or -Confirm:$false) has
no effect, and warns that it doesn't.
To update or uninstall without prompts, use
Update-ManagedModule or Uninstall-ManagedModule with -Confirm:$false.

With -Verbose, operations write their verbose messages to the output pane as they run (for
example, which dependencies an update installed, or why old versions were kept).

If the update check fails because PowerShellGet needs the NuGet package provider (Windows
PowerShell's built-in PowerShellGet 1.0 does), you're offered to install it for the current
user, after which the check runs again.

Updates, uninstalls and removing old versions run in the background, with their progress
and output in a pane at the bottom of the screen, so the list stays on screen and you can
keep browsing.
Only one operation runs at a time.
When it finishes the list is rescanned
and the output stays in the pane until you close it (Esc or L).
Nothing can answer a
prompt while an operation runs, so you're asked beforehand: for example, updating from
an untrusted repository says so in the confirmation.

Module families: a module that depends on two or more installed modules named after it
(Az and the Az.* modules, or Microsoft.Graph and Microsoft.Graph.*) is shown as one
collapsed row, with the number of family members and how many have updates.
U, X, O
and Space on a collapsed family act on the whole family; expand it to act on one member.
G, or -NoGroup, lists every module separately.
A view or filter shows the matching members under their family.

## EXAMPLES

### EXAMPLE 1
```
Show-ModuleManager
```

Opens the terminal UI listing all installed modules, and checks for updates in the background.

### EXAMPLE 2
```
modman -Name Az.*
```

Opens the terminal UI (via its alias) showing only the Az modules.

### EXAMPLE 3
```
Get-ManagedModuleUpdate -Outdated | modman
```

Opens the terminal UI showing only the modules that have updates.

### EXAMPLE 4
```
modman -ComputerName Server01
```

Manages the modules installed on Server01, from this console.

### EXAMPLE 5
```
modman -ComputerName Server01 -ConfigurationName PowerShell.7 -Credential (Get-Credential)
```

Manages the PowerShell 7 modules on Server01, connecting as another user.

### EXAMPLE 6
```
$s = New-PSSession -HostName linux01 -UserName admin
Show-ModuleManager -Session $s
```

Manages the modules on linux01, connecting over SSH.

### EXAMPLE 7
```
modman -View Updates -Sort Scope
```

Opens the terminal UI showing only the modules with updates (once the update check has
found them), sorted by scope.

### EXAMPLE 8
```
modman -View MultipleVersions -Sort Reclaimable -Descending
```

Opens the terminal UI on the modules with more than one version, those whose old versions
take up the most space first.

### EXAMPLE 9
```
modman -WhatIf
```

Opens the terminal UI in WhatIf mode, to see what updates and uninstalls would do without
changing anything.

### EXAMPLE 10
```
modman -Edition Desktop
```

From PowerShell 7, manages the modules Windows PowerShell 5.1 uses on this computer.

## PARAMETERS

### -Name
Only show modules matching these names.
Wildcards are supported.
Accepts pipeline input:
names, or objects with a Name property, such as the output of Get-ManagedModuleUpdate,
Get-ManagedModule or Get-Module.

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
Wildcards are supported: modman -Exclude Az.* shows
every module but the Az ones.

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
Only show modules in these scopes.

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

### -IncludePrerelease
Consider prerelease versions when checking for updates.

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

### -Repository
Check this repository instead of the one each module was installed from.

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

### -NoUpdateCheck
Don't check repositories when the UI opens.
Press R to check later.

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

### -NoMouse
Don't use the mouse: leave it to the terminal, for selecting and copying text as usual.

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

### -NoGroup
Open the UI with module families ungrouped, listing every module separately.
Press G to
group them.
-Ungroup also works.

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases: Ungroup

Required: False
Position: Named
Default value: False
Accept pipeline input: False
Accept wildcard characters: False
```

### -View
The view the UI opens in: All (the default), Updates, MultipleVersions or Loaded.
Press V
to change it.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: All
Accept pipeline input: False
Accept wildcard characters: False
```

### -Sort
The order the UI opens in: Name (the default), Status, Versions, Scope or Reclaimable,
ascending unless -Descending is used.
Press S to change it, or click a column's header (click
it again to reverse it).
Reclaimable (the space removing old versions would free) only
applies in the Multiple versions view, when the screen is at least 100 characters wide;
otherwise the list is by name, until you go back to that view or widen the screen.

Ascending is A to Z, fewest versions or least space first, and most urgent status first
(updates available, then failed lookups, then unlisted modules, and so on).

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: Name
Accept pipeline input: False
Accept wildcard characters: False
```

### -Descending
Opens the UI sorted in descending order (see -Sort), as if the sorted column's header had
been clicked again.
For example, -Sort Reclaimable -Descending shows the modules whose old
versions take the most space first.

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

### -ComputerName
Manage the modules on this computer instead, over PowerShell remoting.
The UI runs here;
scanning, repository checks, updates and uninstalls run on that computer, as the user you
connect as.
ModuleManager doesn't need to be installed there: it's sent for the session.

```yaml
Type: String
Parameter Sets: ComputerName
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Credential
The credentials to connect to -ComputerName with.

```yaml
Type: PSCredential
Parameter Sets: ComputerName
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -ConfigurationName
The session configuration (endpoint) to connect to on -ComputerName.
By default that's
Microsoft.PowerShell, which is Windows PowerShell; use PowerShell.7 (registered by running
Enable-PSRemoting in PowerShell 7) to manage the PowerShell 7 modules there.

```yaml
Type: String
Parameter Sets: ComputerName
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Session
Manage the modules on the computer this PSSession is connected to (any transport, such as
WinRM or SSH).
The session itself is left as it is: ModuleManager opens its own connection
using the same connection details, and closes it when you quit.

```yaml
Type: PSSession
Parameter Sets: Session
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Edition
Manage the modules of the other PowerShell edition on this computer: Desktop for Windows
PowerShell 5.1 (from PowerShell 7), or Core for PowerShell 7 (from Windows PowerShell).
The
editions install modules into different folders and use their own package manager defaults,
so scanning, repository checks, updates and uninstalls run in a hidden process of that
edition, which closes when you quit.
Windows only.
Naming the edition this is runs it here,
as without -Edition.

```yaml
Type: String
Parameter Sets: Edition
Aliases:

Required: True
Position: Named
Default value: None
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

## NOTES

## RELATED LINKS
