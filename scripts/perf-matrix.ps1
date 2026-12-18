# Серія вимірювань: для кожного режиму реплікації піднімає стенд з нуля, запускає Load (k6) із моніторингом
# ресурсів і лагу реплікації, після тесту порівнює вміст master і реплік.
# Використання (з кореня проєкту): powershell -File scripts/perf-matrix.ps1 [-Plan 'A:baseline,A:logical,...'] [-K6 path\to\k6.exe]
#   A = Load з паузами як у лабораторній 2 (THINK_SCALE=1, ≈ 355 запитів/с при 1000 VU),
#   B = той самий сценарій у 2,5 раза частіше (THINK_SCALE=0.4, ≈ 900 запитів/с): навантаження ближче до насичення.
param(
  [string]$Plan = 'A:baseline,A:logical,A:physical,A:sync,B:baseline,B:logical,B:physical,B:sync,B:physical2,B:pgcat,B:baseline',
  [string]$K6 = $(if ($env:K6) { $env:K6 } else { 'k6' }),
  [string]$Tag = '',     # суфікс назви каталогу результатів (для повторного проходу: -Tag _p2)
  [int]$Peak = 1000, [int]$RampMin = 1, [int]$HoldMin = 3, [int]$DownMin = 1
)
$root = Split-Path -Parent $PSScriptRoot
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()   # node друкує UTF-8
$OutputEncoding = [System.Text.UTF8Encoding]::new()
Set-Location $root
Add-Type -Namespace Win -Name Power -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint f);'
[void][Win.Power]::SetThreadExecutionState([uint32]2147483649)   # не даємо системі заснути на час серії
$think = @{ A = '1'; B = '0.4' }
$nodes = @{
  baseline = @('repl_db'); logical = @('repl_db', 'repl_replica'); physical = @('repl_db', 'repl_replica1');
  sync = @('repl_db', 'repl_replica1'); physical2 = @('repl_db', 'repl_replica1', 'repl_replica2');
  pgcat = @('repl_db', 'repl_replica1', 'repl_replica2'); 'pgcat-apply-all' = @('repl_db', 'repl_replica1', 'repl_replica2')
}
$seen = @{}
$log = Join-Path $root 'tests\performance-tests\reports\replication\matrix.log'
New-Item -ItemType Directory -Force (Split-Path $log) | Out-Null
function Log($m) { $l = (Get-Date -Format 'yyyy-MM-ddTHH:mm:ss') + ' ' + $m; Add-Content -Encoding utf8 $log $l; Write-Host $l }
try {
  foreach ($item in ($Plan -split ',')) {
    $load, $mode = $item -split ':'
    $n = 1 + [int]$seen["$load$mode"]; $seen["$load$mode"] = $n
    $label = "$load-$mode$Tag" + $(if ($n -gt 1) { "-run$n" } else { '' })
    $dir = "reports/replication/$label"
    Log "== ${label}: підіймаю режим $mode"
    node scripts/mode.mjs $mode | Out-Null
    if ($LASTEXITCODE) { Log "ПОМИЛКА mode.mjs $mode"; continue }
    Start-Sleep -Seconds 10
    Log "== ${label}: k6 load (VU=$Peak, THINK_SCALE=$($think[$load]), $RampMin+$HoldMin+$DownMin хв)"
    & powershell -NoProfile -File scripts/run-perf.ps1 -Test load -Docker -K6 $K6 -ReportDir $dir `
      -K6Args "-e PEAK_VUS=$Peak -e RAMP_MINUTES=$RampMin -e HOLD_MINUTES=$HoldMin -e DOWN_MINUTES=$DownMin -e THINK_SCALE=$($think[$load])"
    Start-Sleep -Seconds 10   # реплікація «догнала» master
    $cmp = & node scripts/compare-db.mjs @($nodes[$mode]) 2>&1
    $cmp | Out-File -Encoding utf8 (Join-Path $root "tests\performance-tests\$dir\compare.txt")
    Log "== ${label}: $($cmp[-1])"
  }
} finally {
  [void][Win.Power]::SetThreadExecutionState([uint32]2147483648)
}
Log 'серію завершено'
