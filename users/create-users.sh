#!/usr/bin/env bash
# Creates users from a CSV (username,fullname,group) with a random password
# that must be changed at first login. Use --dry-run to only show what it would do.
set -euo pipefail

usage() { echo "Usage: sudo $0 <file.csv> [--dry-run]"; exit 1; }
[[ $# -ge 1 ]] || usage
CSV="$1"
DRY_RUN=false
[[ "${2:-}" == "--dry-run" ]] && DRY_RUN=true

[[ -f "$CSV" ]] || { echo "File not found: $CSV"; exit 1; }
[[ $EUID -eq 0 ]] || { echo "Run with sudo"; exit 1; }

CREDS="/root/credentials-$(date +%Y%m%d-%H%M).txt"
created=0; skipped=0

while IFS=, read -r username fullname group; do
  # Skip header, empty lines and comments
  [[ -z "$username" || "$username" == "username" || "$username" == \#* ]] && continue

  if [[ ! "$username" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; then
    echo "✘ Invalid username: $username"; skipped=$((skipped + 1)); continue
  fi
  if id "$username" &>/dev/null; then
    echo "- $username already exists, skipped"; skipped=$((skipped + 1)); continue
  fi

  if $DRY_RUN; then
    echo "[dry-run] would create $username ($fullname) in group $group"
    continue
  fi

  getent group "$group" >/dev/null || groupadd "$group"
  useradd -m -s /bin/bash -c "$fullname" -G "$group" "$username"

  password="$(openssl rand -base64 12)"
  echo "$username:$password" | chpasswd
  chage -d 0 "$username"   # force password change at first login

  echo "$username,$password" >> "$CREDS"
  echo "✔ Created $username ($fullname) in group $group"
  created=$((created + 1))
done < "$CSV"

if [[ -f "$CREDS" ]]; then
  chmod 600 "$CREDS"
  echo "Initial passwords saved in $CREDS (root only)"
fi
echo "Summary: $created created, $skipped skipped"
