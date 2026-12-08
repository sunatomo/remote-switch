# Rebuild part2 and part3 with corrected narration (keyboard-input struggle,
# not message indecision). Assets with a 'b' suffix are the corrected ones.
# Old outputs are kept as part2.v1.mp4 / part3.v1.mp4.
# ASCII only on purpose (PS 5.1 reads BOM-less .ps1 in legacy code page).
$ErrorActionPreference = 'Continue'
$src = 'D:\Captures\Android Power Tools - Brave 2026-12-08 14-26-24.mp4'
$dir = 'D:\Captures\edit'
$base = 'https://raw.githubusercontent.com/sunatomo/remote-switch/anko-exchange/anko-exchange/video-edit/'
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$log = Join-Path $dir 'build_log_fix1.txt'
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

$assets = @('cap2b.txt','sub2b.txt','nar2b.mp3','cap3.txt','sub3b.txt','nar3b.mp3')
foreach ($a in $assets) {
  $dest = Join-Path $dir $a
  curl.exe -s -L --fail -o $dest ($base + $a)
  if (Test-Path $dest) { Log "asset $a size=$((Get-Item $dest).Length)" }
  else { Log "asset $a DOWNLOAD FAILED" }
}

# name, start(s), duration(s), speed, title file, subtitle file, narration file, backup name
$segs = @(
  @('part2', 180, 660, 51, 'cap2b.txt', 'sub2b.txt', 'nar2b.mp3', 'part2.v1.mp4'),
  @('part3', 840, 540, 36, 'cap3.txt',  'sub3b.txt', 'nar3b.mp3', 'part3.v1.mp4')
)

foreach ($s in $segs) {
  $name = $s[0]
  $start = [double]$s[1]
  $dur = [double]$s[2]
  $speed = [double]$s[3]
  $capEsc = (((Join-Path $dir $s[4]) -replace '\\', '/') -replace ':', '\:')
  $subEsc = (((Join-Path $dir $s[5]) -replace '\\', '/') -replace ':', '\:')
  $nar = Join-Path $dir $s[6]
  $out = Join-Path $dir ($name + '.mp4')
  if (Test-Path $out) { Copy-Item $out (Join-Path $dir $s[7]) -Force; Log "$name backed up to $($s[7])" }
  $vf = "crop=940:900:10:115,setpts=PTS/$speed,fps=30"
  if ($font) {
    $fontEsc = $font -replace ':', '\:'
    $vf += ",drawtext=fontfile='$fontEsc':textfile='$capEsc':fontsize=36:fontcolor=white:borderw=2:bordercolor=black:box=1:boxcolor=black@0.55:boxborderw=14:x=24:y=24:enable='between(t,0,3)'"
    $vf += ",drawtext=fontfile='$fontEsc':textfile='$subEsc':fontsize=26:fontcolor=white:borderw=2:bordercolor=black:box=1:boxcolor=black@0.55:boxborderw=10:x=(w-text_w)/2:y=h-text_h-24"
  }
  Log "=== $name start=$start dur=$dur speed=$speed ==="
  & $ffmpeg -y -nostdin -ss $start -t $dur -i $src -i $nar -vf $vf -af 'apad' -c:v libx264 -preset veryfast -crf 20 -c:a aac -b:a 128k -shortest $out 2>> $log
  Log "$name ffmpeg exit=$LASTEXITCODE"
  if (Test-Path $out) {
    $probe = & $ffprobe -v error -show_entries 'stream=codec_type' -show_entries 'format=duration,size' -of 'csv=p=0' $out
    Log "$name probe: $($probe -join ' | ')"
  } else {
    Log "$name MISSING OUTPUT"
  }
}
Log 'ALL DONE'
