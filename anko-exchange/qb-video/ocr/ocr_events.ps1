# OCR event log: 1fps frames from base.mp4 -> deduped screen-text events (JSONL)
# Output: D:\Captures\qb2\ocr\events.jsonl  (one JSON object per text-change event)
$ErrorActionPreference = 'Stop'
$ff = 'C:\Users\tomok\AppData\Local\Microsoft\WinGet\Links\ffmpeg.exe'
$base = 'D:\Captures\qb2\base.mp4'
$dir = 'D:\Captures\qb2\ocr'
$frames = Join-Path $dir 'frames'
New-Item -ItemType Directory -Force -Path $frames | Out-Null

Add-Type -Path "$env:SystemRoot\Microsoft.NET\Framework64\v4.0.30319\System.Runtime.WindowsRuntime.dll"
[Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime] | Out-Null
[Windows.Storage.FileAccessMode, Windows.Storage, ContentType = WindowsRuntime] | Out-Null
[Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics.Imaging, ContentType = WindowsRuntime] | Out-Null
[Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime] | Out-Null
[Windows.Globalization.Language, Windows.Globalization, ContentType = WindowsRuntime] | Out-Null

function Await-Op($op, $type) {
    $m = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
    } | Select-Object -First 1
    $t = $m.MakeGenericMethod($type).Invoke($null, @($op))
    $t.Wait(-1) | Out-Null
    return $t.Result
}

$lang = New-Object Windows.Globalization.Language('ja')
$engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromLanguage($lang)
if (-not $engine) { throw 'OcrEngine creation failed' }

function Invoke-Ocr([string]$path) {
    $file = Await-Op ([Windows.Storage.StorageFile]::GetFileFromPathAsync($path)) ([Windows.Storage.StorageFile])
    $stream = Await-Op ($file.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
    $decoder = Await-Op ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])
    $bitmap = Await-Op ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
    $result = Await-Op ($engine.RecognizeAsync($bitmap)) ([Windows.Media.Ocr.OcrResult])
    $lines = @()
    foreach ($line in $result.Lines) {
        $words = @($line.Words)
        if ($words.Count -eq 0) { continue }
        $minX = [double]::MaxValue; $minY = [double]::MaxValue; $maxX = 0.0; $maxY = 0.0
        foreach ($wd in $words) {
            $r = $wd.BoundingRect
            if ($r.X -lt $minX) { $minX = $r.X }
            if ($r.Y -lt $minY) { $minY = $r.Y }
            if (($r.X + $r.Width) -gt $maxX) { $maxX = $r.X + $r.Width }
            if (($r.Y + $r.Height) -gt $maxY) { $maxY = $r.Y + $r.Height }
        }
        $lines += [PSCustomObject]@{
            text = $line.Text
            x = [int]$minX; y = [int]$minY
            w = [int]($maxX - $minX); h = [int]($maxY - $minY)
        }
    }
    return $lines
}

# 1) extract 1fps frames, upscaled 2x for small-text OCR
Write-Host 'extracting frames...'
& $ff -nostdin -y -v error -i $base -vf 'fps=1,scale=2560:1440:flags=lanczos' -q:v 3 (Join-Path $frames 'f_%04d.jpg')
$files = Get-ChildItem $frames -Filter 'f_*.jpg' | Sort-Object Name
Write-Host ("frames: {0}" -f $files.Count)

# 2) OCR each frame; emit event only when the line-set changes
$out = Join-Path $dir 'events.jsonl'
Remove-Item $out -ErrorAction SilentlyContinue
$prevKey = $null
$events = 0
$sw = [System.Diagnostics.Stopwatch]::StartNew()
foreach ($f in $files) {
    $idx = [int]($f.BaseName -replace 'f_', '')
    $t = $idx - 1   # fps=1: f_0001 = t 0..1
    $lines = Invoke-Ocr $f.FullName
    # scale coords back to 1280x720 space
    foreach ($l in $lines) { $l.x = [int]($l.x / 2); $l.y = [int]($l.y / 2); $l.w = [int]($l.w / 2); $l.h = [int]($l.h / 2) }
    $key = ($lines | ForEach-Object { $_.text }) -join '|'
    if ($key -ne $prevKey) {
        $prevKey = $key
        $events++
        $obj = [PSCustomObject]@{ t = $t; lines = @($lines) }
        ($obj | ConvertTo-Json -Compress -Depth 4) | Add-Content -Path $out -Encoding UTF8
    }
    if ($idx % 200 -eq 0) { Write-Host ("{0}/{1} events={2} elapsed={3}s" -f $idx, $files.Count, $events, [int]$sw.Elapsed.TotalSeconds) }
}
Write-Host ("DONE events={0} elapsed={1}s" -f $events, [int]$sw.Elapsed.TotalSeconds)
Get-Item $out | Select-Object Name, Length
