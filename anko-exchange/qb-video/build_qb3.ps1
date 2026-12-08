$ErrorActionPreference = 'Continue'
$qb = 'D:\Captures\qb'
$ff = 'C:\Users\tomok\AppData\Local\Microsoft\WinGet\Links\ffmpeg.exe'
$fp = 'C:\Users\tomok\AppData\Local\Microsoft\WinGet\Links\ffprobe.exe'
$font = 'C\:/Windows/Fonts/YuGothB.ttc'
function Sub($file, $a, $b) {
  return "drawtext=fontfile='$font':textfile='D\:/Captures/qb/subs/$file':fontsize=30:fontcolor=white:borderw=2:bordercolor=black:box=1:boxcolor=black@0.55:boxborderw=12:x=(w-text_w)/2:y=h-72:enable='between(t,$a,$b)'"
}
function Key($idx, $lbl) {
  return "[$idx`:v]chromakey=0x01F92A:0.22:0.08,despill=type=green,scale=300:300,format=yuva420p[$lbl]"
}
$parts = @()
$parts += (Key 1 'k01'); $parts += (Key 2 'k02'); $parts += (Key 3 'k04'); $parts += (Key 4 'k05')
$parts += (Key 5 'k06'); $parts += (Key 6 'k08'); $parts += (Key 7 'k09')
$parts += '[k02]split=3[k02a][k02b][k02c]'
$parts += '[k06]split=2[k06a][k06b]'
$parts += '[k08]split=3[k08a][k08b][k08c]'
$segs = @(
  @('k01',0,30), @('k06a',30,130), @('k02a',130,165), @('k05',165,322),
  @('k08a',322,382), @('k09',382,397), @('k04',397,437), @('k08b',437,462),
  @('k02b',462,502), @('k06b',502,584), @('k02c',584,612), @('k08c',612,632)
)
$prev = '0:v'; $vi = 0
foreach ($s in $segs) {
  $vi++
  $parts += "[$prev][$($s[0])]overlay=W-w-16:H-h-16:enable='between(t,$($s[1]),$($s[2]))'[v$vi]"
  $prev = "v$vi"
}
$subs = @(
  @('s01.txt',0,5.88), @('s02.txt',30,36.58), @('s03.txt',130,135.12), @('s04.txt',165,168.86),
  @('s05.txt',230,235.04), @('s06.txt',322,326.96), @('s07.txt',382,386.09), @('s08.txt',397,402.43),
  @('s09.txt',437,441.49), @('s10.txt',462,467.09), @('s11.txt',502,507.06), @('s12.txt',527,532.86),
  @('s13.txt',584,587.05), @('s14.txt',612,615.14)
)
$chain = ($subs | ForEach-Object { Sub $_[0] $_[1] $_[2] }) -join ','
$parts += "[$prev]$chain" + '[vout]'
$delays = @(0,30000,130000,165000,230000,322000,382000,397000,437000,462000,502000,527000,584000,612000)
for ($i = 0; $i -lt 14; $i++) {
  $idx = 8 + $i
  $parts += "[$idx`:a]aresample=48000,adelay=$($delays[$i]):all=1[d$($i+1)]"
}
$parts += "[22:a]volume=0.20,aresample=48000,afade=t=in:st=0:d=2,afade=t=out:st=627:d=5,atrim=0:632[bgm]"
$mixIns = (1..14 | ForEach-Object { "[d$_]" }) -join ''
$parts += $mixIns + '[bgm]amix=inputs=15:normalize=0,apad,atrim=0:632,aresample=48000[aout]'
$fc = $parts -join ';'
$ins = @('-nostdin','-y','-i',"$qb\main_video.mp4",
  '-i',"$qb\expr\anko-01-normal.png",'-i',"$qb\expr\anko-02-joy.png",'-i',"$qb\expr\anko-04-sad.png",
  '-i',"$qb\expr\anko-05-fun.png",'-i',"$qb\expr\anko-06-thinking.png",'-i',"$qb\expr\anko-08-fired-up.png",
  '-i',"$qb\expr\anko-09-surprised.png")
$nars = @('g01_open.mp3','g02_mulligan.mp3','g03_goodhand.mp3','g04_move1.mp3','g05_mu.mp3','g06_center.mp3','g07_surprise.mp3','g08_sad.mp3','g09_elepha.mp3','g10_winline.mp3','g11_careful.mp3','g12_target.mp3','g13_placed.mp3','g14_winfirm.mp3')
foreach ($n in $nars) { $ins += @('-i',"$qb\narration\$n") }
$ins += @('-stream_loop','-1','-i',"$qb\bgm.mp3")
$ins += @('-filter_complex',$fc,'-map','[vout]','-map','[aout]','-c:v','libx264','-preset','veryfast','-crf','20','-pix_fmt','yuv420p',
  '-c:a','aac','-b:a','192k','-ar','48000','-ac','2','-t','632',"$qb\main2.mp4")
& $ff @ins 2> "$qb\test.err"
if (Test-Path "$qb\main2.mp4") {
  Write-Output 'MAIN2_OK'
  & $fp -v error -show_entries format=duration,size -of default=noprint_wrappers=1 "$qb\main2.mp4"
  Set-Content -Path "$qb\concat2.txt" -Value @("file '$qb\intro.mp4'","file '$qb\main2.mp4'","file '$qb\ending.mp4'") -Encoding ASCII
  & $ff -nostdin -y -f concat -safe 0 -i "$qb\concat2.txt" -c copy "$qb\final_qb_cut.mp4" 2> "$qb\join2.err"
  Write-Output 'JOIN_OK'
  & $fp -v error -show_entries format=duration,size -show_entries stream=codec_type,codec_name,width,height -of default=noprint_wrappers=1 "$qb\final_qb_cut.mp4"
} else {
  Write-Output 'MAIN2_FAIL'
  Get-Content "$qb\test.err" -Tail 15
}
