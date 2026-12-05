# relay.ps1 - FALLBACK ONLY. Needed only if Chrome cannot fetch ntfy.sh directly
# from viewer.html (see BUILD.md, CORS section). Serves viewer.html at
# http://localhost:8077/ and proxies /poll to ntfy.sh server-side, which has no
# CORS restrictions. viewer.html detects it is served from localhost and
# automatically polls /poll instead of ntfy.sh.
#
# Usage (PowerShell, in this folder):  .\relay.ps1
# Then open http://localhost:8077/ in Chrome. Stop with Ctrl+C.

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$topic      = 'anko-qr-0mf27w7mh0tx8gn0'
$pollUrl    = "https://ntfy.sh/$topic/json?poll=1"
$viewerPath = Join-Path $PSScriptRoot 'viewer.html'

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add('http://localhost:8077/')
$listener.Start()
Write-Host 'QR Display relay running. Open http://localhost:8077/ in Chrome (Ctrl+C to stop).'

function Send-Bytes($ctx, [byte[]]$bytes, $contentType) {
    $ctx.Response.ContentType = $contentType
    $ctx.Response.ContentLength64 = $bytes.Length
    $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $ctx.Response.OutputStream.Close()
}

try {
    while ($listener.IsListening) {
        $ctx = $listener.GetContext()
        try {
            $path = $ctx.Request.Url.AbsolutePath
            if ($path -eq '/poll') {
                $body = (Invoke-WebRequest -UseBasicParsing -Uri $pollUrl -TimeoutSec 10).Content
                if ($null -eq $body) { $body = '' }
                Send-Bytes $ctx ([System.Text.Encoding]::UTF8.GetBytes($body)) 'application/json; charset=utf-8'
            } elseif ($path -eq '/' -or $path -eq '/viewer.html') {
                $html = [System.IO.File]::ReadAllText($viewerPath, [System.Text.Encoding]::UTF8)
                Send-Bytes $ctx ([System.Text.Encoding]::UTF8.GetBytes($html)) 'text/html; charset=utf-8'
            } else {
                $ctx.Response.StatusCode = 404
                Send-Bytes $ctx ([System.Text.Encoding]::UTF8.GetBytes('not found')) 'text/plain'
            }
        } catch {
            try { $ctx.Response.StatusCode = 502; $ctx.Response.OutputStream.Close() } catch {}
        }
    }
} finally {
    $listener.Stop()
}
