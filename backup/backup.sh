#!/usr/bin/env bash
# Incremental snapshots with rsync + hard links, keeping the last N copies.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/../config.env"

[[ $EUID -eq 0 ]] || { echo "Run with sudo"; exit 1; }

# Avoid two backups running at the same time
exec 9>/var/lock/sysadmin-backup.lock
flock -n 9 || { echo "Another backup is running"; exit 1; }

log() { echo "[$(date '+%F %T')] $*"; logger -t backup "$*"; }

timestamp="$(date +%Y-%m-%d_%H%M%S)"
dest="$BACKUP_DIR/$timestamp"
latest="$BACKUP_DIR/latest"
mkdir -p "$dest"

link_opt=()
[[ -d "$latest" ]] && link_opt=(--link-dest="$latest")

log "Backup started -> $dest"
# shellcheck disable=SC2086  # BACKUP_SOURCES is a list of paths on purpose
rsync -aR --delete "${link_opt[@]}" $BACKUP_SOURCES "$dest/"

ln -sfn "$dest" "$latest"
log "Backup finished: $(du -sh "$dest" | cut -f1)"

# Rotation: keep only the newest KEEP_SNAPSHOTS copies
mapfile -t old < <(find "$BACKUP_DIR" -mindepth 1 -maxdepth 1 -type d -name '20*' | sort | head -n -"$KEEP_SNAPSHOTS")
for dir in "${old[@]}"; do
  rm -rf "$dir"
  log "Deleted old snapshot: $dir"
done
