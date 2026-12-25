param(
  [Parameter(Mandatory=$true)][string]$BackupPath,
  [string]$DbPath = "cotton_backend.db",
  [switch]$Force
)

$ErrorActionPreference = "Stop"

$resolvedBackup = Resolve-Path -LiteralPath $BackupPath -ErrorAction SilentlyContinue
if (-not $resolvedBackup) { throw "Backup not found: $BackupPath" }
$backupFullPath = $resolvedBackup.Path

$dbParent = Split-Path -Parent $DbPath
if ($dbParent -and !(Test-Path -LiteralPath $dbParent)) {
  New-Item -ItemType Directory -Force -Path $dbParent | Out-Null
}

if ((Test-Path -LiteralPath $DbPath) -and -not $Force) {
  throw "Target DB exists: $DbPath. Use -Force to overwrite (STOP the server first)."
}

# Restore should be done with server stopped.
Copy-Item -LiteralPath $backupFullPath -Destination $DbPath -Force
# Remove WAL/SHM sidecars so SQLite doesn't mix old journal state with restored DB.
Remove-Item -LiteralPath "$DbPath-wal" -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath "$DbPath-shm" -Force -ErrorAction SilentlyContinue

if (!(Test-Path -LiteralPath $DbPath)) { throw "Restore failed: $DbPath not found after copy" }
Write-Host "Restored $DbPath from $backupFullPath"
Write-Host "Start the server only after restore completes."
