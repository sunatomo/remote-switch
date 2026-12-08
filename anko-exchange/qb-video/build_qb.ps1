$ErrorActionPreference = 'Continue'
$qb = 'D:\Captures\qb'
$ff = 'C:\Users\tomok\AppData\Local\Microsoft\WinGet\Links\ffmpeg.exe'
$font = 'C\:/Windows/Fonts/YuGothB.ttc'
$log = "$qb\build.log"
function Mark($s) { Add-Content -Path $log -Value $s }
function Sub($file, $a, $b) {
  return "drawtext=fontfile='$font':textfile='D\:/Captures/qb/subs/$file':fontsize=30:fontcolor=white:borderw=2:bordercolor=black:box=1:boxcolor=black@0.55:boxborderw=12:x=(w-text_w)/2:y=h-72:enable='between(t,$a,$b)'"
}
function Key($idx, $lbl) {
  return "[$idx`:v]chromakey=0x01F92A:0.22:0.08,despill=type=green,scale=300:300,format=yuva420p[$lbl]"
}
Mark 'BUILD_START'
$raw = 'https://raw.githubusercontent.com/sunatomo/remote-switch/anko-exchange/anko-exchange/qb-video'
curl.exe -sL -o "$qb\subs\title1.txt" "$raw/subs/title1.txt"
curl.exe -sL -o "$qb\subs\title2.txt" "$raw/subs/title2.txt"
curl.exe -sL -o "$qb\bgm.mp3" "https://incompetech.com/music/royalty-free/mp3-royaltyfree/Pixelland.mp3"
Mark ('BGM size=' + (Get-Item "$qb\bgm.mp3" -ErrorAction SilentlyContinue).Length)

# ---------- INTRO (17.92s) ----------
$fc = "[0:v]eq=brightness=-0.28:saturation=0.85,format=yuv420p[bg];" +
  (Key 1 'e1') + ';' + (Key 2 'e2') + ';' +
  "[bg][e1]overlay=W-w-16:H-h-16:enable='between(t,0,8.6)'[v1];" +
  "[v1][e2]overlay=W-w-16:H-h-16:enable='between(t,8.6,17.92)'[v2];" +
  "[v2]drawtext=fontfile='$font':textfile='D\:/Captures/qb/subs/title1.txt':fontsize=56:fontcolor=white:borderw=2:bordercolor=black:x=(w-text_w)/2:y=235," +
  "drawtext=fontfile='$font':textfile='D\:/Captures/qb/subs/title2.txt':fontsize=34:fontcolor=white:borderw=2:bordercolor=black:x=(w-text_w)/2:y=325," +
  (Sub 'i1.txt' 0 3.2) + ',' + (Sub 'i2.txt' 3.2 8.6) + ',' + (Sub 'i3.txt' 8.6 14.6) + ',' + (Sub 'i4.txt' 14.6 17.92) + '[vout];' +
  "[3:a]aresample=48000[nar];[4:a]volume=0.20,aresample=48000,afade=t=in:st=0:d=1.5,afade=t=out:st=16.42:d=1.5,atrim=0:17.92[bg];[nar][bg]amix=inputs=2:normalize=0[aout]"
$a = @('-nostdin','-y','-framerate','30000/1001','-loop','1','-t','17.92','-i',"$qb\bg_intro.jpg",
  '-i',"$qb\expr\anko-01-normal.png",'-i',"$qb\expr\anko-05-fun.png",'-i',"$qb\narration\n00_intro.mp3",
  '-stream_loop','-1','-i',"$qb\bgm.mp3",
  '-filter_complex',$fc,'-map','[vout]','-map','[aout]','-c:v','libx264','-preset','veryfast','-crf','20','-pix_fmt','yuv420p','-r','30000/1001',
  '-c:a','aac','-b:a','192k','-ar','48000','-ac','2','-t','17.92',"$qb\intro.mp4")
& $ff @a 2> "$qb\intro.err"
Mark ('INTRO_DONE size=' + (Get-Item "$qb\intro.mp4" -ErrorAction SilentlyContinue).Length)

# ---------- ENDING (25.46s) ----------
$fc = "[0:v]eq=brightness=-0.12:saturation=0.95,format=yuv420p[bg];" +
  (Key 1 'e1') + ';' + (Key 2 'e2') + ';' +
  "[bg][e1]overlay=W-w-16:H-h-16:enable='between(t,0,6)'[v1];" +
  "[v1][e2]overlay=W-w-16:H-h-16:enable='between(t,6,25.46)'[v2];" +
  "[v2]" + (Sub 'e1.txt' 0 5.5) + ',' + (Sub 'e2.txt' 5.5 12) + ',' + (Sub 'e3.txt' 12 18.5) + ',' + (Sub 'e4.txt' 18.5 25.46) + '[vout];' +
  "[3:a]aresample=48000[nar];[4:a]volume=0.20,aresample=48000,afade=t=in:st=0:d=1.5,afade=t=out:st=23.96:d=1.5,atrim=0:25.46[bg];[nar][bg]amix=inputs=2:normalize=0[aout]"
$a = @('-nostdin','-y','-framerate','30000/1001','-loop','1','-t','25.46','-i',"$qb\bg_end.jpg",
  '-i',"$qb\expr\anko-02-joy.png",'-i',"$qb\expr\anko-05-fun.png",'-i',"$qb\narration\n15_ending.mp3",
  '-stream_loop','-1','-i',"$qb\bgm.mp3",
  '-filter_complex',$fc,'-map','[vout]','-map','[aout]','-c:v','libx264','-preset','veryfast','-crf','20','-pix_fmt','yuv420p','-r','30000/1001',
  '-c:a','aac','-b:a','192k','-ar','48000','-ac','2','-t','25.46',"$qb\ending.mp4")
& $ff @a 2> "$qb\ending.err"
Mark ('ENDING_DONE size=' + (Get-Item "$qb\ending.mp4" -ErrorAction SilentlyContinue).Length)

# ---------- MAIN (1380s) ----------
$parts = @()
$parts += (Key 1 'k01'); $parts += (Key 2 'k02'); $parts += (Key 3 'k04'); $parts += (Key 4 'k05')
$parts += (Key 5 'k06'); $parts += (Key 6 'k08'); $parts += (Key 7 'k09')
$parts += '[k02]split=3[k02a][k02b][k02c]'
$parts += '[k06]split=2[k06a][k06b]'
$parts += '[k08]split=3[k08a][k08b][k08c]'
$segs = @(
  @('k01',0,30), @('k06a',30,210), @('k02a',210,240), @('k05',240,570),
  @('k08a',570,630), @('k09',630,660), @('k04',660,690), @('k08b',690,750),
  @('k02b',750,870), @('k06b',870,1260), @('k02c',1260,1320), @('k08c',1320,1380)
)
$prev = '0:v'; $vi = 0
foreach ($s in $segs) {
  $vi++
  $parts += "[$prev][$($s[0])]overlay=W-w-16:H-h-16:enable='between(t,$($s[1]),$($s[2]))'[v$vi]"
  $prev = "v$vi"
}
$subs = @(
  @('s01.txt',0,5.88), @('s02.txt',30,36.58), @('s03.txt',210,215.12), @('s04.txt',240,243.86),
  @('s05.txt',420,425.04), @('s06.txt',570,574.96), @('s07.txt',630,634.09), @('s08.txt',660,665.43),
  @('s09.txt',690,694.49), @('s10.txt',750,755.09), @('s11.txt',870,875.06), @('s12.txt',1080,1085.86),
  @('s13.txt',1260,1263.05), @('s14.txt',1320,1323.14)
)
$chain = ($subs | ForEach-Object { Sub $_[0] $_[1] $_[2] }) -join ','
$parts += "[$prev]$chain" + '[vout]'
$delays = @(0,30000,210000,240000,420000,570000,630000,660000,690000,750000,870000,1080000,1260000,1320000)
for ($i = 0; $i -lt 14; $i++) {
  $idx = 8 + $i
  $parts += "[$idx`:a]aresample=48000,adelay=$($delays[$i]):all=1[d$($i+1)]"
}
$parts += "[22:a]volume=0.20,aresample=48000,afade=t=in:st=0:d=2,afade=t=out:st=1375:d=5,atrim=0:1380[bgm]"
$mixIns = (1..14 | ForEach-Object { "[d$_]" }) -join ''
$parts += $mixIns + '[bgm]amix=inputs=15:normalize=0,apad,atrim=0:1380,aresample=48000[aout]'
$fc = $parts -join ';'
$ins = @('-nostdin','-y','-i',"$qb\base.mp4",
  '-i',"$qb\expr\anko-01-normal.png",'-i',"$qb\expr\anko-02-joy.png",'-i',"$qb\expr\anko-04-sad.png",
  '-i',"$qb\expr\anko-05-fun.png",'-i',"$qb\expr\anko-06-thinking.png",'-i',"$qb\expr\anko-08-fired-up.png",
  '-i',"$qb\expr\anko-09-surprised.png")
$nars = @('g01_open.mp3','g02_mulligan.mp3','g03_goodhand.mp3','g04_move1.mp3','g05_mu.mp3','g06_center.mp3','g07_surprise.mp3','g08_sad.mp3','g09_elepha.mp3','g10_winline.mp3','g11_careful.mp3','g12_target.mp3','g13_placed.mp3','g14_winfirm.mp3')
foreach ($n in $nars) { $ins += @('-i',"$qb\narration\$n") }
$ins += @('-stream_loop','-1','-i',"$qb\bgm.mp3")
$ins += @('-filter_complex',$fc,'-map','[vout]','-map','[aout]','-c:v','libx264','-preset','veryfast','-crf','20','-pix_fmt','yuv420p',
  '-c:a','aac','-b:a','192k','-ar','48000','-ac','2','-t','1380',"$qb\main.mp4")
& $ff @ins 2> "$qb\main.err"
Mark ('MAIN_DONE size=' + (Get-Item "$qb\main.mp4" -ErrorAction SilentlyContinue).Length)

# ---------- JOIN ----------
Set-Content -Path "$qb\concat.txt" -Value @("file '$qb\intro.mp4'","file '$qb\main.mp4'","file '$qb\ending.mp4'") -Encoding ASCII
& $ff -nostdin -y -f concat -safe 0 -i "$qb\concat.txt" -c copy "$qb\final_qb.mp4" 2> "$qb\join.err"
Mark ('JOIN_DONE size=' + (Get-Item "$qb\final_qb.mp4" -ErrorAction SilentlyContinue).Length)
Mark 'BUILD_ALL_DONE'
