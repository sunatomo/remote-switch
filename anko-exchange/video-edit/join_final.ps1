# Join part0..part5 into one final video (only run after the user's OK).
# All parts share the same encoding (940x900, 30fps, H.264, AAC), so a stream
# copy concat is tried first; if the duration check fails, re-encode instead.
# ASCII only on purpose (PS 5.1 reads BOM-less .ps1 in legacy code page).
$ErrorActionPreference = 'Continue'
$dir = 'D:\Captures\edit'
$log = Join-Path $dir 'build_log_join.txt'
function Log($m) { Write-Output $m; Add-Content -Path $log -Value $m -Encoding UTF8 }

$ffmpeg = 'ffmpeg.exe'
if (-not (Get-Command ffmpeg.exe -ErrorAction SilentlyContinue)) {
  $ffmpeg = 'C:\Users\tomok\AppData\Local\Microsoft\WinGet\Links\ffmpeg.exe'
}
$ffprobe = $ffmpeg -replace 'ffmpeg\.exe$', 'ffprobe.exe'
Log "ffmpeg=$ffmpeg"

$names = @('part0.mp4','part1.mp4','part2.mp4','part3.mp4','part4.mp4','part5.mp4')
$allExist = $true
foreach ($n in $names) {
  $p = Join-Path $dir $n
  if (Test-Path $p) { Log "input $n size=$((Get-Item $p).Length)" }
  else { Log "input $n MISSING"; $allExist = $false }
}
if (-not $allExist) { Log 'ABORT missing inputs'; return }

$listPath = Join-Path $dir 'concat_list.txt'
$lines = foreach ($n in $names) { "file '" + (($dir + '\' + $n) -replace '\\', '/') + "'" }
Set-Content -Path $listPath -Value $lines -Encoding ASCII

$out = Join-Path $dir 'final.mp4'

function Probe($path) {
  $r = & $ffprobe -v error -show_entries 'stream=codec_type' -show_entries 'format=duration,size' -of 'csv=p=0' $path
  return ($r -join ' | ')
}
function GetDur($path) {
  $d = & $ffprobe -v error -show_entries 'format=duration' -of 'csv=p=0' $path
  return [double]$d
}

Log '=== join attempt 1: stream copy ==='
& $ffmpeg -y -nostdin -f concat -safe 0 -i $listPath -c copy $out 2>> $log
Log "copy ffmpeg exit=$LASTEXITCODE"
$ok = $false
if (Test-Path $out) {
  $dur = GetDur $out
  Log "final probe: $(Probe $out)"
  Log "final duration=$dur"
  if ($dur -gt 64.5 -and $dur -lt 67.5) { $ok = $true }
}
if (-not $ok) {
  Log '=== join attempt 2: re-encode ==='
  & $ffmpeg -y -nostdin -f concat -safe 0 -i $listPath -c:v libx264 -preset veryfast -crf 20 -c:a aac -b:a 128k $out 2>> $log
  Log "re-encode ffmpeg exit=$LASTEXITCODE"
  if (Test-Path $out) {
    Log "final probe: $(Probe $out)"
    Log "final duration=$(GetDur $out)"
  } else {
    Log 'final MISSING OUTPUT'
  }
}
if (Test-Path $out) { Log "final size=$((Get-Item $out).Length)" }
Log 'ALL DONE'
