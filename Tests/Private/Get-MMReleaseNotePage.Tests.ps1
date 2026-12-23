BeforeAll {
    . (Join-Path $PSScriptRoot '..\TestHelpers.ps1')
    Initialize-MMTestEnvironment

    # A small NuGet v2 feed on this computer: every module has version 1.1.0, but MMBroken is an error.
    $tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
    $tcp.Start(); $port = $tcp.LocalEndpoint.Port; $tcp.Stop()
    $script:Feed = "http://localhost:$port"
    $script:Listener = [Net.HttpListener]::new()
    $script:Listener.Prefixes.Add("$script:Feed/")
    $script:Listener.Start()
    $script:Server = [powershell]::Create()
    [void]$script:Server.AddScript({
            param($Listener)
            while ($Listener.IsListening) {
                try { $context = $Listener.GetContext() } catch { break }
                $response = $context.Response
                $id = [regex]::Match([uri]::UnescapeDataString($context.Request.RawUrl), "id='([^']+)'").Groups[1].Value
                if ($id -eq 'MMBroken') { $response.StatusCode = 500 }
                else {
                    $xml = '<feed xmlns="http://www.w3.org/2005/Atom" xmlns:d="http://schemas.microsoft.com/ado/2007/08/dataservices" xmlns:m="http://schemas.microsoft.com/ado/2007/08/dataservices/metadata">' +
                    "<entry><m:properties><d:Version>1.1.0</d:Version><d:Published>2026-01-01T00:00:00</d:Published><d:ReleaseNotes>Notes of $id</d:ReleaseNotes></m:properties></entry></feed>"
                    $bytes = [Text.Encoding]::UTF8.GetBytes($xml)
                    $response.ContentType = 'application/atom+xml'
                    $response.OutputStream.Write($bytes, 0, $bytes.Length)
                }
                $response.Close()
            }
        }).AddArgument($script:Listener)
    $null = $script:Server.BeginInvoke()
}

AfterAll {
    $script:Listener.Close()
    $script:Server.Dispose()
    Clear-MMTestEnvironment
}

Describe 'Get-MMReleaseNotePage' {

    It 'Fetches each module, in a form Get-MMUpdateReleaseNote reads without asking again, and leaves out failures' {
        InModuleScope ModuleManager -Parameters @{ Feed = $script:Feed } {
            Mock Get-MMRepositoryApi { if ($Name -eq 'Feed') { $Feed } }
            $pages = Get-MMReleaseNotePage -Module @(foreach ($n in 'MMOne', 'MMTwo', 'MMBroken') { @{ Name = $n; Repository = 'Feed' } }; @{ Name = 'MMOne'; Repository = 'NotAFeed' })
            $pages.Keys | Sort-Object | Should -Be @('feed|mmone', 'feed|mmtwo')

            Mock Invoke-RestMethod { throw 'Not expected' }
            $note = Get-MMUpdateReleaseNote -Name 'MMTwo' -Repository 'Feed' -FromVersion '1.0.0' -ToVersion '1.1.0' -FirstPage $pages['feed|mmtwo']
            $note.Version | Should -Be '1.1.0'
            $note.ReleaseNotes | Should -Be 'Notes of MMTwo'
        }
    }

    It 'Leaves a single module to Get-MMUpdateReleaseNote' {
        InModuleScope ModuleManager {
            Mock Get-MMRepositoryApi { 'http://localhost:1' }
            (Get-MMReleaseNotePage -Module @(@{ Name = 'MMOne'; Repository = 'Feed' })).Count | Should -Be 0
        }
    }
}
