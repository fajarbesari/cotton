param(
  [Parameter(Mandatory=$true)][string]$BackupPath,
  [string]$DbPath = "cotton_backend.db",
  [switch]$Force
)

$ErrorActionPreference = "Stop"
if (!(Test-Path $BackupPath)) { throw "Backup not found: $BackupPath" }
if ((Test-Path $DbPath) -and -not $Force) {
  throw "Target DB exists: $DbPath. Use -Force to overwrite (STOP the server first)."
}

# Restore should be done with server stopped.
Copy-Item $BackupPath $DbPath -Force
# Remove WAL/SHM sidecars so SQLite doesn't mix old journal state with restored DB.
Remove-Item "$DbPath-wal" -Force -ErrorAction SilentlyContinue
Remove-Item "$DbPath-shm" -Force -ErrorAction SilentlyContinue

Write-Host "Restored $DbPath from $BackupPath"
Write-Host "Start the server only after restore completes."
