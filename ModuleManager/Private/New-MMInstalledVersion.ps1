function New-MMInstalledVersion {
    <#
    .SYNOPSIS
        Creates a ModuleManager.InstalledVersion object for one installed module version folder.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes only the in-memory state of the terminal UI or an in-memory object, not system state.')]
    param(
        [string]$Name,
        [AllowNull()][version]$FolderVersion,
        [string]$ModuleBase,
        [AllowNull()][string]$ManifestPath,
        [object]$Root,
        [hashtable]$Loaded,
        [bool]$Full = $true
    )

    # Parsed manifest/metadata is cached per folder for the session, so rescans (e.g. after TUI
    # actions) are fast. It's read again when the folder, the manifest or the install record
    # changes: editing a file in place doesn't change its folder's last-write time, and module
    # developers often edit the manifest of a module installed on PSModulePath.
    # (A missing file gives a fixed time rather than an error.)
    $cacheKey = "$(Get-MMPathKey $ModuleBase)|$Full"
    $stamp = "$([IO.Directory]::GetLastWriteTimeUtc($ModuleBase).Ticks)|" +
        "$(if ($ManifestPath) { [IO.File]::GetLastWriteTimeUtc($ManifestPath).Ticks })|" +
        "$([IO.File]::GetLastWriteTimeUtc([IO.Path]::Combine($ModuleBase, 'PSGetModuleInfo.xml')).Ticks)"
    $cached = $script:MMScanCache[$cacheKey]
    if ($cached -and $cached.Stamp -eq $stamp) {
        $manifest = $cached.Manifest
        $meta = $cached.Meta
        $windowsOwned = $cached.WindowsOwned
    }
    else {
        $manifest = @{ ModuleVersion = $null; Prerelease = $null; Description = $null; Author = $null; ProjectUri = $null; Guid = $null; RequiredModules = @(); Dependencies = @() }
        if ($ManifestPath) { $manifest = Read-MMManifest -Path $ManifestPath -Full:$Full }
        $meta = Read-MMInstallMetadata -ModuleBase $ModuleBase
        # Modules Windows installs in the all users folder ship with Windows (see Test-MMWindowsOwned).
        $windowsOwned = $Root.Scope -eq 'AllUsers' -and (Test-MMWindowsOwned -Path $ModuleBase)
        $script:MMScanCache[$cacheKey] = @{ Stamp = $stamp; Manifest = $manifest; Meta = $meta; WindowsOwned = $windowsOwned }
    }
    $scope = $Root.Scope
    if ($windowsOwned) { $scope = 'System' }

    $version = $FolderVersion
    if (-not $version -and $manifest.ModuleVersion) {
        $parsed = $null
        if ([version]::TryParse($manifest.ModuleVersion, [ref]$parsed)) { $version = $parsed }
    }
    if (-not $version) { $version = [version]'0.0' }

    # The package manager's record (with version ranges) is authoritative. Modules copied in by hand
    # fall back to the manifest, which is only read in full for the newest version of each module.
    $dependencies = $meta.Dependencies
    $dependenciesKnown = $null -ne $dependencies -or $Full -or -not $ManifestPath
    if ($null -eq $dependencies) { $dependencies = $manifest.Dependencies }
    $projectUri = $meta.ProjectUri
    if (-not $projectUri) { $projectUri = $manifest.ProjectUri }

    $pre = $manifest.Prerelease
    $display = [string]$version
    if ($pre) { $display = "$display-$pre" }

    [pscustomobject]@{
        PSTypeName      = 'ModuleManager.InstalledVersion'
        Name            = $Name
        Version         = $display
        ModuleVersion   = $version
        Prerelease      = $pre
        Scope           = $scope
        Repository      = $meta.Repository
        InstalledDate   = $meta.InstalledDate
        IsManaged       = $meta.IsManaged
        IsLoaded        = $Loaded.ContainsKey((Get-MMPathKey $ModuleBase))
        ModuleBase      = $ModuleBase
        ModuleRoot      = $Root.Path
        RootOrder       = $Root.Order
        Description     = $manifest.Description
        Author          = $manifest.Author
        # The manifest's GUID, to tell apart different modules of the same name (see Group-MMInstallation).
        Guid            = $(if ($manifest.ContainsKey('Guid')) { $manifest.Guid })
        RequiredModules = $manifest.RequiredModules
        Dependencies    = @($dependencies)
        # False when the dependencies weren't read: for an older version with no install record,
        # whose manifest is only read in part.
        DependenciesKnown = $dependenciesKnown
        ProjectUri      = $projectUri
        SourceLocation  = $meta.SourceLocation
        # The package manager that installed this version (PSResourceGet or PowerShellGet), if known.
        InstalledBy     = $meta.InstalledBy
    }
}
