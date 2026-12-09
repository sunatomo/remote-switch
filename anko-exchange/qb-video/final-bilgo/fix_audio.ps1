$ErrorActionPreference = 'Continue'
Set-Location 'D:\Captures\qb2'
$ff = 'C:\Users\tomok\AppData\Local\Microsoft\WinGet\Links\ffmpeg.exe'
$fp = 'C:\Users\tomok\AppData\Local\Microsoft\WinGet\Links\ffprobe.exe'
$graph = '[0:a]atrim=0:1431.5,asetpts=PTS-STARTPTS,aresample=48000,adelay=17800|17800,apad,atrim=0:1477.3[game];[1:a]aresample=48000,asplit=2[narsc][narmix];[game][narsc]sidechaincompress=threshold=0.02:ratio=8:attack=40:release=400[gduck];[gduck][narmix]amix=inputs=2:normalize=0[aout]'
Write-Output '=== fixed audio track ==='
& $ff -nostdin -y -i 'D:\Captures\qb2\base.mp4' -i 'D:\Captures\qb2\narration_track.wav' -filter_complex $graph -map '[aout]' -c:a aac -b:a 192k -ar 48000 'D:\Captures\qb2\fixed_audio.m4a'
Write-Output '=== remux (video copy) ==='
& $ff -nostdin -y -i 'D:\Captures\qb2\final_bilgo.mp4' -i 'D:\Captures\qb2\fixed_audio.m4a' -map 0:v -map 1:a -c copy -movflags +faststart 'D:\Captures\qb2\final_bilgo_new.mp4'
Write-Output '=== verify new file ==='
& $fp -v error -show_entries format=duration,size -of default=noprint_wrappers=1 'D:\Captures\qb2\final_bilgo_new.mp4'
& $ff -nostdin -ss 2 -i 'D:\Captures\qb2\final_bilgo_new.mp4' -t 15 -vn -af volumedetect -f null NUL
& $ff -nostdin -ss 300 -i 'D:\Captures\qb2\final_bilgo_new.mp4' -t 20 -vn -af volumedetect -f null NUL
Write-Output '=== done ==='
