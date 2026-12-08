# Build captioned + narrated parts for the ~1 minute edit (v2, supersedes build_parts.ps1).
# ASCII only on purpose (PS 5.1 reads BOM-less .ps1 in legacy code page).
# Assets (cap*.txt titles, sub*.txt subtitles, nar*.mp3 narration) are
# downloaded by this script from the GitHub exchange branch.
$ErrorActionPreference = 'Continue'
$src = 'D:\Captures\Android Power Tools - Brave 2026-12-08 14-26-24.mp4'
$dir = 'D:\Captures\edit'
$base = 'https://raw.githubusercontent.com/sunatomo/remote-switch/anko-exchange/anko-exchange/video-edit/'
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$log = Join-Path $dir 'build_log2.txt'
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

$assets = @('cap1.txt','cap2.txt','cap3.txt','cap4.txt','cap5.txt',
            'sub1.txt','sub2.txt','sub3.txt','sub4.txt','sub5.txt',
            'nar1.mp3','nar2.mp3','nar3.mp3','nar4.mp3','nar5.mp3')
foreach ($a in $assets) {
  $dest = Join-Path $dir $a
  curl.exe -s -L --fail -o $dest ($base + $a)
  if (Test-Path $dest) { Log "asset $a size=$((Get-Item $dest).Length)" }
  else { Log "asset $a DOWNLOAD FAILED" }
}

# name, start(s), duration(s), speed, index
$segs = @(
  @('part1', 0,    120, 11, 1),
  @('part2', 180,  660, 51, 2),
  @('part3', 840,  540, 36, 3),
  @('part4', 1380, 180, 16, 4),
  @('part5', 1560, 5,   1,  5)
)

foreach ($s in $segs) {
  $name = $s[0]
  $start = [double]$s[1]
  $dur = [double]$s[2]
  $speed = [double]$s[3]
  $idx = $s[4]
  $capEsc = (((Join-Path $dir "cap$idx.txt") -replace '\\', '/') -replace ':', '\:')
  $subEsc = (((Join-Path $dir "sub$idx.txt") -replace '\\', '/') -replace ':', '\:')
  $nar = Join-Path $dir "nar$idx.mp3"
  $out = Join-Path $dir ($name + '.mp4')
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
