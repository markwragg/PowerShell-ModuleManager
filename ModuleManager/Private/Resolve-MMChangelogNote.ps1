function Resolve-MMChangelogNote {
    <#
    .SYNOPSIS
        Replaces release notes that are only a link to a change log on GitHub with that version's section of it.

    .DESCRIPTION
        Takes the objects Get-MMUpdateReleaseNote outputs. Many modules publish a link to their
        CHANGELOG.md as every version's release notes, which says nothing about the version. When
        a version's notes are only a link to a markdown file on GitHub (github.com/<owner>/<repo>/
        blob/<branch>/<file>.md, or the same file on raw.githubusercontent.com), the file is read
        (once per link, at most 2 MB) and the version's section of it (the text under a heading
        that names the version, such as "## [1.2.3] - 2026-01-01", "## 1.2.3" or "### v1.2.3", up
        to the next heading at that level or above) replaces the link, and Source says which file
        it's from. A version with no section, or a file that can't be read, keeps its link. Other
        links are left alone. Outputs the objects, with a Source property ($null if unchanged).
    #>
    [OutputType([pscustomobject])]
    param([object[]]$Note)

    $link = [regex]::new('^<?https://(?:github\.com/(?<owner>[\w.-]+)/(?<repo>[\w.-]+)/blob/|raw\.githubusercontent\.com/(?<owner>[\w.-]+)/(?<repo>[\w.-]+)/)(?<path>[^\s?#<>]+\.md)(?:[?#][^\s<>]*)?>?$', 'IgnoreCase')
    $heading = [regex]::new('^(?<level>#{1,6})\s+(?<text>.*)$')
    $versionText = [regex]::new('(?<![\w.])v?(?<v>\d+(?:\.\d+){1,3}(?:-[0-9A-Za-z][0-9A-Za-z.-]*)?)(?![\w.])')
    $files = @{}

    foreach ($n in @($Note)) {
        if (-not $n) { continue }
        $out = $n | Select-Object -Property *, @{ Name = 'Source'; Expression = { $null } }
        $m = $link.Match(([string]$n.ReleaseNotes).Trim())
        if ($m.Success) {
            $raw = "https://raw.githubusercontent.com/$($m.Groups['owner'].Value)/$($m.Groups['repo'].Value)/$($m.Groups['path'].Value)"
            if (-not $files.ContainsKey($raw)) {
                # The file's sections by version: @( @{ Bound; Text } ). $null if it can't be read.
                $files[$raw] = $null
                try {
                    $response = Invoke-WebRequest -Uri $raw -UseBasicParsing -TimeoutSec 30 -MaximumRedirection 2 -ErrorAction Stop
                    $content = [string]$response.Content
                    if ($content.Length -gt 2MB) { throw "$raw is larger than 2 MB." }
                    $sections = [System.Collections.Generic.List[object]]::new()
                    $current = $null
                    foreach ($line in ($content -split '\r?\n')) {
                        $h = $heading.Match($line)
                        if ($h.Success) {
                            $level = $h.Groups['level'].Value.Length
                            if ($current -and $level -le $current.Level) { $current = $null }
                            if (-not $current) {
                                $v = $versionText.Match($h.Groups['text'].Value)
                                $bound = $null
                                if ($v.Success) { $bound = ConvertTo-MMVersionBound $v.Groups['v'].Value }
                                if ($bound) {
                                    $current = @{ Level = $level; Bound = $bound; Lines = [System.Collections.Generic.List[string]]::new() }
                                    $sections.Add($current)
                                }
                                continue
                            }
                        }
                        if ($current) { $current.Lines.Add($line) }
                    }
                    $files[$raw] = @(foreach ($s in $sections) { @{ Bound = $s.Bound; Text = ($s.Lines -join "`n").Trim() } })
                }
                catch { Write-Verbose "Could not read the change log $raw`: $($_.Exception.Message)" }
            }
            $bound = ConvertTo-MMVersionBound ([string]$n.Version)
            $section = $null
            if ($bound -and $files[$raw]) {
                $section = $files[$raw] | Where-Object { (Compare-MMVersion $_.Bound.Version $_.Bound.Prerelease $bound.Version $bound.Prerelease) -eq 0 } | Select-Object -First 1
            }
            if ($section -and $section.Text) {
                $out.ReleaseNotes = $section.Text
                $out.Source = [IO.Path]::GetFileName($m.Groups['path'].Value)
            }
        }
        $out
    }
}
