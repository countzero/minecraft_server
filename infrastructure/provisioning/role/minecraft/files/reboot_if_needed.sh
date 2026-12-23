#!/usr/bin/env bash
#
# Reboots the machine when an update needs it and nothing would be interrupted.
# A check that fails skips the day.
#
set -euo pipefail

skip() {
    echo "No reboot: $1."
    exit 0
}

# Every boot clears the file. Comparing the running kernel with the newest one
# would reboot every day if the machine kept booting an older one.
[ -f /run/reboot-required ] || skip "no update needs one"

[ ! -f /var/backups/network_undo/pending ] || skip "a network change is pending"

# is-active fails for a oneshot unit that is still running.
for UNIT in apt-daily.service apt-daily-upgrade.service nas_backup.service; do
    case "$(systemctl show --property=ActiveState --value "${UNIT}")" in
        inactive | failed) ;;
        *) skip "${UNIT} is running" ;;
    esac
done

# The backup container's tar shows up among the host's processes. Only status 1
# says that none runs; a higher one is an error of pgrep itself.
STATUS=0
pgrep --exact tar > /dev/null || STATUS=$?
[ "${STATUS}" -eq 1 ] || skip "a world backup is being written, or pgrep failed"

PLAYERS=$(timeout 30 docker compose --project-directory /srv/minecraft_server exec -T minecraft rcon-cli list) \
    || skip "the server did not answer"
[[ "${PLAYERS}" == *"There are 0 of a max of "* ]] || skip "a player is online"

echo "Rebooting for an update."
systemctl reboot
