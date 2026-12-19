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

    if ($Row.Status -eq 'UpdateAvailable' -and $version -and $installed) {
        $State.Log.Clear()
        $State.Log.Add(@{ Text = "Release notes: $($Row.Name) $installed -> $version"; Style = 'Cyan' })
        $State.Log.Add(@{ Text = 'Fetching update release notes...'; Style = 'Dim' })
        $State.LogOpen = $true
        $State.LogScroll = [int]::MaxValue
        Set-MMTuiMessage $State "Fetching update release notes for $($Row.Name)..."

        $iss = [initialsessionstate]::CreateDefault2()
        if (Test-MMIsWindows) {
            try { $iss.ExecutionPolicy = [Microsoft.PowerShell.ExecutionPolicy]::Bypass } catch { Write-Debug $_ }
        }
        $ps = [powershell]::Create($iss)
        [void]$ps.AddScript({
                param($ModulePath, $Arguments)
                $module = Import-Module $ModulePath -PassThru -DisableNameChecking
                # Notes that are only a link to a change log on GitHub are replaced with the version's section of it.
                & $module { param($Arguments) Resolve-MMChangelogNote -Note @(Get-MMUpdateReleaseNote @Arguments) } $Arguments
            }).AddArgument($MyInvocation.MyCommand.Module.Path).AddArgument(@{
                Name = [string]$result.Name; Repository = [string]$result.Repository; FromVersion = $installed; ToVersion = $version
                Prerelease = [bool]($result.PSObject.Properties['Prerelease'] -and $result.Prerelease)
            })
        $State.Notes = @{ PowerShell = $ps; Handle = $ps.BeginInvoke(); Row = $Row; Installed = $installed; Version = $version }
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
    $State.Log.Clear()
    $State.Log.Add(@{ Text = "Release notes: $($Row.Name) $version"; Style = 'Cyan' })
    $State.Log.Add(@{ Text = $notes.Replace("`t", '    '); Style = $null; Markdown = $true })
    $State.LogOpen = $true
    # Scrolled as far back as it goes, to the first line (see Add-MMTuiLogLines).
    $State.LogScroll = [int]::MaxValue
    Set-MMTuiMessage $State "Release notes for $($Row.Name) $version. [ and ] scroll, L hides them."
}
