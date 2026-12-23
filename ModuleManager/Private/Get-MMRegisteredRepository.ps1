function Get-MMRegisteredRepository {
    <#
    .SYNOPSIS
        Returns the names of the registered repositories.

    .DESCRIPTION
        They're listed each time, which takes a few milliseconds, so one registered, changed or removed
        during the session is noticed. For the same reason it forgets the addresses that
        Get-MMRepositoryApi has cached.
    #>
    $script:MMRepositoryApi = @{}
    # Loading PowerShellGet in Windows PowerShell writes dozens of verbose lines, which -Verbose
    # on a ModuleManager command would show.
    $VerbosePreference = 'SilentlyContinue'
    try {
        switch (Get-MMBackend) {
            'PSResourceGet' { Microsoft.PowerShell.PSResourceGet\Get-PSResourceRepository -ErrorAction Stop | ForEach-Object { $_.Name } }
            'PowerShellGet' { PowerShellGet\Get-PSRepository -ErrorAction Stop | ForEach-Object { $_.Name } }
        }
    }
    catch { Write-Verbose "Could not list repositories: $_" }
}
