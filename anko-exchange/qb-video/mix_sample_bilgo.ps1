# BGM mix sample for ビルゴ戦 — game audio + Pixelland at 0.20, A/B vs game audio only
# Run on ゆうな's PC via the PowerShell proxy (same route as build_qb*.ps1).
# Decides the open question in plan-bilgo.md / script-bilgo.md:
#   "今回はゲーム音声あり。BGMを重ねるかは仮合成で確認して決定 (前回実績 Pixelland 音量0.20)"
# Slice: base.mp4 600-630s (mid-game, game audio present, no narration placed there yet).
# Outputs (D:\Captures\qb2\): sample_bgm_on.mp4 / sample_bgm_off.mp4 — listen to both, keep the one she prefers.
$ErrorActionPreference = 'Continue'
$qb2 = 'D:\Captures\qb2'
$ff = 'C:\Users\tomok\AppData\Local\Microsoft\WinGet\Links\ffmpeg.exe'
$fp = 'C:\Users\tomok\AppData\Local\Microsoft\WinGet\Links\ffprobe.exe'
$bgm = 'D:\Captures\qb\bgm.mp3'   # Pixelland, already on the PC from the ヴァル戦 build
if (-not (Test-Path $bgm)) { Write-Output 'BGM_MISSING: D:\Captures\qb\bgm.mp3 がありません。先に qb-video/bgm/pixelland.mp3 を同名で置いてください。'; exit }
if (-not (Test-Path "$qb2\base.mp4")) { Write-Output 'BASE_MISSING: D:\Captures\qb2\base.mp4 がありません。'; exit }

# A: game audio + Pixelland 0.20
& $ff -nostdin -y -ss 600 -t 30 -i "$qb2\base.mp4" -stream_loop -1 -i $bgm `
  -filter_complex "[0:a]aresample=48000[game];[1:a]volume=0.20,aresample=48000,atrim=0:30[bg];[game][bg]amix=inputs=2:normalize=0[aout]" `
  -map 0:v -map "[aout]" -c:v copy -c:a aac -b:a 192k -ar 48000 -ac 2 "$qb2\sample_bgm_on.mp4" 2> "$qb2\sample_bgm_on.err"
# B: game audio only (same slice, for A/B comparison)
& $ff -nostdin -y -ss 600 -t 30 -i "$qb2\base.mp4" -map 0:v -map 0:a -c copy "$qb2\sample_bgm_off.mp4" 2> "$qb2\sample_bgm_off.err"

foreach ($f in @("$qb2\sample_bgm_on.mp4", "$qb2\sample_bgm_off.mp4")) {
  if (Test-Path $f) {
    Write-Output ("OK " + $f)
    & $fp -v error -show_entries format=duration,size -of default=noprint_wrappers=1 $f
  } else {
    Write-Output ("FAIL " + $f)
  }
}
Write-Output '聴き比べ: sample_bgm_on.mp4 (BGMあり) と sample_bgm_off.mp4 (ゲーム音のみ)。BGMありがうるさければ本編は BGMなし、気にならなければ Pixelland 0.20 で重ねる。'
