function Show-MMTuiReleaseNotes {
    <#
    .SYNOPSIS
        Shows the release notes of a module's update in the terminal UI's output pane (N).

    .DESCRIPTION
        With an update available, the notes of every version it brings, from the one after the
        installed version to the update, newest first. They're fetched from the repository in the
        background (see Receive-MMTuiReleaseNotes), which can take a second; the pane says so
        meanwhile. Otherwise, or if they can't be fetched, the notes of the latest version, as the
        repository check found them. They replace the pane's last output, and open scrolled to the
        top; [ and ] scroll them, and L or Esc hides them.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only the in-memory state of the terminal UI.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Release notes is a single thing.')]
    param([hashtable]$State, [object]$Row)
    if (-not $Row) { return }
    # The output pane shows an action's output while it runs.
    if (Test-MMTuiBusy $State -AllowLookup) { return }
    $result = $Row.Result
    if (-not $result) {
        if ($State.Job) { Set-MMTuiMessage $State 'Still checking repositories - try again in a moment.' 'Yellow' }
        else { Set-MMTuiMessage $State "No repository details for $($Row.Name): press R to check repositories." 'Yellow' }
        return
    }
    Stop-MMTuiReleaseNotes $State
    $version = [string]$result.Version
    $installed = [string]$Row.Info.Version

    # Runs $Script (given ModuleManager and $Arguments) in the background, after saying what it's
    # fetching in the output pane (see Receive-MMTuiReleaseNotes for the rest of $Job).
    $modulePath = $MyInvocation.MyCommand.Module.Path
    $start = {
        param([string]$Title, [string]$Fetching, [scriptblock]$Script, [hashtable]$Arguments, [hashtable]$Job)
        $State.Log.Clear()
        $State.Log.Add(@{ Text = $Title; Style = 'Cyan' })
        $State.Log.Add(@{ Text = "$Fetching..."; Style = 'Dim' })
        $State.LogOpen = $true
        $State.LogScroll = [int]::MaxValue
        Set-MMTuiMessage $State "$Fetching for $($Row.Name)..."
        $iss = [initialsessionstate]::CreateDefault2()
        if (Test-MMIsWindows) {
            try { $iss.ExecutionPolicy = [Microsoft.PowerShell.ExecutionPolicy]::Bypass } catch { Write-Debug $_ }
        }
        $ps = [powershell]::Create($iss)
        [void]$ps.AddScript({
                param($ModulePath, $Script, $Arguments)
                $module = Import-Module $ModulePath -PassThru -DisableNameChecking
                & $module ([scriptblock]::Create($Script)) $Arguments
            }).AddArgument($modulePath).AddArgument([string]$Script).AddArgument($Arguments)
        $Job.PowerShell = $ps
        $Job.Handle = $ps.BeginInvoke()
        $Job.Row = $Row
        $Job.Title = $Title
        $State.Notes = $Job
    }

    if ($Row.Status -eq 'UpdateAvailable' -and $version -and $installed) {
        # Notes that are only a link to a change log on GitHub are replaced with the version's section of it.
        & $start "Release notes: $($Row.Name) $installed -> $version" 'Fetching update release notes' {
            param($Arguments) Resolve-MMChangelogNote -Note @(Get-MMUpdateReleaseNote @Arguments)
        } @{
            Name = [string]$result.Name; Repository = [string]$result.Repository; FromVersion = $installed; ToVersion = $version
            Prerelease = [bool]($result.PSObject.Properties['Prerelease'] -and $result.Prerelease)
        } @{ Installed = $installed; Version = $version }
        return
    }

    $notes = $null
    if ($result.PSObject.Properties['ReleaseNotes']) { $notes = [string]$result.ReleaseNotes }
    if (-not $notes) {
        $what = $Row.Name
        if ($version) { $what = "$what $version" }
        Set-MMTuiMessage $State "$what has no release notes in $($result.Repository)." 'Yellow'
        return
    }
    # Only a link to a change log on GitHub: that version's section of it, read in the background.
    if ($script:MMChangelogLink.IsMatch($notes.Trim())) {
        $published = $null
        if ($result.PSObject.Properties['PublishedDate'] -and $result.PublishedDate -is [datetime]) { $published = $result.PublishedDate }
        & $start "Release notes: $($Row.Name) $version" 'Fetching release notes from the change log' {
            param($Arguments) Resolve-MMChangelogNote -Note @([pscustomobject]$Arguments)
        } @{ Version = $version; Published = $published; ReleaseNotes = $notes } @{ Single = $true; Version = $version }
        return
    }
    $State.Log.Clear()
    $State.Log.Add(@{ Text = "Release notes: $($Row.Name) $version"; Style = 'Cyan' })
    $State.Log.Add(@{ Text = $notes.Replace("`t", '    '); Style = $null; Markdown = $true })
    $State.LogOpen = $true
    # Scrolled as far back as it goes, to the first line (see Add-MMTuiLogLines).
    $State.LogScroll = [int]::MaxValue
    Set-MMTuiMessage $State "Release notes for $($Row.Name) $version. [ and ] scroll, L hides them."
}
