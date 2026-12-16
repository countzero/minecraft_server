#!/usr/bin/env bash
#
# Hands every interface in /etc/network/interfaces except lo over to
# NetworkManager, which ignores the interfaces listed there. It runs as a
# transient unit, so it outlives the SSH session it interrupts.
#
set -euo pipefail

# systemd-run returns once this has started, so the task's result still has to
# reach the controller before the network goes down.
sleep 5

for interface in $(awk '$1 == "iface" && $2 != "lo" { print $2 }' /etc/network/interfaces); do
    ifdown --force "${interface}" || true
done

install --mode=0644 /var/lib/network_role/interfaces /etc/network/interfaces
systemctl restart NetworkManager.service
