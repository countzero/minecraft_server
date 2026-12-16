#!/usr/bin/env bash
#
# Restores the network and SSH configuration the network role found and
# reboots. The role schedules it before every change and cancels it once the
# playbook has reconnected, so a change that cuts the box off takes itself back.
#
set -uo pipefail

BACKUP=/var/backups/network_undo

[ -f "${BACKUP}/pending" ] || exit 0

# The installer's copy holds the Wi-Fi passphrase.
install --mode=0600 "${BACKUP}/interfaces" /etc/network/interfaces
rm --force /etc/ssh/sshd_config.d/10-key_only.conf
if [ -f "${BACKUP}/10-key_only.conf" ]; then
    install --mode=0644 "${BACKUP}/10-key_only.conf" /etc/ssh/sshd_config.d/10-key_only.conf
fi

# Left in place, the marker would undo again after the reboot below.
rm --force "${BACKUP}/pending"
systemctl reboot
