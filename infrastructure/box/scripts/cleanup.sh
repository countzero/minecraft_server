#!/usr/bin/env bash
#
# Leaves nothing in the image that must differ between machines, as the box is
# public: every VM made from it gets its own SSH host keys and machine-id at
# its first boot. Password logins end here; Packer's session is the last one.
#
set -euo pipefail

# The key generation goes before ssh.service's own configuration test, which
# fails without host keys.
mkdir --parents /etc/systemd/system/ssh.service.d
cat > /etc/systemd/system/ssh.service.d/regenerate_host_keys.conf <<'EOF'
[Service]
ExecStartPre=
ExecStartPre=/usr/bin/ssh-keygen -A
ExecStartPre=/usr/sbin/sshd -t
EOF
rm --force /etc/ssh/ssh_host_*

printf 'PasswordAuthentication no\n' > /etc/ssh/sshd_config.d/10-key_only.conf

truncate --size=0 /etc/machine-id
rm --force /var/lib/dbus/machine-id

apt-get --yes autoremove --purge
apt-get clean
rm --recursive --force /var/lib/apt/lists/*
rm --force /var/lib/dhcp/*.leases
find /var/log -type f -exec truncate --size=0 {} +
rm --force /root/.bash_history /home/vagrant/.bash_history

# The build disk discards freed blocks, so the image shrinks to the used ones.
fstrim --all --verbose
