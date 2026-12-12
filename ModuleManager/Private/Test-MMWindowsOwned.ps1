function Test-MMWindowsOwned {
    <#
    .SYNOPSIS
        Returns $true if a folder belongs to Windows (its owner is TrustedInstaller).

    .DESCRIPTION
        Windows installs some modules in the all users module folder, such as Pester 3.4.0,
        PowerShellGet 1.0.0.1 and PackageManagement 1.0.0.1 in
        C:\Program Files\WindowsPowerShell\Modules. Their folders are owned by TrustedInstaller,
        and administrators can only read the files in them, so they can't be removed, even as
        administrator. They're treated as shipping with Windows (scope System), like modules in
        the Windows folder. Always $false on other platforms, or if the owner can't be read.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([string]$Path)
    if (-not $script:MMIsWindows -or -not $Path) { return $false }
    try {
        if ($null -eq $script:MMTrustedInstallerSid) {
            # Service SIDs are worked out from the service name, so this is the same on every machine.
            $script:MMTrustedInstallerSid = ([Security.Principal.NTAccount]'NT SERVICE\TrustedInstaller').Translate([Security.Principal.SecurityIdentifier])
        }
        $dir = [IO.DirectoryInfo]::new($Path)
        $sections = [System.Security.AccessControl.AccessControlSections]::Owner
        if ($PSVersionTable.PSEdition -eq 'Desktop') { $acl = $dir.GetAccessControl($sections) }
        else { $acl = [IO.FileSystemAclExtensions]::GetAccessControl($dir, $sections) }
        $acl.GetOwner([Security.Principal.SecurityIdentifier]) -eq $script:MMTrustedInstallerSid
    }
    catch {
        Write-Debug "Could not read the owner of $Path`: $_"
        $false
    }
}
