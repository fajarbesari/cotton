param(
  [string]$DbPath = "cotton_backend.db",
  [string]$OutDir = "backups"
)

$ErrorActionPreference = "Stop"
if (!(Test-Path $DbPath)) { throw "DB not found: $DbPath" }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$ts = Get-Date -Format "yyyyMMdd-HHmmss"
$dest = Join-Path $OutDir ("cotton-backend-$ts.db")

# Prefer sqlite3 .backup for a consistent snapshot (WAL-safe).
$sqlite3 = Get-Command sqlite3 -ErrorAction SilentlyContinue
if ($sqlite3) {
  & $sqlite3.Source $DbPath ".backup '$dest'"
} else {
  # Fallback: copy main DB file only (best when server is stopped/quiesced).
  Copy-Item $DbPath $dest -Force
  Write-Warning "sqlite3 not found; copied DB file only. Stop the server or use sqlite3 .backup for a consistent WAL snapshot."
}

Write-Host "Backup created: $dest"
