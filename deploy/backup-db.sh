#!/usr/bin/env bash
# Back up the production SQLite database to a directory outside Docker.
# Takes a WAL-safe snapshot while the backend runs, checks it, then compresses it.
# Scheduled by deploy/systemd/cotton-db-backup.timer.
#
# Optional environment:
#   BACKUP_DIR            default: /var/backups/cotton
#   BACKUP_KEEP_DAYS      default: 30
#   BACKUP_KEEP_MIN       default: 10 (newest backups that are never deleted)
#   BACKUP_CONTAINER      default: cotton-backend-1
set -Eeuo pipefail
umask 077

DIR="${BACKUP_DIR:-/var/backups/cotton}"
KEEP_DAYS="${BACKUP_KEEP_DAYS:-30}"
KEEP_MIN="${BACKUP_KEEP_MIN:-10}"
CONTAINER="${BACKUP_CONTAINER:-cotton-backend-1}"

log() { printf '[db-backup] %s\n' "$*"; }
die() { log "ERROR: $*" >&2; exit 1; }

[[ "$KEEP_DAYS" =~ ^[0-9]+$ && "$KEEP_MIN" =~ ^[1-9][0-9]*$ ]] || die "invalid retention settings"
[ -d "$DIR" ] && [ -w "$DIR" ] || die "backup directory is missing or not writable: $DIR"

exec 9>"$DIR/.lock"
flock -n 9 || die "another backup is running"

name="cotton_backend_$(date -u +%Y%m%dT%H%M%SZ).db.gz"
partial="$DIR/.$name.partial"
trap 'rm -f "$partial"' EXIT

# Only the finished, checked snapshot is written to stdout.
docker exec -i "$CONTAINER" sh -s > "$partial" <<'IN' || die "snapshot failed"
set -eu
snap="$(mktemp /backups/snapshot.XXXXXX)"
trap 'rm -f "$snap" "$snap-wal" "$snap-shm" "$snap-journal"' EXIT
sqlite3 "$DB_PATH" ".timeout 15000" ".backup '$snap'" >&2
check="$(sqlite3 "$snap" 'PRAGMA integrity_check;')"
[ "$check" = ok ] || { echo "integrity check failed: $check" >&2; exit 1; }
# A readable but empty database must not count as a backup.
sqlite3 "$snap" 'SELECT count(*) FROM users;' > /dev/null
gzip -c "$snap"
IN

gzip -t "$partial" || die "compressed backup is damaged"
sync "$partial"
mv "$partial" "$DIR/$name"
log "created $DIR/$name ($(stat -c %s "$DIR/$name") bytes)"

# Names sort by time. Skip the newest KEEP_MIN, then delete what is too old.
find "$DIR" -maxdepth 1 -type f -name 'cotton_backend_*.db.gz' | sort -r | tail -n "+$((KEEP_MIN + 1))" |
  while IFS= read -r old; do
    if [ -n "$(find "$old" -mtime "+$KEEP_DAYS")" ]; then
      rm -f -- "$old"
      log "deleted $old (older than $KEEP_DAYS days)"
    fi
  done
