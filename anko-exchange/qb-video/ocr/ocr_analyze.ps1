# Analyze events.jsonl: extract dialogue-region events and digit/score events
$ErrorActionPreference = 'Stop'
$path = 'D:\Captures\qb2\ocr\events.jsonl'
$events = Get-Content $path -Encoding UTF8 | ForEach-Object { $_ | ConvertFrom-Json }
Write-Host ("total events: {0}" -f $events.Count)

# Dialogue region (from trial coords): x 350-1000, y 500-680
Write-Host '--- DIALOGUE EVENTS (y 500-680, x 350-1000) ---'
$prev = ''
foreach ($e in $events) {
    $dlg = @($e.lines | Where-Object { $_.y -ge 500 -and $_.y -le 680 -and $_.x -ge 350 -and $_.x -le 1000 })
    if ($dlg.Count -eq 0) { continue }
    $txt = ($dlg | ForEach-Object { $_.text }) -join ' / '
    if ($txt -ne $prev) {
        $prev = $txt
        Write-Host ("t={0}  {1}" -f $e.t, $txt)
    }
}

# Digit-bearing lines anywhere (scores, counts)
Write-Host '--- DIGIT EVENTS ---'
$prev = ''
foreach ($e in $events) {
    $dig = @($e.lines | Where-Object { $_.text -match '[0-9]' })
    if ($dig.Count -eq 0) { continue }
    $txt = ($dig | ForEach-Object { "[{0},{1}]{2}" -f $_.x, $_.y, $_.text }) -join ' '
    if ($txt -ne $prev) {
        $prev = $txt
        Write-Host ("t={0}  {1}" -f $e.t, $txt)
    }
}
Write-Host 'ANALYZE DONE'
