#!/usr/bin/env bash
#
# Reboots the machine when an update needs it and nothing would be interrupted.
# A check that fails skips the night.
#
set -euo pipefail

skip() {
    echo "No reboot: $1."
    exit 0
}

NEWEST_KERNEL=$(linux-version list | linux-version sort | tail --lines=1)

if [ ! -f /run/reboot-required ] && [ "$(uname --kernel-release)" = "${NEWEST_KERNEL}" ]; then
    skip "no update needs one"
fi

[ ! -f /var/backups/network_undo/pending ] || skip "a network change is pending"

# is-active fails for a oneshot unit that is still running.
for UNIT in apt-daily.service apt-daily-upgrade.service nas_backup.service; do
    case "$(systemctl show --property=ActiveState --value "${UNIT}")" in
        inactive | failed) ;;
        *) skip "${UNIT} is running" ;;
    esac
done

# The backup container's tar shows up among the host's processes.
! pgrep --exact tar > /dev/null || skip "a world backup is being written"

PLAYERS=$(timeout 30 docker compose --project-directory /srv/minecraft_server exec -T minecraft rcon-cli list) \
    || skip "the server did not answer"
[[ "${PLAYERS}" == *"There are 0 of a max of "* ]] || skip "a player is online"

echo "Rebooting for an update."
systemctl reboot
