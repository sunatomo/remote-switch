# pc-agent v2 - Switch-eyes-only server (anko)
# Serves ONLY the HDMI capture device ("USB Video") frames over HTTP on
# 127.0.0.1:9878. It does NOT capture the PC desktop and has NO mouse,
# keyboard, or any other PC control endpoints (removed by design).
# Endpoints:
#   GET /status  -> {"ok":true,"source":"USB Video"}
#   GET /frame   -> one JPEG frame from the capture device (?grid=1 burns a 10x10 grid)
#   GET /view    -> tiny viewer page for /frame (add ?grid=1, auto-reloads every 5s)
# Requires ffmpeg on PATH. Run via start-agent.bat. Close the window to stop.

$ErrorActionPreference = 'Stop'
$Prefix = 'http://127.0.0.1:9878/'
$DeviceName = 'USB Video'
$FrameFile = Join-Path $env:TEMP 'anko_switch_frame.jpg'

function Send-Bytes($ctx, [byte[]]$bytes, [string]$contentType) {
  $ctx.Response.ContentType = $contentType
  $ctx.Response.ContentLength64 = $bytes.Length
  $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
  $ctx.Response.OutputStream.Close()
}

function Send-Json($ctx, $obj, [int]$status = 200) {
  $ctx.Response.StatusCode = $status
  $json = $obj | ConvertTo-Json -Compress -Depth 4
  Send-Bytes $ctx ([Text.Encoding]::UTF8.GetBytes($json)) 'application/json; charset=utf-8'
}

function Get-FrameBytes($withGrid) {
  Remove-Item $FrameFile -ErrorAction SilentlyContinue
  $ffargs = @('-f', 'dshow', '-i', "video=$DeviceName")
  if ($withGrid) { $ffargs += @('-vf', 'drawgrid=w=iw/10:h=ih/10:t=2:c=yellow@0.6') }
  $ffargs += @('-frames:v', '1', '-q:v', '3', '-y', $FrameFile)
  # ffmpeg always writes its banner/logs to stderr; with EAP=Stop the first
  # stderr line would throw in PS 5.1, so relax it just for this call.
  $prev = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try { & ffmpeg @ffargs 2>$null | Out-Null } finally { $ErrorActionPreference = $prev }
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path $FrameFile)) { throw "frame capture failed (ffmpeg exit $LASTEXITCODE)" }
  return [IO.File]::ReadAllBytes($FrameFile)
}

$listener = New-Object Net.HttpListener
$listener.Prefixes.Add($Prefix)
$listener.Start()
Write-Host "pc-agent (Switch eyes only) listening on $Prefix"
Write-Host "Close this window to stop."

while ($listener.IsListening) {
  $ctx = $listener.GetContext()
  try {
    $path = $ctx.Request.Url.AbsolutePath
    $qs = $ctx.Request.Url.Query
    if ($path -eq '/status') {
      Send-Json $ctx @{ ok = $true; source = $DeviceName }
    } elseif ($path -eq '/frame') {
      $bytes = Get-FrameBytes ($qs -match 'grid=1')
      Send-Bytes $ctx $bytes 'image/jpeg'
    } elseif ($path -eq '/view') {
      $grid = if ($qs -match 'grid=1') { '1' } else { '0' }
      $html = @"
<!doctype html><meta charset='utf-8'><title>anko switch view</title>
<body style='margin:0;background:#111;color:#ddd;font-family:sans-serif'>
<div style='padding:6px'><button onclick='toggle()'>Auto reload: <span id='s'>ON</span></button>
<span>Switch frame (capture device only)</span></div>
<img id='im' style='max-width:100%'>
<script>
var grid='$grid', auto=true, t=null;
function load(){ document.getElementById('im').src='/frame?grid='+grid+'&t='+Date.now(); }
function loop(){ if(auto){ load(); t=setTimeout(loop,5000); } }
function toggle(){ auto=!auto; document.getElementById('s').textContent=auto?'ON':'OFF'; if(auto) loop(); else clearTimeout(t); }
loop();
</script></body>
"@
      Send-Bytes $ctx ([Text.Encoding]::UTF8.GetBytes($html)) 'text/html; charset=utf-8'
    } else {
      Send-Json $ctx @{ ok = $false; error = 'not found' } 404
    }
  } catch {
    try { Send-Json $ctx @{ ok = $false; error = $_.Exception.Message } 500 } catch {}
  }
}
