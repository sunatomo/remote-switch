# anko PC agent server (PowerShell 5.1, stdlib only)
# Eyes: desktop frame capture via ffmpeg gdigrab.
# Hands: mouse / keyboard via user32 + SendKeys.
# Brain: NOT included. An external agent (Muse) calls these endpoints.
# Binds 127.0.0.1 only. Start with start-agent.bat. Close the window to stop.
$ErrorActionPreference = 'Stop'
$Port = 9878
$FrameFile = Join-Path $env:TEMP 'anko_frame.jpg'

Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class NativeInput {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint dwFlags, uint dx, uint dy, int dwData, IntPtr dwExtraInfo);
}
"@

$MOUSE_LEFTDOWN = 0x0002; $MOUSE_LEFTUP = 0x0004
$MOUSE_RIGHTDOWN = 0x0008; $MOUSE_RIGHTUP = 0x0010
$MOUSE_MIDDLEDOWN = 0x0020; $MOUSE_MIDDLEUP = 0x0040
$MOUSE_WHEEL = 0x0800

function Get-ScreenSize {
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  return @{ w = $b.Width; h = $b.Height }
}
function Convert-ToPx($xPct, $yPct) {
  $s = Get-ScreenSize
  return @{
    x = [int][Math]::Round($s.w * $xPct / 100.0)
    y = [int][Math]::Round($s.h * $yPct / 100.0)
  }
}
function Send-Response($ctx, $code, $contentType, $bytes) {
  $ctx.Response.StatusCode = $code
  $ctx.Response.ContentType = $contentType
  $ctx.Response.ContentLength64 = $bytes.Length
  $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
  $ctx.Response.Close()
}
function Send-Json($ctx, $code, $obj) {
  $json = ConvertTo-Json $obj -Compress -Depth 4
  Send-Response $ctx $code 'application/json; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes($json))
}
function Read-Body($ctx) {
  $reader = New-Object IO.StreamReader($ctx.Request.InputStream, $ctx.Request.ContentEncoding)
  $text = $reader.ReadToEnd()
  if ([string]::IsNullOrWhiteSpace($text)) { return $null }
  return ($text | ConvertFrom-Json)
}
function Escape-SendKeys($text) {
  $sb = New-Object Text.StringBuilder
  foreach ($ch in $text.ToCharArray()) {
    if ('+^%~(){}[]'.IndexOf($ch) -ge 0) { [void]$sb.Append('{' + $ch + '}') }
    else { [void]$sb.Append($ch) }
  }
  return $sb.ToString()
}
function Get-FrameBytes($withGrid) {
  Remove-Item $FrameFile -ErrorAction SilentlyContinue
  $ffargs = @('-f', 'gdigrab', '-framerate', '5', '-i', 'desktop')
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

$ViewHtml = @'
<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>anko PC view</title>
<style>
body{margin:0;background:#111;color:#eee;font-family:sans-serif}
header{display:flex;gap:12px;align-items:center;padding:8px 12px;background:#1c1c1c}
#wrap{position:relative}
img{width:100%;display:block}
#grid{position:absolute;inset:0;pointer-events:none;display:none}
#grid .lb{position:absolute;font-size:12px;color:rgba(255,255,0,.9);text-shadow:1px 1px 2px #000}
</style></head><body>
<header><b>anko PC view</b>
<button onclick="reload()">Reload frame</button>
<label><input type="checkbox" id="auto"> auto (5s)</label>
<label><input type="checkbox" id="gt" onchange="toggleGrid()"> grid</label>
<span id="msg"></span></header>
<div id="wrap"><img id="f"><div id="grid"></div></div>
<script>
var grid=document.getElementById('grid');
(function(){var cols='ABCDEFGHIJ';for(var r=0;r<10;r++)for(var c=0;c<10;c++){
var s=document.createElement('span');s.className='lb';s.textContent=cols[c]+(r+1);
s.style.left=(c*10)+'%';s.style.top=(r*10)+'%';grid.appendChild(s);}
grid.style.background='repeating-linear-gradient(to right, rgba(255,255,0,.35) 0 1px, transparent 1px 10%),repeating-linear-gradient(to bottom, rgba(255,255,0,.35) 0 1px, transparent 1px 10%)';})();
function reload(){document.getElementById('f').src='/frame?t='+Date.now();
document.getElementById('msg').textContent=new Date().toLocaleTimeString();}
function toggleGrid(){grid.style.display=document.getElementById('gt').checked?'block':'none';}
setInterval(function(){if(document.getElementById('auto').checked)reload();},5000);
reload();
</script></body></html>
'@

$listener = New-Object Net.HttpListener
$listener.Prefixes.Add("http://127.0.0.1:$Port/")
$listener.Start()
Write-Host "anko agent listening on http://127.0.0.1:$Port/ (close this window to stop)"

while ($listener.IsListening) {
  try {
    $ctx = $listener.GetContext()
    $path = $ctx.Request.Url.AbsolutePath
    $method = $ctx.Request.HttpMethod
    if ($path -eq '/status') {
      $s = Get-ScreenSize
      Send-Json $ctx 200 @{ ok = $true; screen = $s }
    }
    elseif ($path -eq '/view') {
      Send-Response $ctx 200 'text/html; charset=utf-8' ([Text.Encoding]::UTF8.GetBytes($ViewHtml))
    }
    elseif ($path -eq '/frame') {
      $grid = $ctx.Request.QueryString['grid'] -eq '1'
      $bytes = Get-FrameBytes $grid
      Send-Response $ctx 200 'image/jpeg' $bytes
    }
    elseif ($method -eq 'POST' -and $path -eq '/move') {
      $b = Read-Body $ctx
      $p = Convert-ToPx ([double]$b.x) ([double]$b.y)
      [void][NativeInput]::SetCursorPos($p.x, $p.y)
      Send-Json $ctx 200 @{ ok = $true; px = $p }
    }
    elseif ($method -eq 'POST' -and $path -eq '/click') {
      $b = Read-Body $ctx
      $p = Convert-ToPx ([double]$b.x) ([double]$b.y)
      [void][NativeInput]::SetCursorPos($p.x, $p.y)
      Start-Sleep -Milliseconds 60
      $down = $MOUSE_LEFTDOWN; $up = $MOUSE_LEFTUP
      if ($b.button -eq 'right') { $down = $MOUSE_RIGHTDOWN; $up = $MOUSE_RIGHTUP }
      if ($b.button -eq 'middle') { $down = $MOUSE_MIDDLEDOWN; $up = $MOUSE_MIDDLEUP }
      [NativeInput]::mouse_event($down, 0, 0, 0, [IntPtr]::Zero)
      [NativeInput]::mouse_event($up, 0, 0, 0, [IntPtr]::Zero)
      if ($b.double) {
        Start-Sleep -Milliseconds 90
        [NativeInput]::mouse_event($down, 0, 0, 0, [IntPtr]::Zero)
        [NativeInput]::mouse_event($up, 0, 0, 0, [IntPtr]::Zero)
      }
      Send-Json $ctx 200 @{ ok = $true; px = $p }
    }
    elseif ($method -eq 'POST' -and $path -eq '/scroll') {
      $b = Read-Body $ctx
      [NativeInput]::mouse_event($MOUSE_WHEEL, 0, 0, [int]$b.dy, [IntPtr]::Zero)
      Send-Json $ctx 200 @{ ok = $true }
    }
    elseif ($method -eq 'POST' -and $path -eq '/key') {
      $b = Read-Body $ctx
      [System.Windows.Forms.SendKeys]::SendWait([string]$b.keys)
      Send-Json $ctx 200 @{ ok = $true }
    }
    elseif ($method -eq 'POST' -and $path -eq '/type') {
      $b = Read-Body $ctx
      $text = [string]$b.text
      if ($text -match '[^\x00-\x7F]') {
        Set-Clipboard -Value $text
        [System.Windows.Forms.SendKeys]::SendWait('^v')
      } else {
        [System.Windows.Forms.SendKeys]::SendWait((Escape-SendKeys $text))
      }
      Send-Json $ctx 200 @{ ok = $true }
    }
    else {
      Send-Json $ctx 404 @{ ok = $false; error = 'not found' }
    }
  }
  catch {
    try { Send-Json $ctx 500 @{ ok = $false; error = $_.Exception.Message } } catch {}
  }
}
