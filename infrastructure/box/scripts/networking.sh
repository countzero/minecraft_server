#!/usr/bin/env bash
#
# Names the network cards eth0, eth1, … in PCI order. A predictable name
# depends on the card's PCI slot, which differs between the build and the
# Vagrantfile, and the installer wrote the build's name into
# /etc/network/interfaces, so the first card would come up without DHCP.
#
set -euo pipefail

sed --in-place 's/^GRUB_CMDLINE_LINUX=.*/GRUB_CMDLINE_LINUX="net.ifnames=0"/' /etc/default/grub
sed --in-place 's/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=1/' /etc/default/grub
update-grub

cat > /etc/network/interfaces <<'EOF'
source /etc/network/interfaces.d/*

auto lo
iface lo inet loopback

allow-hotplug eth0
iface eth0 inet dhcp
EOF
