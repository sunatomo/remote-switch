# Build part0 (overview / title card) for the ~1 minute Muse experiment video.
# Background: frame_0010.jpg (phone mirroring + Muse chat in one frame).
# ASCII only on purpose. Assets are downloaded from the GitHub exchange branch.
$ErrorActionPreference = 'Continue'
$dir = 'D:\Captures\edit'
$img = 'D:\Captures\anko_frames\frame_0010.jpg'
$base = 'https://raw.githubusercontent.com/sunatomo/remote-switch/anko-exchange/anko-exchange/video-edit/'
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$log = Join-Path $dir 'build_log0.txt'
function Log($m) { Write-Output $m; Add-Content -Path $log -Value $m -Encoding UTF8 }

$ffmpeg = 'ffmpeg.exe'
if (-not (Get-Command ffmpeg.exe -ErrorAction SilentlyContinue)) {
  $ffmpeg = 'C:\Users\tomok\AppData\Local\Microsoft\WinGet\Links\ffmpeg.exe'
}
$ffprobe = $ffmpeg -replace 'ffmpeg\.exe$', 'ffprobe.exe'

$font = $null
foreach ($cand in @('C:/Windows/Fonts/YuGothM.ttc', 'C:/Windows/Fonts/YuGothB.ttc', 'C:/Windows/Fonts/meiryo.ttc', 'C:/Windows/Fonts/msgothic.ttc')) {
  if (Test-Path ($cand -replace '/', '\')) { $font = $cand; break }
}
Log "ffmpeg=$ffmpeg"
Log "font=$font"
Log "bg exists=$(Test-Path $img)"

$assets = @('nar0.mp3','sub0.txt','ovr_title.txt','ovr_body.txt')
foreach ($a in $assets) {
  $dest = Join-Path $dir $a
  curl.exe -s -L --fail -o $dest ($base + $a)
  if (Test-Path $dest) { Log "asset $a size=$((Get-Item $dest).Length)" }
  else { Log "asset $a DOWNLOAD FAILED" }
}

function EscPath($p) { return (($p -replace '\\', '/') -replace ':', '\:') }
$titleEsc = EscPath (Join-Path $dir 'ovr_title.txt')
$bodyEsc = EscPath (Join-Path $dir 'ovr_body.txt')
$subEsc = EscPath (Join-Path $dir 'sub0.txt')
$nar = Join-Path $dir 'nar0.mp3'
$out = Join-Path $dir 'part0.mp4'

$vf = "crop=940:900:10:115,eq=brightness=-0.12:saturation=0.85,drawbox=x=30:y=270:w=880:h=360:color=black@0.45:t=fill"
if ($font) {
  $fontEsc = $font -replace ':', '\:'
  $vf += ",drawtext=fontfile='$fontEsc':textfile='$titleEsc':fontsize=52:fontcolor=white:borderw=2:bordercolor=black:x=(w-text_w)/2:y=315"
  $vf += ",drawtext=fontfile='$fontEsc':textfile='$bodyEsc':fontsize=32:line_spacing=14:fontcolor=white:borderw=2:bordercolor=black:x=(w-text_w)/2:y=425"
  $vf += ",drawtext=fontfile='$fontEsc':textfile='$subEsc':fontsize=26:fontcolor=white:borderw=2:bordercolor=black:box=1:boxcolor=black@0.55:boxborderw=10:x=(w-text_w)/2:y=h-text_h-24"
}
$vf += ",format=yuv420p"

Log '=== part0 intro ==='
& $ffmpeg -y -nostdin -loop 1 -framerate 30 -i $img -i $nar -vf $vf -af 'apad' -t 11 -c:v libx264 -preset veryfast -crf 20 -c:a aac -b:a 128k -shortest $out 2>> $log
Log "part0 ffmpeg exit=$LASTEXITCODE"
if (Test-Path $out) {
  $probe = & $ffprobe -v error -show_entries 'stream=codec_type' -show_entries 'format=duration,size' -of 'csv=p=0' $out
  Log "part0 probe: $($probe -join ' | ')"
} else {
  Log 'part0 MISSING OUTPUT'
}
Log 'ALL DONE'
