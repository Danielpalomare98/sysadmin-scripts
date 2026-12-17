#!/usr/bin/env bash
# Checks disk, RAM, CPU temperature and services. Sends a Telegram alert
# only when the list of problems changes (no spam every 5 minutes).
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/../config.env"
STATE_FILE="/var/tmp/sysadmin-monitor.state"

send_telegram() {
  [[ -n "$TELEGRAM_TOKEN" && -n "$TELEGRAM_CHAT_ID" ]] || return 0
  curl -fsS --max-time 10 -X POST \
    "https://api.telegram.org/bot${TELEGRAM_TOKEN}/sendMessage" \
    -d chat_id="$TELEGRAM_CHAT_ID" --data-urlencode text="$1" >/dev/null
}

alerts=()

disk=$(df --output=pcent / | tail -1 | tr -dc '0-9')
(( disk > DISK_MAX )) && alerts+=("💾 Disk at ${disk}% (max ${DISK_MAX}%)")

mem=$(free | awk '/Mem:/ {printf "%d", ($2-$7)*100/$2}')
(( mem > MEM_MAX )) && alerts+=("🧠 RAM at ${mem}% (max ${MEM_MAX}%)")

temp=$(( $(cat /sys/class/thermal/thermal_zone0/temp) / 1000 ))
(( temp > TEMP_MAX )) && alerts+=("🌡️ CPU at ${temp}°C (max ${TEMP_MAX}°C)")

for svc in $SERVICES; do
  systemctl is-active --quiet "$svc" || alerts+=("❌ Service $svc is down")
done

echo "Disk ${disk}% | RAM ${mem}% | CPU ${temp}°C | alerts: ${#alerts[@]}"

current="$(printf '%s\n' "${alerts[@]}")"
previous="$(cat "$STATE_FILE" 2>/dev/null || true)"

if [[ "$current" != "$previous" ]]; then
  if (( ${#alerts[@]} > 0 )); then
    send_telegram "⚠️ $(hostname): problems detected
$current"
  else
    send_telegram "✅ $(hostname): everything is OK again"
  fi
  printf '%s' "$current" > "$STATE_FILE"
fi

(( ${#alerts[@]} == 0 ))
