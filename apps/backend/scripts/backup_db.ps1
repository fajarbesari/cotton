param(
  [string]$DbPath = "cotton_backend.db",
  [string]$OutDir = "backups"
)

$ErrorActionPreference = "Stop"

$resolvedDb = Resolve-Path -LiteralPath $DbPath -ErrorAction SilentlyContinue
if (-not $resolvedDb) { throw "DB not found: $DbPath" }
$dbFullPath = $resolvedDb.Path

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$outFullDir = (Resolve-Path -LiteralPath $OutDir).Path
$ts = Get-Date -Format "yyyyMMdd-HHmmss"
$dest = Join-Path $outFullDir ("cotton-backend-$ts.db")

if ([string]::Equals($dbFullPath, $dest, [System.StringComparison]::OrdinalIgnoreCase)) {
  throw "Backup destination must differ from source DB."
}

# Prefer sqlite3 .backup for a consistent snapshot (WAL-safe).
$sqlite3 = Get-Command sqlite3 -ErrorAction SilentlyContinue
if ($sqlite3) {
  & $sqlite3.Source $dbFullPath ".backup '$dest'"
  if ($LASTEXITCODE -ne 0) {
    throw "sqlite3 .backup failed with exit code $LASTEXITCODE"
  }
} else {
  # Fallback: copy main DB file only (best when server is stopped/quiesced).
  Copy-Item -LiteralPath $dbFullPath -Destination $dest -Force
  Write-Warning "sqlite3 not found; copied DB file only. Stop the server or use sqlite3 .backup for a consistent WAL snapshot."
}

if (!(Test-Path -LiteralPath $dest)) { throw "Backup was not created: $dest" }
Write-Host "Backup created: $dest"
