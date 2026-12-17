# Лаг реплікації: кожні -Interval секунд знімає pg_stat_replication на master у CSV.
# write/flush/replay_lag – час від локального flush WAL до підтвердження репліки (NULL, коли записів немає).
# Використання: powershell -File scripts/replmon.ps1 -Out reports\replication\load-repl.csv
param(
  [Parameter(Mandatory = $true)][string]$Out,
  [int]$Interval = 5,
  [string]$Master = 'repl_db'
)
$dir = Split-Path -Parent $Out
if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
'time,application_name,state,sync_state,lag_bytes,write_lag_ms,flush_lag_ms,replay_lag_ms' | Out-File -Encoding ascii $Out
$sql = "select application_name, state, sync_state, pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn)::bigint, round(extract(epoch from write_lag)*1000)::int, round(extract(epoch from flush_lag)*1000)::int, round(extract(epoch from replay_lag)*1000)::int from pg_stat_replication order by 1"
while ($true) {
  $t = Get-Date -Format 'yyyy-MM-ddTHH:mm:ss'
  # запит передається через stdin: так не потрібно екранувати лапки при виклику docker із PowerShell
  $rows = $sql | docker exec -i $Master sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At -F ","' 2>$null
  foreach ($r in $rows) { if ($r) { Add-Content -Encoding ascii -Path $Out -Value "$t,$r" } }
  Start-Sleep -Seconds $Interval
}
