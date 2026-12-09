$ErrorActionPreference = 'Continue'
$qb2 = 'D:\Captures\qb2'
New-Item -ItemType Directory -Force -Path "$qb2\narration", "$qb2\expr" | Out-Null
$raw = 'https://raw.githubusercontent.com/sunatomo/remote-switch/anko-exchange/anko-exchange'
curl.exe -sL -o "$qb2\preview.html" "$raw/qb-video/preview-bilgo/preview.html"
$nar = @('b00_intro.mp3','b01_start.mp3','b02_mulligan.mp3','b03_redraw.mp3','b04_move1.mp3','b05_mu.mp3','b06_center.mp3','b07_flip.mp3','b08_midlead.mp3','b09_topblock.mp3','b10_shock.mp3','b11_pinch.mp3','b12_rethink.mp3','b13_comeback.mp3','b14_winfirm.mp3','b15_result.mp3','b16_sold.mp3','b17_ending.mp3','f01_opp1.mp3','f02_elephant.mp3','f03_buff.mp3','f04_bottom.mp3','f05_longturn.mp3','f06_thinking.mp3','f07_pace.mp3','f08_finalpass.mp3')
foreach ($f in $nar) { curl.exe -sL -o "$qb2\narration\$f" "$raw/qb-video/narration-bilgo/$f" }
$exp = @('anko-01-normal.png','anko-02-joy.png','anko-03-angry.png','anko-04-sad.png','anko-05-fun.png','anko-06-thinking.png','anko-07-troubled.png','anko-08-fired-up.png','anko-09-surprised.png','anko-10-panicked.png')
foreach ($f in $exp) { curl.exe -sL -o "$qb2\expr\$f" "$raw/anko-expressions/transparent/$f" }
Write-Output '--- preview.html ---'
Get-ChildItem "$qb2\preview.html" | Select-Object Name, Length | Out-String | Write-Output
Write-Output '--- narration ---'
Get-ChildItem "$qb2\narration" | Select-Object Name, Length | Out-String | Write-Output
Write-Output '--- expr ---'
Get-ChildItem "$qb2\expr" | Select-Object Name, Length | Out-String | Write-Output
