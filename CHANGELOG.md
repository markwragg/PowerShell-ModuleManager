# Change Log

## !Deploy 1.4.0

* [feature] `Undo-ManagedModuleUpdate` goes back to the version a module had before its last update, installing it again if it was removed, and removes the newer one. `-Hold` also holds it back from updates.
* [feature] In the terminal UI, Z undoes the last update of the selected modules.

## [1.3.0] - 2026-12-23

* [feature] In the terminal UI, H holds the selected modules back from updates, altogether or within their major version, or releases them if they're held. An up-to-date module that's held now shows as "Up to date, held".
* [feature] In the terminal UI, ? lists every key. The help bar now leaves out the less common keys when they don't all fit, rather than cutting it short.
* [feature] Tab completes installed module names, versions, holds and repositories.

## [1.2.2] - 2026-12-23

* [fix] Repositories registered, changed or removed during a session are now noticed, without reloading the module.
* [fix] `RequiredModules` is read correctly when it's a list without `@()` or a single hashtable, and entries that are commented out are ignored.
* [fix] In the terminal UI, modules in a family inside another family (such as `Foo.Bar.*` under `Foo`) were missing when grouped. They're now listed under the outer one.
* [fix] `beta10` is now newer than `beta9` everywhere. Update checks and version ranges had them the other way round.

## [1.2.1] - 2026-12-23

* [feature] `Get-ManagedModuleReleaseNote` fetches several modules' release notes at once, which is about twice as fast for many modules.
* [fix] Piping nothing to `Update-ManagedModule` or `Uninstall-ManagedModule -OldVersions` acted on every module. They now do nothing.
* [fix] `Get-ManagedModuleUpdate -NoMajor | Update-ManagedModule` installed new major versions. It now installs the versions listed.
* [fix] `Uninstall-ManagedModule` could remove a dependency of a module it then couldn't remove, because that was loaded or needed administrator rights.
* [fix] `Set-ManagedModuleHold` and `Remove-ManagedModuleHold` lost existing holds when the settings file couldn't be read. They now stop with an error, and one bad hold no longer stops the others applying.
* [fix] Typing `[` in the terminal UI's filter closed it with an error.

## [1.2.0] - 2026-12-19

* [feature] `Get-ManagedModuleReleaseNote` gets the release notes of every version an update brings, newest first, as the terminal UI's N key shows them. Pipe `Get-ManagedModuleUpdate -Outdated` to it, or give `-FromVersion` and `-ToVersion`. Notes that are only a link to a change log on GitHub are replaced with that version's section of it.
* [fix] In the terminal UI, pressing N for an update that includes a version with no release notes (such as PSParquet 0.2.16) failed with "You cannot call a method on a null-valued expression" and showed only the latest version's notes.

## [1.1.2] - 2026-12-19

* [fix] Updating a module that PowerShellGet installed failed with an error that it is not digitally signed when the newest PowerShellGet on the computer is a PowerShellGet 3 beta, as its `Install-Module` refuses modules that aren't signed. PowerShellGet 3 installs with PSResourceGet, so `Update-ManagedModule` (and the terminal UI) now installs with PSResourceGet itself, without that check, as `Update-PSResource` does.

## [1.1.1] - 2026-12-19

* [feature] The terminal UI's Status column says what kind of update is available, **Major update**, **Minor update** or **Patch update**, rather than **Update available**, with major updates (and their version in the Latest column) in bold magenta, as they're the kind most likely to break scripts. **Unlisted** and **Version unlisted**, which were magenta too, are now orange.
* [fix] Sorting by status in modman puts major updates first, then minor, then patch, and keeps rows with the same status together: **Held** and **Up to date**, and **Unlisted** and **Version unlisted**, were mixed together.

## [1.1.0] - 2026-12-19

* [feature] `Set-ManagedModuleHold` holds a module back from updates, altogether or within a version range, with an optional reason: `Set-ManagedModuleHold Pester -Version 5.* -Reason 'Our tests need Pester 5'` keeps Pester at the newest 5.x. Names can be wildcard patterns (`Az.*`). `Get-ManagedModuleUpdate` reports a module that a hold keeps from a newer version as `Held`, with the hold in its `Hold` and `HoldReason` properties and the newest version in `NewestVersion`, and `Update-ManagedModule` skips it (or updates it within its range); `-IgnoreHold` updates it anyway. The terminal UI shows it as **Held**, and says what the hold is in its details view. `Get-ManagedModuleHold` lists the holds and `Remove-ManagedModuleHold` lifts them. Holds are kept in `$HOME/.modulemanager/settings.json`.
* [feature] `Get-ManagedModuleUpdate` has an `UpdateType` property (and a **Type** column) that says whether an update is `Major`, `Minor` or `Patch`. `Update-ManagedModule -NoMajor` (and `Get-ManagedModuleUpdate -NoMajor`) updates each module to the newest version of the major version installed, such as Az 13.2.0 to the newest 13.x rather than 14.0.0; a module with only a new major version is reported as `Held`. In the terminal UI, a major update shows as **Major update**, in yellow.
* [feature] `Test-ManagedModule` checks installed modules for problems, and outputs one object per problem with its severity and what to do: a dependency that isn't installed, or not in a version that will do (with `-AllVersions`, for every installed version); a version folder with no module manifest, which PowerShell can't load (usually left by a failed install); a folder left by a move or uninstall that was stopped part-way; an empty module or version folder; and a module folder in OneDrive, with the modules whose files are online-only (Files On-Demand), which load slowly or fail offline.
* [feature] `Export-ManagedModule` saves a list of the installed modules (the newest version of each, or every version with `-AllVersions`), with the repository and scope each was installed from and to, to a JSON file. `Restore-ManagedModule` installs the modules from such a list that aren't installed, at the same versions, or the newest with `-Latest`, from the same repository (or `-Repository`) and with the same package manager. Use it to set up a new computer, or the other PowerShell edition, with the same modules. Modules copied in by hand are listed with a warning, as there's nowhere to install them from. Supports `-WhatIf`, and takes the list from the pipeline too, such as from `Get-ManagedModule`.
* [feature] `Get-ManagedModule`, `Get-ManagedModuleLocation`, `Get-ManagedModuleUpdate`, `Update-ManagedModule`, `Uninstall-ManagedModule`, `Move-ManagedModule` and `Show-ModuleManager` have an `-Exclude` parameter, which takes names and wildcard patterns, such as `Update-ManagedModule * -Exclude Az.*` or `modman -Exclude Az.*`.
* [feature] Press N in the terminal UI to read a module's release notes in the output pane, from the list or the details view. With an update available, they're the notes of every version the update brings, from the one after the installed version to the latest, newest first, each under its version and date, so changes in the versions in between aren't missed. Consecutive versions with the same notes are shown once. When a version's notes are only a link to a change log on GitHub (`CHANGELOG.md`, say), as many modules' are, that version's section of the change log is shown instead, under a heading that says where it's from. This applies with no update too, to the latest version's notes. They're fetched when you press N, which takes a second or two. With no update, they're the latest version's notes. They're wrapped at spaces, with `code` shown in cyan and **bold** text and headings in bold, without the markdown markers. `Get-ManagedModuleUpdate` has them in its `ReleaseNotes` property.
* [fix] The terminal UI wrote text from module publishers, such as module names and descriptions, to the terminal as it is, so escape sequences in it could change colours, move the cursor, set the window title or add disguised links. Escape sequences and control characters are now removed from everything it shows.
* [fix] `Get-ManagedModule`, `Get-ManagedModuleLocation`, `Get-ManagedModuleUpdate` and `Update-ManagedModule` said nothing when given a name that isn't installed, so a mistyped `Update-ManagedModule Pestr` did nothing without saying why. A name (not a wildcard pattern) that matches no installed module is now an error, which says when the module is installed for a scope that `-Scope` leaves out, or ships with PowerShell or Windows (use `-IncludeSystem`).
* [fix] `Uninstall-ManagedModule` (and `Update-ManagedModule -RemoveOldVersions`, and the terminal UI) could leave a broken module behind when a version was in use, such as a binary module loaded in another PowerShell session: it deleted every file it could, manifest included, and stopped at the locked DLL, leaving a folder that no longer showed up as a module. A version that's in use is now left untouched, with an error that says so.
* [fix] A dependency declared with a wildcard maximum, such as `MaximumVersion = '2.*'` in a module's `RequiredModules`, matched no version at all, so `Uninstall-ManagedModule` (including `-OldVersions`) didn't protect the versions that module needs, and could remove them. `'2.*'` now means any 2.x version, as it does to PowerShell.

## [1.0.1] - 2026-12-17

* [fix] `Update-ManagedModule -RemoveOldVersions -WhatIf` said which modules it would update, but not which old versions it would then remove. It now says both, with each version's size and a summary such as `What if: Removing 12 versions would free 1.25 GB.`, as `Uninstall-ManagedModule -OldVersions -WhatIf` does. The versions it lists are those a real update would remove, including the version installed now, and leave out old versions that other installed modules (or the new versions) depend on. Dependencies that the updates would install aren't known until they're installed, so their old versions aren't listed.

## [1.0.0] - 2026-12-12

* [feature] The first stable release. Command names, parameters and output properties won't change in a way that breaks scripts before 2.0.
* [feature] **Breaking change:** the `Get-ModuleInventory`, `Get-ModuleLocation` and `Get-ModuleUpdate` aliases are removed. Use `Get-ManagedModule`, `Get-ManagedModuleLocation` and `Get-ManagedModuleUpdate`. `Get-ModuleUpdate` is also a command in another PowerShell Gallery module, which the alias hid. `modman` stays.
* [feature] In the terminal UI, clicking a column's heading sorts by it in ascending order, and clicking it again reverses it. An arrow (▲ or ▼) next to the heading, and after `sort:` in the title bar, shows the direction. Ascending is A to Z, fewest versions or least reclaimable space first, and most urgent status first. S moves to the next sort, ascending. `Show-ModuleManager -Descending` opens the UI sorted the other way, such as `modman -View MultipleVersions -Sort Reclaimable -Descending` for the modules whose old versions take the most space first. Versions and Reclaimable used to sort most first, and couldn't be reversed.
* [fix] In the terminal UI, sorting by Reclaimable is remembered when its column is hidden, by leaving the Multiple versions view or narrowing the window below 100 columns. The list shows by name meanwhile, and is sorted by Reclaimable again, the same way round, when the column comes back. It used to switch to sorting by name for good.
* [fix] Modules that Windows installs in the all users module folder, such as `Pester` 3.4.0, `PowerShellGet` 1.0.0.1 and `PackageManagement` 1.0.0.1 in `C:\Program Files\WindowsPowerShell\Modules`, are treated as shipping with Windows (scope `System`), so they're hidden unless you use `-IncludeSystem` or `-Scope System`, and never removed. They used to be removable old versions, so `Uninstall-ManagedModule -OldVersions` (and O in the terminal UI) failed on them every time: they belong to TrustedInstaller, and even administrators can't delete their files. They're recognised by their folder's owner.
* [fix] With `-WhatIf`, `Uninstall-ManagedModule`, `Move-ManagedModule` and `Update-ManagedModule` say what they would do to a module installed for all users, and that it needs administrator, rather than failing when PowerShell isn't running as administrator.
* [fix] Listing modules is faster: grouping about 900 installed versions into modules took about a second, and now takes about a third of that, on every `Get-ManagedModule`, `Get-ManagedModuleUpdate` and terminal UI refresh.
* [fix] `Uninstall-ManagedModule -OldVersions` (and `Update-ManagedModule -RemoveOldVersions`, and O in the terminal UI) no longer removes copies of the newest version installed in another scope. With `Pester` 5.7.1 installed for both the current user and all users, the all users copy used to be removed as an "old version"; copies of the same version now count as one version, so both are kept, and `-Keep 2` keeps every copy of the two newest versions. `Get-ManagedModule -IncludeSize` (`ReclaimableMB`) and the terminal UI's Reclaimable column count the same versions.
* [fix] Loading the module from source names the file in the error when one of its function files fails to load.
* [fix] `Uninstall-ManagedModule` and `Move-ManagedModule` find piped versions (such as from `Get-ManagedModuleLocation Az.*`) much faster: 150 piped versions with 600 installed took about 3 seconds to match up, and now take a few milliseconds.
* [fix] `Get-ManagedModule`, `Get-ManagedModuleUpdate` and the terminal UI see a module's manifest or install record (`PSGetModuleInfo.xml`) edited in place, such as a module you're developing on `PSModulePath`. They used to show what the manifest said when it was first read in the session, until something else in its folder changed.
* [fix] Repository lookups are made again, rather than taken from the 30-minute cache, when a module's installed versions have changed since it was looked up, as whether the module or an installed version is **Unlisted** can depend on which versions are installed.

## [0.13.2] - 2026-11-25

* [fix] `Uninstall-ManagedModule` and `Move-ManagedModule` give an error, and leave the name alone, when a module name (not a wildcard pattern) matches versions of more than one module that they would remove or move, such as a `TLS` module copied in by hand and the PowerShell Gallery's `TLS`. They used to act on every module of that name. The error lists the modules the name could mean, for example `'TLS' matches 2 different modules with that name: TLS 1.0.5 (CurrentUser, from PSGallery) and TLS 2.0.0 (AllUsers, copied in by hand).`; use `-Scope` or `-Version` to choose, or pipe the versions from `Get-ManagedModule TLS -AllVersions`. Versions that ship with Windows don't count, as they're never removed or moved, so with only Windows' `TLS` and the gallery's installed, `Uninstall-ManagedModule TLS` removes the gallery's as before. `Uninstall-ManagedModule -OldVersions` isn't affected, as it already works out each module's old versions separately.

## [0.13.1] - 2026-11-25

* [fix] `Get-ModuleUpdate` and the terminal UI check that the repository's module is the same module as the installed one, by comparing their GUIDs, before comparing versions. A module that ships with Windows, such as `RemoteDesktop` or `TLS`, used to show as newer than the repository (or as having an update) when the PowerShell Gallery has an unrelated community module of the same name. It's now reported as `NotInRepository` (**Not in repo** in the terminal UI), so `Update-ManagedModule` doesn't try to update it. The reason is in the result's `Error` property, in `Update-ManagedModule -Verbose`, and in the terminal UI's details view: `The TLS module in PSGallery is a different module with the same name (its GUID doesn't match).` Modules installed from the repository aren't checked, as some publishers (Az's, for one) change a module's GUID between versions. The check is made for the PowerShell Gallery and other NuGet v2 feeds and with PowerShellGet; PSResourceGet's lookups don't report the GUID, so they compare versions as before.
* [fix] Different modules with the same name are listed separately, by `Get-ManagedModule`, `Get-ModuleUpdate` and the terminal UI, and each is compared with the repository on its own. For example, with the `TLS` module that ships with Windows and the community `TLS` module from the PowerShell Gallery both installed, there are two `TLS` modules: the gallery's, which can be updated as usual, and Windows', which is **Not in repo**. They used to be one module, so `Uninstall-ManagedModule -OldVersions` (and O in the terminal UI) removed the gallery's `TLS`, as an old version of Windows' 2.0.0.0. Modules are told apart by their GUIDs, except for versions installed from a repository, which are one module whatever their GUIDs. Each module has a `Key` property, which is unique where `Name` may not be. Commands that take a module name, such as `Uninstall-ManagedModule TLS`, still act on every module of that name.

## [0.13.0] - 2026-11-24

* [feature] `Uninstall-ManagedModule` shows how much disk space it frees. Each version's size is in its confirmation prompt and `-WhatIf` line (`MMThing 1.0.0, 14.1 MB (path)`), and it ends with a summary such as `Removed 12 versions, freeing 1.25 GB.`, or with `-WhatIf`, `What if: Removing 12 versions would free 1.25 GB.` That makes `Uninstall-ManagedModule -OldVersions -WhatIf` a quick way to see how much space old versions take up. The summary is an information message, so `-InformationAction SilentlyContinue` hides it. With `-PassThru`, each removed version has its size in a `SizeMB` property. The same summary shows in the terminal UI's output pane after removing old versions (O) or uninstalling (X), and after `Update-ManagedModule -RemoveOldVersions`.
* [feature] `Get-ManagedModule -IncludeSize` adds each module's size on disk (`SizeMB`, all its versions) and how much removing its old versions would free (`ReclaimableMB`), shown as columns in the table. Reclaimable space counts the same versions `Uninstall-ManagedModule -OldVersions` would remove, so it leaves out versions loaded in the session and old versions that other installed modules depend on. For example, `Get-ManagedModule -MultipleVersions -IncludeSize | Sort-Object ReclaimableMB -Descending` shows where old versions take up the most space. With `-AllVersions`, it adds each version's size.
* [feature] The terminal UI's **Multiple versions** view has a **Reclaimable** column, when the screen is at least 100 characters wide: how much space removing each module's old versions (O) would free, counting the same versions O removes. A collapsed family shows its total. It's worked out in the background, so the UI stays responsive, and shows `...` for the second or two that takes with many modules installed. Click the Reclaimable heading, or press S, to sort by it, most first; S only offers it in that view, and `modman -View MultipleVersions -Sort Reclaimable` opens it that way.
* [feature] In the terminal UI, the help bar says `G ungroup` when module families are grouped and `G group` when they aren't, so it says what pressing G will do.

## [0.12.0] - 2026-11-24

* [feature] `Show-ModuleManager` (`modman`) has `-View` and `-Sort` parameters, which open the terminal UI with that view (`All`, `Updates`, `MultipleVersions` or `Loaded`) and sort (`Name`, `Status`, `Versions` or `Scope`) already set, as if you'd pressed V or S. For example, `modman -View Updates -Sort Scope`. `-NoGroup` (or `-Ungroup`) opens it with module families ungrouped, as if you'd pressed G.
* [feature] In the terminal UI, the filter (/) matches only module names when it starts with `n:`, or only descriptions with `d:`. Without a prefix it still matches either, so a short filter such as `ps` can list modules whose descriptions contain it.
* [feature] The terminal UI's title bar shows a scope (`scope: All` to start with). Press C, or click it, to show only the modules with a version in AllUsers, CurrentUser, System or Other, skipping scopes with no modules. It works with the view and the filter: for example, the Updates view with `scope: CurrentUser` lists the updates that don't need administrator rights.
* [fix] In the terminal UI, the members of an expanded module family (such as the `Az.*` modules under `Az`) are sorted by the current sort, under their family. They used to stay in name order whatever the sort was.

## [0.11.0] - 2026-11-23

* [feature] `Show-ModuleManager` (`modman`) has a `-WhatIf` switch, which opens the terminal UI in WhatIf mode: **WHATIF** shows in the title bar and in each confirmation, and updates, uninstalls, moves and removing old versions run as usual but only say what they would change, as "What if:" lines in the output pane. Nothing runs as administrator, and loaded modules aren't unloaded. `-Confirm` (which comes with `-WhatIf`) has no effect, as the terminal UI always asks before changing anything, and it warns if you use it.
* [feature] `Show-ModuleManager -Verbose` shows the verbose messages of updates, uninstalls and moves in the output pane as they run (for example, which dependencies an update installed, or why old versions were kept).
* [fix] When the terminal UI updates several modules, each module's "Updated" line shows in the output pane as soon as it's updated, instead of all of them at the end. `Update-ManagedModule -PassThru` now outputs each module as soon as it's updated (with any dependencies installed with it), except with `-RemoveOldVersions`, where the output still comes at the end so it shows the versions left after the removal.

## [0.10.2] - 2026-11-23

* [fix] A module version's install date (`InstalledDate`, and the Installed column in the terminal UI's details view) is now when that version was installed. For modules updated with `Update-Module`, it used to show when the first version of the module was installed, as PowerShellGet copies that date into each new version's record (it records when the new version was installed as `UpdatedDate`, which is now used when it's later).

## [0.10.1] - 2026-11-23

* [fix] The terminal UI ignores text pasted into the terminal, which it used to take as key presses, one command per character: a clipboard holding "xy" would uninstall the module under the cursor. That's easy to do by accident, as some terminals paste on right-click, such as VS Code's on Windows (set `terminal.integrated.rightClickBehavior` to `default` or `nothing` to stop it). Keys that arrive together are taken as pasted when they're different and include a character (holding a key down, or arrow keys queuing up during a redraw, still work), and a confirmation only takes a key that arrives on its own. Text pasted into the filter is kept, without Enter or Esc.

## [0.10.0] - 2026-11-21

* [feature] **Breaking:** the commands are renamed so they all use the `ManagedModule` noun. The old `Get-` names still work, as aliases, but `Uninstall-OldModuleVersion` is removed, so update any scripts that use it:
  * `Get-ModuleInventory` → `Get-ManagedModule` (alias kept)
  * `Get-ModuleUpdate` → `Get-ManagedModuleUpdate` (alias kept)
  * `Get-ModuleLocation` → `Get-ManagedModuleLocation` (alias kept)
  * `Uninstall-OldModuleVersion` → `Uninstall-ManagedModule -OldVersions` (with `-Keep` as before), for example `Uninstall-ManagedModule Az.* -OldVersions -WhatIf`

  `Uninstall-ManagedModule` also has a `-PassThru` switch, which outputs the versions it removed.
* [feature] `Show-ModuleManager` (`modman`) takes module names from the pipeline: names, or objects with a `Name` property, such as the output of `Get-ManagedModuleUpdate`, `Get-ManagedModule` or `Get-Module`. For example, `Get-ManagedModuleUpdate -Outdated | modman` opens the terminal UI on just the modules with updates. When nothing is piped (nothing is outdated, say), it warns instead of opening on every module.

## [0.9.0] - 2026-11-21

* [feature] In the terminal UI, A in the **Multiple versions** view selects every module in view that has old versions (the help bar shows `A select old`), so V to that view, A, then O removes the old versions of them all, keeping the newest. In the other views, A still selects the modules with updates.

## [0.8.0] - 2026-11-21

* [feature] The terminal UI warns about modules and versions their publisher has unlisted. For an unlisted module, the details view shows the PowerShell Gallery's warning: "The owner has unlisted this package. This could mean that the module is deprecated or shouldn't be used anymore." The repository check now also finds which installed versions have been unlisted (in NuGet v2 feeds such as the PowerShell Gallery, with one extra request per batch of modules). The details view marks them, with a warning when the cursor is on one, and a module whose newest installed version is unlisted shows **Version unlisted** when there's no newer version to update to (before, it showed as up to date, or as newer than the repository). `Get-ModuleUpdate` reports this as the new `VersionUnlisted` status.

* [fix] The terminal UI no longer flickers while the update check runs (as when it first lists the modules). It used to repaint the whole screen several times a second, for the spinner and each batch of repository results; now it redraws only the lines that changed, and in terminals that support synchronized output (such as Windows Terminal) each frame appears all at once. The repository check's web requests also no longer draw progress bars over the screen.
* [fix] The terminal UI responds faster with many modules: drawing the screen takes about a third of the time it did, and moving the cursor or selecting no longer re-sorts the list.

## [0.7.0] - 2026-11-21

* [feature] In the terminal UI, updating and removing old versions is one step. When you press U, the confirmation offers **o** as well as **y**: it updates the modules, then removes their old versions (and those of any dependencies installed with them), keeping the newest, so you no longer need to press O afterwards. A module whose update failed keeps its old versions, and as with O, old versions that other installed modules depend on are kept, as are loaded ones. When removing an old version installed for all users needs administrator rights but the update doesn't, the confirmation says that **o** runs as administrator. From the command line, `Update-ManagedModule -RemoveOldVersions` already does this in one step.
* [fix] `Update-ManagedModule` (and U in the terminal UI) installed updates with PSResourceGet whenever it was available, so a module installed with `Install-Module` was no longer recognised by PowerShellGet afterwards: `Update-Module` said it "was not installed by using Install-Module", and `Get-InstalledModule` didn't list it. Each module is now updated with the package manager that installed it, when that's available (modules with no install record still use PSResourceGet when available, otherwise PowerShellGet). You're warned when a module has to be updated with the other package manager: when the one that installed it isn't available in the session, or for a prerelease of a module installed by PowerShellGet 1.x (as shipped with Windows PowerShell), which can't install prereleases, so PSResourceGet installs it instead. Before updating, the terminal UI now asks about a repository that either package manager doesn't trust, as each keeps its own trust setting. `Get-ModuleInventory` installations have a new `InstalledBy` property.

## [0.6.0] - 2026-11-21

* [feature] The terminal UI's details view shows more about a module. Each version's size is shown, with the total for the module (worked out when you open the details, which takes a few milliseconds per version). The module's project page and its PowerShell Gallery page are shown under its description: click one, or press P, to open it in the browser. In terminals that support hyperlinks (such as Windows Terminal and the VS Code terminal), they're also links. Below the versions, a panel shows what the version under the cursor depends on, with the installed version that satisfies each dependency (or "not found"), and which installed modules need it. `Get-ModuleInventory` objects have a new `ProjectUri` property.

## [0.5.1] - 2026-11-20

* [feature] In the terminal UI, the output pane can be used with the mouse: right-click hides it (anywhere in the list, or over the pane in the details view), as does clicking `L hide` (or `L/Esc hide`) in its header, and clicking `[` or `]` there scrolls it.

## [0.5.0] - 2026-11-20

* [feature] The terminal UI can be used with the mouse. Click a module to move to it, and double-click it for its details (right-click to go back). Click its `[ ]` box to select it, a family's arrow to expand or collapse it, a column header to sort by that column, and `view:` or `sort:` in the title bar to cycle them. Click a key in the help bar to press it, and y or N to answer a confirmation. The wheel scrolls the list, the details view and the output pane. On Windows it uses the console's own mouse input; elsewhere it needs a terminal that reports the mouse in xterm's SGR format, as most do. Hold Shift to select text in the terminal while modman has the mouse, or use `Show-ModuleManager -NoMouse` to leave it to the terminal.
* [feature] Update checks are several times faster. The PowerShell Gallery, and other NuGet v2 feeds, are now queried directly over their API, 30 modules per request, instead of with `Find-PSResource` or `Find-Module` for each module: about 230 modules take about 2 s, against about 9 s with PSResourceGet and minutes with PowerShellGet. Other repositories, and feeds that can't be reached or that need credentials, are still queried with the package manager.

## [0.4.1] - 2026-11-20

* [fix] With PowerShellGet (such as Windows PowerShell's built-in PowerShellGet 1.0), most update checks failed at random with "A parameter cannot be found that matches parameter name 'Provider'" (or 'MessageResolver'), as the PackageManagement module it uses breaks when used by several lookups at once. PowerShellGet lookups now run one at a time; installing Microsoft.PowerShell.PSResourceGet keeps them parallel and faster.

## [0.4.0] - 2026-11-20

* [feature] On Windows, the terminal UI no longer needs to be started as administrator to change modules installed for all users. Moving modules (M), and updating, uninstalling or removing old versions of `AllUsers` modules, run as administrator when the session isn't: the confirmation says so, Windows asks for permission, and the action runs in a hidden elevated PowerShell process, with its output and progress in the output pane as usual. Choosing No at the Windows prompt changes nothing.
* [feature] The terminal UI says it's scanning installed modules while it starts, instead of showing a blank screen, which could take a few seconds with many modules.
* [fix] Moving a module installed by PowerShellGet left its install record pointing at the old folder, with the warning "Access to the path ... PSGetModuleInfo.xml is denied", as PowerShellGet makes that file hidden and Windows won't overwrite hidden files. Its location is now updated, and the file stays hidden.

## [0.3.1] - 2026-11-19

* [fix] On Windows, `Move-ManagedModule` (and M in the terminal UI) keeps each module with its edition's modules. Before, a module in `Program Files\WindowsPowerShell\Modules`, which both Windows PowerShell and PowerShell 7 use, moved to `CurrentUser` from PowerShell 7 went to `Documents\PowerShell\Modules`, where Windows PowerShell doesn't look. It now goes to `Documents\WindowsPowerShell\Modules`, with a warning when the session doesn't look there (PowerShell 7 only does by default when it's started from Windows PowerShell).
* [fix] In the terminal UI on another computer (`-ComputerName`, `-Session`) or the other edition (`-Edition`), stopping the repository check or an operation could leave the connection unable to run anything else, or freeze the UI. This happened when the stop came before the command had started on the other end (for example, pressing R straight after starting), as the stop was lost and the command carried on there. Stops now wait for the command to start, and give up after a time limit; if the connection is still busy afterwards, the terminal UI reconnects, and says so.

## [0.3.0] - 2026-11-19

* [feature] `Move-ManagedModule` moves modules, or specific versions, between the `CurrentUser` and `AllUsers` scopes, for example `Move-ManagedModule Pester -Destination AllUsers`. Each version is copied (so it takes the destination folder's permissions) and the original removed only once the copy is complete; the install record is updated so PowerShellGet and PSResourceGet still recognise it. It needs an elevated session, and warns when moving to `CurrentUser` a version that a module installed for all users depends on.
* [feature] In the terminal UI, M moves the selected modules and versions (or the current one) to the other scope.
* [feature] The terminal UI's title bar shows the share of modules on their latest version (for example `32% latest`) once the repository check is done, when the window is wide enough.

## [0.2.1] - 2026-11-19

* [feature] Modules whose publisher has unlisted them from the repository (usually because they're deprecated, such as `Az.DeploymentManager`) are reported as `Unlisted` instead of `NotInRepository`, by `Get-ModuleUpdate` and in the terminal UI.

## [0.2.0] - 2026-11-19

* [feature] The terminal UI can manage the modules on another computer: `modman -ComputerName Server01` (with optional `-Credential` and `-ConfigurationName`) or `modman -Session $session` (any transport, such as SSH). The UI runs locally and everything else runs remotely; ModuleManager is sent for the session, so it doesn't need to be installed there.
* [feature] On Windows, the terminal UI can manage the other PowerShell edition's modules: `modman -Edition Desktop` from PowerShell 7 manages Windows PowerShell 5.1's modules, and `modman -Edition Core` from Windows PowerShell manages PowerShell 7's. It uses that edition's module paths and package manager, in a hidden process of that edition, without needing remoting set up.
* [feature] When the update check fails because PowerShellGet needs the NuGet package provider, the terminal UI offers to install it for the current user (no administrator rights needed) and checks again.
* [fix] Update checks and updates failed with Windows PowerShell's built-in PowerShellGet 1.0 ("A parameter cannot be found that matches parameter name 'AllowPrerelease'"), as it doesn't have the -AllowPrerelease and -AllowClobber parameters ModuleManager passed.
* [fix] Every update check failed, with no reason given, where only Windows PowerShell's built-in PowerShellGet 1.0 is available and the NuGet provider isn't installed (it asks to install the provider, which nothing can answer). The check now says how to fix it, and the terminal UI shows why lookups failed when the check finishes.

## [0.1.2] - 2026-11-19

* [feature] The terminal UI can uninstall loaded modules: when some of the versions being uninstalled or removed are loaded, the confirmation offers f to unload them from the session first. Modules that use .NET assemblies, ModuleManager itself and the package manager are skipped with the reason, as they can't be unloaded safely.
* [feature] Versions selected in the terminal UI's details view stay selected when you go back to the list, so you can select versions of several modules and uninstall them together with X. The title bar shows how many are selected, and the list marks modules with selected versions `[-]`.
* [feature] The terminal UI's help bar says when U, X and O will act on the selection ("update selected", "uninstall selected", "remove old from selected").
* [fix] Dependencies were missed when several share the same version range (as in the `Az` rollup, where about half were missed). This left many `Az.*` modules outside the `Az` family in the terminal UI, and could let `Uninstall-OldModuleVersion` and `Uninstall-ManagedModule` remove a version that a rollup still pins.

## [0.1.1] - 2026-11-18

* [fix] The terminal UI showed several "Failed" lines for one failed update.
* [fix] The checkbox and version ran together in the terminal UI's details view.

## [0.1.0] - 2026-11-18

* [feature] Initial version: `Get-ModuleInventory`, `Get-ModuleUpdate`, `Get-ModuleLocation`, `Update-ManagedModule`, `Uninstall-ManagedModule`, `Uninstall-OldModuleVersion` and the `Show-ModuleManager` terminal UI (alias `modman`).
* [feature] `Update-ManagedModule` shows a progress bar while installing, and the terminal UI shows one result line per module instead of the package manager's verbose output.
* [feature] Dependency awareness, for module families such as Az:
  * Dependencies and their version ranges are read from `PSGetModuleInfo.xml` (PSResourceGet and PowerShellGet formats), falling back to the manifest's `RequiredModules` and versioned `ModuleList` entries. They're shown as `Dependencies` on inventory objects.
  * `Uninstall-ManagedModule` blocks removing any version another installed module needs (for example an `Az.*` version that an `Az` rollup pins), not just the last version of a module listed in `RequiredModules`. `Uninstall-OldModuleVersion` keeps such versions and warns.
  * `Update-ManagedModule` installs dependencies first, skips modules an earlier update already installed as a dependency (reported through `UpdatedAsDependencyOf` with `-PassThru`), warns up front when a loaded module is too old for the new versions, and runs `-RemoveOldVersions` once at the end.
  * `Get-ModuleUpdate` returns the latest version's dependencies as `LatestDependencies`.
  * The terminal UI groups module families (for example `Az` and its `Az.*` modules) into one collapsible row. Actions on a collapsed family apply to all of it, and G turns grouping off.
* [feature] The terminal UI runs updates, uninstalls and old-version removal in the background, showing progress and output in a pane at the bottom of the screen instead of leaving the UI. L shows or hides the pane and `[` `]` scroll it.
* [fix] `-WhatIf` showed spurious "What if: Retrieve the value for property" messages.
