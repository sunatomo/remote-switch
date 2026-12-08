$src = 'D:\Captures\anko switch web controller - Brave 2026-12-09 01-15-01.mp4'
$dst = 'D:\Captures\anko switch web controller - Brave 2026-12-09 01-15-01_compressed.mp4'
$log = 'D:\Captures\compress_20261209.log'
$ff = (Get-Command ffmpeg -ErrorAction Stop).Source
Write-Output "ffmpeg=$ff"
Write-Output "srcExists=$(Test-Path -LiteralPath $src)"
if (Test-Path -LiteralPath $dst) {
  Write-Output "DST_EXISTS size=$((Get-Item -LiteralPath $dst).Length)"
  exit 2
}
$argList = @('-nostdin','-y','-i',('"' + $src + '"'),'-map','0:v:0','-an','-c:v','libx264','-preset','veryfast','-crf','30','-movflags','+faststart',('"' + $dst + '"'))
$p = Start-Process -FilePath $ff -ArgumentList $argList -RedirectStandardError $log -PassThru -WindowStyle Hidden
$null = $p.Handle
try { $p.PriorityClass = 'BelowNormal' } catch { Write-Output "priority set failed" }
Write-Output "PID=$($p.Id)"
Write-Output "DST=$dst"
Write-Output "LOG=$log"
