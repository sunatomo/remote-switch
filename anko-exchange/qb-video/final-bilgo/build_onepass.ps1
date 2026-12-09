$ErrorActionPreference = 'Continue'
Set-Location 'D:\Captures\qb2'
$ff = 'C:\Users\tomok\AppData\Local\Microsoft\WinGet\Links\ffmpeg.exe'
# One-pass build of final_bilgo.mp4 (video + FIXED audio) from base.mp4 + narration_track.wav.
# ffmpeg 9.1 removed -filter_complex_script, so the graph in filter_complex_final.txt is passed inline.
& $ff -nostdin -y -i 'D:\Captures\qb2\base.mp4' -i 'D:\Captures\qb2\pro_bg.png' -i 'D:\Captures\qb2\epi_bg.png' -i 'D:\Captures\qb2\expr\anko-01-normal.png' -i 'D:\Captures\qb2\expr\anko-02-joy.png' -i 'D:\Captures\qb2\expr\anko-05-fun.png' -i 'D:\Captures\qb2\expr\anko-06-thinking.png' -i 'D:\Captures\qb2\expr\anko-07-troubled.png' -i 'D:\Captures\qb2\expr\anko-08-fired-up.png' -i 'D:\Captures\qb2\expr\anko-09-surprised.png' -i 'D:\Captures\qb2\narration_track.wav' -filter_complex ((Get-Content 'D:\Captures\qb2\filter_complex_final.txt' -Raw -Encoding UTF8) -replace '\r?\n','') -map '[outv]' -map '[aout]' -c:v libx264 -preset veryfast -crf 22 -c:a aac -b:a 192k -ar 48000 -movflags +faststart 'D:\Captures\qb2\final_bilgo_onepass.mp4'
