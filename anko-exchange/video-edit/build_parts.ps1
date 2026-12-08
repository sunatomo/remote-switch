# Build captioned parts for the ~1 minute edit of the Threads-share recording.
# ASCII only on purpose (PS 5.1 reads BOM-less .ps1 in legacy code page).
# Captions live in cap1.txt..cap5.txt (UTF-8) next to this script's outputs.
$ErrorActionPreference = 'Continue'
$src = 'D:\Captures\Android Power Tools - Brave 2026-12-08 14-26-24.mp4'
$dir = 'D:\Captures\edit'
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$log = Join-Path $dir 'build_log.txt'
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

# name, start(s), duration(s), speed, caption file
$segs = @(
  @('part1', 0,    120, 12, 'cap1.txt'),
  @('part2', 180,  660, 44, 'cap2.txt'),
  @('part3', 840,  540, 27, 'cap3.txt'),
  @('part4', 1380, 180, 12, 'cap4.txt'),
  @('part5', 1560, 4,   1,  'cap5.txt')
)

foreach ($s in $segs) {
  $name = $s[0]
  $start = [double]$s[1]
  $dur = [double]$s[2]
  $speed = [double]$s[3]
  $capFwd = ((Join-Path $dir $s[4]) -replace '\\', '/')
  $capEsc = $capFwd -replace ':', '\:'
  $out = Join-Path $dir ($name + '.mp4')
  $vf = "crop=940:900:10:115,setpts=PTS/$speed,fps=30"
  if ($font) {
    $fontEsc = $font -replace ':', '\:'
    $vf += ",drawtext=fontfile='$fontEsc':textfile='$capEsc':fontsize=36:fontcolor=white:borderw=2:bordercolor=black:box=1:boxcolor=black@0.55:boxborderw=14:x=24:y=24:enable='between(t,0,2.5)'"
  }
  Log "=== $name start=$start dur=$dur speed=$speed ==="
  & $ffmpeg -y -nostdin -ss $start -t $dur -i $src -vf $vf -c:v libx264 -preset veryfast -crf 20 -an $out 2>> $log
  Log "$name ffmpeg exit=$LASTEXITCODE"
  if (Test-Path $out) {
    $probe = & $ffprobe -v error -show_entries format=duration,size -of 'csv=p=0' $out
    Log "$name probe: $probe"
  } else {
    Log "$name MISSING OUTPUT"
  }
}
Log 'ALL DONE'
