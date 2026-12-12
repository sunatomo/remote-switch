# OCR trial: extract sample frames from base.mp4 and run Windows OCR (ja)
$ErrorActionPreference = 'Stop'
$ff = 'C:\Users\tomok\AppData\Local\Microsoft\WinGet\Links\ffmpeg.exe'
$base = 'D:\Captures\qb2\base.mp4'
$dir = 'D:\Captures\qb2\ocr'
New-Item -ItemType Directory -Force -Path $dir | Out-Null

# WinRT type loading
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

$times = @(25, 100, 400, 800, 1360)
foreach ($t in $times) {
    $frame = Join-Path $dir ("trial_{0}.jpg" -f $t)
    & $ff -nostdin -y -v error -ss $t -i $base -frames:v 1 -q:v 3 $frame
    Write-Host "=== t=$t ==="
    $lines = Invoke-Ocr $frame
    foreach ($l in $lines) {
        Write-Host ("[{0},{1} {2}x{3}] {4}" -f $l.x, $l.y, $l.w, $l.h, $l.text)
    }
}
Write-Host 'TRIAL DONE'
