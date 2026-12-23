function Write-MMJsonFile {
    <#
    .SYNOPSIS
        Saves data as a JSON file, creating its folder if needed.

    .DESCRIPTION
        Written whole and then moved into place, so a failure part-way never leaves half a file.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][object]$Data)
    $folder = [IO.Path]::GetDirectoryName($Path)
    if (-not [IO.Directory]::Exists($folder)) { $null = [IO.Directory]::CreateDirectory($folder) }
    $temporary = "$Path.tmp"
    [IO.File]::WriteAllText($temporary, (ConvertTo-Json -InputObject $Data -Depth 4), [Text.UTF8Encoding]::new($false))
    # [NullString]::Value, as PowerShell passes $null to a string parameter as ''.
    if ([IO.File]::Exists($Path)) { [IO.File]::Replace($temporary, $Path, [NullString]::Value) }
    else { [IO.File]::Move($temporary, $Path) }
}
