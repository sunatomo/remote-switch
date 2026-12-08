$ErrorActionPreference = 'Continue'
$qb = 'D:\Captures\qb'
$ff = 'C:\Users\tomok\AppData\Local\Microsoft\WinGet\Links\ffmpeg.exe'
$font = 'C\:/Windows/Fonts/YuGothB.ttc'
& $ff -nostdin -y -ss 603 -i "$qb\final_qb_cut.mp4" -frames:v 1 "$qb\thumb_bg.jpg" 2> "$qb\thumb1.err"
$fc = "[1:v]chromakey=0x01F92A:0.22:0.08,despill=type=green,scale=400:400,format=yuva420p[e];" +
  "[0:v][e]overlay=W-w-20:H-h-8[v1];" +
  "[v1]drawtext=fontfile='$font':textfile='D\:/Captures/qb/subs/thumb1.txt':fontsize=80:fontcolor=white:borderw=3:bordercolor=black:box=1:boxcolor=black@0.45:boxborderw=14:x=36:y=34," +
  "drawtext=fontfile='$font':textfile='D\:/Captures/qb/subs/thumb2.txt':fontsize=104:fontcolor=yellow:borderw=4:bordercolor=black:x=36:y=150[vout]"
& $ff -nostdin -y -i "$qb\thumb_bg.jpg" -i "$qb\expr\anko-02-joy.png" -filter_complex $fc -map '[vout]' -frames:v 1 -q:v 2 "$qb\thumbnail.jpg" 2> "$qb\thumb2.err"
if (Test-Path "$qb\thumbnail.jpg") { Write-Output ('THUMB_DONE size=' + (Get-Item "$qb\thumbnail.jpg").Length) } else { Write-Output 'THUMB_FAIL'; Get-Content "$qb\thumb2.err" -Tail 8 }
