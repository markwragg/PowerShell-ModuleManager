function Get-MMTuiHelp {
    <#
    .SYNOPSIS
        Returns the contents of the terminal UI's help screen: sections of keys and what they do.
    #>
    [CmdletBinding()]
    # Opened from the details view, so its keys come first.
    param([switch]$Detail)

    $list = @{ Title = 'Module list'; Rows = @(
            , @('Up/Down or J/K', 'Move. PgUp, PgDn, Home and End too')
            , @('Space', 'Select a module (a collapsed family: all of it)')
            , @('A', 'Select every module with an update, or in the Multiple versions view, with old versions. Again to clear')
            , @('Enter', "Show the module's versions, paths and dependencies")
            , @('Right / Left', 'Expand or collapse a module family')
            , @('U', 'Update the selected modules, or the current one. Answer o to remove their old versions too')
            , @('X or Delete', 'Uninstall the selected modules and versions, or the current module')
            , @('O', 'Remove old versions, keeping the newest')
            , @('M', 'Move to the other scope, CurrentUser or AllUsers')
            , @('H', "Hold back from updates (y altogether, m within the major version), or release if held")
            , @('Z', 'Undo the last update, going back to the version before it. Answer h to hold it there too')
            , @('N', 'Show release notes, for every version an update brings')
            , @('/', 'Filter by name or description. Start with n: for names only, or d: for descriptions only')
            , @('V', 'Change the view: All, Updates, Multiple versions, Loaded')
            , @('S', 'Change the sort')
            , @('C', 'Show one scope at a time')
            , @('G', 'Group module families, or not')
            , @('R', 'Rescan, and check the repositories again')
            , @('Esc', 'Close the output pane, then clear the selection, then the filter')
            , @('Q', 'Quit')
        )
    }
    $details = @{ Title = 'Details view'; Rows = @(
            , @('Up/Down or J/K', 'Move')
            , @('Space', 'Select a version. Selections are kept, so you can pick versions of several modules')
            , @('X or Delete', 'Uninstall the selected versions, or the current one')
            , @('M', 'Move the selected versions, or the current one, to the other scope')
            , @('U, O, H, Z, N', 'As in the list, for this module')
            , @('P', "Open the module's project page, or its gallery page")
            , @('Esc or Left', 'Back to the list')
        )
    }
    if ($Detail) { $details; $list } else { $list; $details }
    @{ Title = 'Output pane'; Rows = @(
            , @('L', 'Show or hide it')
            , @('[ and ]', 'Scroll back and forward')
        )
    }
    @{ Title = 'Mouse'; Rows = @(
            , @('Click', 'Move to a module, or press a key in the help bar. The [ ] box selects, and a column heading sorts')
            , @('Double-click', "Show a module's details. Right-click goes back")
            , @('Shift and drag', 'Select text in the terminal')
        )
    }
    @{ Title = 'In the list'; Rows = @(
            , @('*', 'The module is loaded in this session')
            , @('[-]', "Some of the module's versions are selected")
            , @('Held', "There's a newer version, but a hold keeps the module from it")
            , @('Newer than repo', 'The installed version is newer than the latest in the repository')
            , @('Unlisted', 'The publisher has withdrawn the module, or the installed version')
            , @('Not in repo', "The repository doesn't have the module, or has a different one of that name")
        )
    }
}
