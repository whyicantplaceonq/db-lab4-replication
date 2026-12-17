# Вибірка ресурсів усіх контейнерів проєкту (docker stats) кожні -Interval секунд у CSV (довгий формат).
# Використання: powershell -File scripts/dockermon.ps1 -Out reports\replication\load-dockerstats.csv
param(
  [Parameter(Mandatory = $true)][string]$Out,
  [int]$Interval = 5,
  [string]$Filter = 'repl_'
)
$inv = [System.Globalization.CultureInfo]::InvariantCulture
function ToMB($s) {
  # "123.4MiB", "1.2GiB", "800KiB"
  if ($s -match '^([\d\.]+)\s*(KiB|MiB|GiB|B)') {
    $v = [double]::Parse($Matches[1], $inv)
    switch ($Matches[2]) { 'KiB' { $v / 1024 } 'MiB' { $v } 'GiB' { $v * 1024 } default { $v / 1MB } }
  } else { 0 }
}
$dir = Split-Path -Parent $Out
if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
'time,container,cpu_pct,mem_mb' | Out-File -Encoding ascii $Out
while ($true) {
  $t = Get-Date -Format 'yyyy-MM-ddTHH:mm:ss'
  $rows = docker stats --no-stream --format '{{.Name}};{{.CPUPerc}};{{.MemUsage}}' 2>$null | Where-Object { $_ -like "$Filter*" }
  foreach ($r in $rows) {
    $f = $r -split ';'
    if ($f.Count -ge 3) {
      $cpu = [double]::Parse(($f[1] -replace '%', ''), $inv)
      $mem = ToMB (($f[2] -split '/')[0].Trim())
      Add-Content -Encoding ascii -Path $Out -Value ("$t,$($f[0])," + $cpu.ToString('F1', $inv) + ',' + $mem.ToString('F1', $inv))
    }
  }
  Start-Sleep -Seconds $Interval
}
