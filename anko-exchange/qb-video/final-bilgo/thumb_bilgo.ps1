# Thumbnail for ビルゴ戦 — adapted from the proven ヴァル戦 thumb.ps1
# Differences from Val: frame from qb2/base.mp4 (result tally), expression is the
# TRANSPARENT anko-02-joy.png (RGBA, so no chromakey/despill), titles are longer
# so font sizes are smaller (48/88 instead of 80/104).
# Run on ゆうな's PC via the PowerShell proxy (same route as build_qb*.ps1).
# Inputs on PC: D:\Captures\qb2\base.mp4, D:\Captures\qb2\expr\anko-02-joy.png
# Outputs (D:\Captures\qb2\): thumb_bg_bilgo.jpg (frame), thumb_bg_alt_bilgo.jpg (alt frame),
#   thumbnail_bilgo.jpg (finished thumbnail, 1280x720)
$ErrorActionPreference = 'Continue'
$qb2 = 'D:\Captures\qb2'
$ff = 'C:\Users\tomok\AppData\Local\Microsoft\WinGet\Links\ffmpeg.exe'
$font = 'C\:/Windows/Fonts/YuGothB.ttc'
if (-not (Test-Path "$qb2\base.mp4")) { Write-Output 'BASE_MISSING: D:\Captures\qb2\base.mp4 がありません。'; exit }
if (-not (Test-Path "$qb2\expr\anko-02-joy.png")) { Write-Output 'EXPR_MISSING: D:\Captures\qb2\expr\anko-02-joy.png がありません。'; exit }

# Title text files (UTF-8, no BOM — drawtext textfile reads them as-is)
$utf8 = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText("$qb2\thumb1_bilgo.txt", 'AIのあんこ、クイーンズ・ブラッドで大逆転！？', $utf8)
[System.IO.File]::WriteAllText("$qb2\thumb2_bilgo.txt", 'ビルゴ戦 13-8で勝利', $utf8)

# Background frame: 1366s = just after the 13-8 result (b15 at 22:44); alt 1345s = final board before the pass ends
& $ff -nostdin -y -v error -ss 1366 -i "$qb2\base.mp4" -frames:v 1 "$qb2\thumb_bg_bilgo.jpg" 2> "$qb2\thumb_bg.err"
& $ff -nostdin -y -v error -ss 1345 -i "$qb2\base.mp4" -frames:v 1 "$qb2\thumb_bg_alt_bilgo.jpg" 2> "$qb2\thumb_bg_alt.err"

$fc = "[1:v]scale=400:400,format=yuva420p[e];" +
  "[0:v][e]overlay=W-w-20:H-h-8[v1];" +
  "[v1]drawtext=fontfile='$font':textfile='D\:/Captures/qb2/thumb1_bilgo.txt':fontsize=48:fontcolor=white:borderw=3:bordercolor=black:box=1:boxcolor=black@0.45:boxborderw=14:x=36:y=36," +
  "drawtext=fontfile='$font':textfile='D\:/Captures/qb2/thumb2_bilgo.txt':fontsize=88:fontcolor=yellow:borderw=4:bordercolor=black:x=36:y=125[vout]"
& $ff -nostdin -y -v error -i "$qb2\thumb_bg_bilgo.jpg" -i "$qb2\expr\anko-02-joy.png" -filter_complex $fc -map '[vout]' -frames:v 1 -q:v 2 "$qb2\thumbnail_bilgo.jpg" 2> "$qb2\thumb_bilgo.err"
if (Test-Path "$qb2\thumbnail_bilgo.jpg") {
  Write-Output ('THUMB_DONE size=' + (Get-Item "$qb2\thumbnail_bilgo.jpg").Length)
  Write-Output '確認: D:\Captures\qb2\thumbnail_bilgo.jpg を viewer (/media) で見て、文字のはみ出し・表情の位置をチェック。背景が遷移フレームだったら thumb_bg_alt_bilgo.jpg (1345s) で作り直し。'
} else {
  Write-Output 'THUMB_FAIL'; Get-Content "$qb2\thumb_bilgo.err" -Tail 8
}
