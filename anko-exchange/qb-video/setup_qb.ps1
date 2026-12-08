$ErrorActionPreference = 'Continue'
$qb = 'D:\Captures\qb'
New-Item -ItemType Directory -Force -Path "$qb\narration", "$qb\expr", "$qb\subs" | Out-Null
$raw = 'https://raw.githubusercontent.com/sunatomo/remote-switch/anko-exchange/anko-exchange/qb-video'
$nar = @('n00_intro.mp3','g01_open.mp3','g02_mulligan.mp3','g03_goodhand.mp3','g04_move1.mp3','g05_mu.mp3','g06_center.mp3','g07_surprise.mp3','g08_sad.mp3','g09_elepha.mp3','g10_winline.mp3','g11_careful.mp3','g12_target.mp3','g13_placed.mp3','g14_winfirm.mp3','n15_ending.mp3')
$exp = @('anko-01-normal.png','anko-02-joy.png','anko-04-sad.png','anko-05-fun.png','anko-06-thinking.png','anko-08-fired-up.png','anko-09-surprised.png')
$sub = @('s01.txt','s02.txt','s03.txt','s04.txt','s05.txt','s06.txt','s07.txt','s08.txt','s09.txt','s10.txt','s11.txt','s12.txt','s13.txt','s14.txt','i1.txt','i2.txt','i3.txt','i4.txt','e1.txt','e2.txt','e3.txt','e4.txt')
foreach ($f in $nar) { curl.exe -sL -o "$qb\narration\$f" "$raw/narration/$f" }
foreach ($f in $exp) { curl.exe -sL -o "$qb\expr\$f" "$raw/expr/$f" }
foreach ($f in $sub) { curl.exe -sL -o "$qb\subs\$f" "$raw/subs/$f" }
Write-Output '--- narration ---'
Get-ChildItem "$qb\narration" | Select-Object Name, Length | Out-String | Write-Output
Write-Output '--- expr ---'
Get-ChildItem "$qb\expr" | Select-Object Name, Length | Out-String | Write-Output
Write-Output ('subs count: ' + (Get-ChildItem "$qb\subs").Count)
$ff = 'C:\Users\tomok\AppData\Local\Microsoft\WinGet\Links\ffmpeg.exe'
$src = 'D:\Captures\anko switch web controller - Brave 2026-12-09 01-15-01_compressed.mp4'
$crop = 'crop=1198:674:116:208,scale=1280:720:flags=lanczos'
& $ff -nostdin -y -ss 60 -i $src -vf $crop -frames:v 1 -q:v 3 "$qb\bg_intro.jpg" 2>$null
& $ff -nostdin -y -ss 1260 -i $src -vf $crop -frames:v 1 -q:v 3 "$qb\bg_end.jpg" 2>$null
Get-ChildItem "$qb\bg_intro.jpg", "$qb\bg_end.jpg" | Select-Object Name, Length | Out-String | Write-Output
$args = "-nostdin -y -ss 0 -t 1380 -i `"$src`" -vf `"$crop`" -c:v libx264 -preset veryfast -crf 22 -an `"$qb\base.mp4`""
$p = Start-Process -FilePath $ff -ArgumentList $args -RedirectStandardError "$qb\base.log" -PassThru -WindowStyle Hidden
$null = $p.Handle
$p.PriorityClass = 'BelowNormal'
Write-Output ('BASE_PID=' + $p.Id)
