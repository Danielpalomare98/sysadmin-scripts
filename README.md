# 🛠️ sysadmin-scripts

![CI](https://github.com/Danielpalomare98/sysadmin-scripts/actions/workflows/ci.yml/badge.svg)

Bash scripts I use to administer my **Raspberry Pi 5 (Debian 12)** home server:

| Script | What it does |
|---|---|
| [`backup/backup.sh`](backup/backup.sh) | Incremental snapshots with `rsync` and hard links, with automatic rotation |
| [`monitor/monitor.sh`](monitor/monitor.sh) | Checks disk, RAM, CPU temperature and services, and sends **Telegram alerts** |
| [`users/create-users.sh`](users/create-users.sh) | Creates Linux users in bulk from a CSV file, with random passwords |

All scripts are written defensively (`set -euo pipefail`), are safe to run more than once and are checked with **ShellCheck** on every push.

## Requirements

- Debian / Raspberry Pi OS (or any Linux with `systemd`)
- `bash`, `rsync`, `curl`, `cron`
- A Telegram bot for the alerts (optional)

```bash
sudo apt install -y git rsync curl
```

## Installation

```bash
git clone https://github.com/Danielpalomare98/sysadmin-scripts.git
cd sysadmin-scripts
cp config.env.example config.env
chmod 600 config.env      # it will contain the Telegram token
nano config.env
```

All settings live in `config.env` (git-ignored). Only `config.env.example` is committed.

---

## 💾 Backup – `backup/backup.sh`

Creates a dated snapshot of the configured folders every time it runs.

- **Incremental with hard links** (`rsync --link-dest`): files that did not change are not copied again, they are hard-linked to the previous snapshot. Every snapshot is a full, browsable copy, but 7 snapshots take little more space than one.
- **Rotation**: keeps only the newest `KEEP_SNAPSHOTS` copies.
- **Lock file** (`flock`): two backups can never run at the same time.
- **Logs** to the terminal and to the system log (`journalctl -t backup`).

```bash
sudo ./backup/backup.sh
```

Example output:

```
[2026-12-15 12:49:01] Backup started -> /srv/backups/2026-12-15_124901
[2026-12-15 12:49:11] Backup finished: 537M
```

Snapshot layout:

```
/srv/backups/
├── 2026-12-15_124901/   # full snapshot
├── 2026-12-16_033001/   # full snapshot (unchanged files are hard links)
└── latest -> 2026-12-16_033001
```

| Setting | Default | Meaning |
|---|---|---|
| `BACKUP_SOURCES` | `/etc /var/lib/jellyfin /home` | Folders to back up |
| `BACKUP_DIR` | `/srv/backups` | Where snapshots are stored (ideally an external USB disk) |
| `KEEP_SNAPSHOTS` | `7` | How many snapshots to keep |

**Restore** a file or folder by copying it back from any snapshot:

```bash
sudo rsync -a /srv/backups/latest/etc/nginx/ /etc/nginx/
```

---

## 📊 Monitor – `monitor/monitor.sh`

Checks the health of the server and sends a Telegram message when something goes wrong.

- Disk usage of `/`, RAM usage and CPU temperature against configurable limits
- Status of the services listed in `SERVICES` (`systemctl is-active`)
- **No spam**: it only sends a message when the list of problems **changes**, plus a "everything is OK again" message when they are solved
- Exit code `1` when there are problems, so it can be used by other tools

```bash
./monitor/monitor.sh
```

Example output:

```
Disk 31% | RAM 24% | CPU 48°C | alerts: 0
```

Example Telegram alert:

```
⚠️ raspberrypi: problems detected
💾 Disk at 91% (max 85%)
❌ Service jellyfin is down
```

| Setting | Default | Meaning |
|---|---|---|
| `DISK_MAX` | `85` | Max % of disk used on `/` |
| `MEM_MAX` | `90` | Max % of RAM used |
| `TEMP_MAX` | `70` | Max CPU temperature in °C |
| `SERVICES` | `nginx jellyfin ssh` | Services that must be running |
| `TELEGRAM_TOKEN` | – | Bot token from [@BotFather](https://t.me/BotFather) |
| `TELEGRAM_CHAT_ID` | – | Your chat id |

<details>
<summary>How to set up the Telegram bot</summary>

1. In Telegram, talk to **@BotFather**, send `/newbot` and copy the token.
2. Send any message to your new bot.
3. Put the token in `config.env` and get your chat id:
   ```bash
   source config.env
   curl -s "https://api.telegram.org/bot${TELEGRAM_TOKEN}/getUpdates" | grep -o '"chat":{"id":[0-9-]*'
   ```
4. Put that number in `TELEGRAM_CHAT_ID`.

</details>

---

## 👥 Users – `users/create-users.sh`

Creates Linux users in bulk from a CSV file.

- Creates the group if it does not exist
- Generates a **random password** for each user and **forces a change at first login** (`chage -d 0`)
- Saves the initial passwords in `/root/credentials-<date>.txt`, readable only by root
- **Idempotent**: existing users are skipped, so the script can be run again safely
- Validates usernames and supports a **`--dry-run`** mode

CSV format ([`users/users.example.csv`](users/users.example.csv)):

```csv
username,fullname,group
alumno01,Ana Garcia,students
alumno02,Marc Ferrer,students
profe01,Laura Pons,teachers
```

```bash
cp users/users.example.csv users/users.csv     # edit with real users (git-ignored)
sudo ./users/create-users.sh users/users.csv --dry-run
sudo ./users/create-users.sh users/users.csv
```

Example output:

```
✔ Created alumno01 (Ana Garcia) in group students
✔ Created alumno02 (Marc Ferrer) in group students
✔ Created profe01 (Laura Pons) in group teachers
Initial passwords saved in /root/credentials-20261217-1230.txt (root only)
Summary: 3 created, 0 skipped
```

---

## ⏰ Scheduled tasks (cron)

Added with `sudo crontab -e`:

| When | Task |
|---|---|
| Every day at 03:30 | `backup/backup.sh >> /var/log/sysadmin-backup.log 2>&1` |
| Every 10 minutes | `monitor/monitor.sh >> /var/log/sysadmin-monitor.log 2>&1` |

```
30 3 * * *    /home/<user>/sysadmin-scripts/backup/backup.sh >> /var/log/sysadmin-backup.log 2>&1
*/10 * * * *  /home/<user>/sysadmin-scripts/monitor/monitor.sh >> /var/log/sysadmin-monitor.log 2>&1
```

## 🔒 Security

- `config.env` (Telegram token), `users/users.csv` (real users) and the generated passwords are **never committed** (see [`.gitignore`](.gitignore)).
- `config.env` has `600` permissions.
- Initial passwords are stored only in `/root`, with `600` permissions, and must be changed at first login.

## ✅ Continuous integration

Every push runs [ShellCheck](https://www.shellcheck.net/) on all scripts with GitHub Actions ([`ci.yml`](.github/workflows/ci.yml)).

## Related

- [homelab](https://github.com/Danielpalomare98/homelab): the Raspberry Pi server these scripts run on (Nginx + Jellyfin + Tailscale).
