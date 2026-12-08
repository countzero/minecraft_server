#
# Sets up what each practice VM needs only because it runs under QEMU, before
# Ansible sees it; the roles stay as they run on the box. The machines' shell
# provisioning in machines.rb runs this first, after setting:
#
#   TAP_MAC_ADDRESS  MAC of the network card on the VM's TAP adapter
#   TAP_ADDRESS      the VM's fixed address
#   HOST_ADDRESS     the host's end of the link
#   SHARE_ACCESS     "yes" where the VM mounts the host's SMB share
#
# Running it again changes nothing.
#

echo "Configuring the fixed address on the TAP network..."

# The address is a /32: the host routes to it, and the VM reaches the rest of
# 10.0.0.0/24, the other VM included, through the host's end of the link.
TAP_INTERFACE=$(grep --files-with-matches --line-regexp "${TAP_MAC_ADDRESS}" /sys/class/net/*/address | cut --delimiter=/ --fields=5)
if [ -z "${TAP_INTERFACE}" ]; then
    echo "No network card with the MAC ${TAP_MAC_ADDRESS}."
    exit 1
fi
printf '%s\n' \
    "auto ${TAP_INTERFACE}" \
    "iface ${TAP_INTERFACE} inet static" \
    "    address ${TAP_ADDRESS}/32" \
    "    post-up ip route replace 10.0.0.0/24 via ${HOST_ADDRESS} dev ${TAP_INTERFACE} onlink" \
    > /etc/network/interfaces.d/tap_network
ifdown --force "${TAP_INTERFACE}" 2>/dev/null || true
ifup "${TAP_INTERFACE}"

echo "Configuring the firewall towards the host's loopback..."

# QEMU's user-mode network hands every connection to 10.0.2.2 and
# 255.255.255.255 to the host's 127.0.0.1, so the VM and its containers would
# reach every service that listens only there. We are rejecting new
# connections to both, letting through replies (SSH arrives from 10.0.2.2),
# DHCP and, where the VM mounts it, the SMB share. The table is one of its own,
# beside Docker's and the minecraft role's, and loaded by a unit of its own, as
# nftables.service flushes every table.
#
# @see https://gitlab.freedesktop.org/slirp/libslirp/-/blob/master/src/socket.c
SHARE_RULE=""
if [ "${SHARE_ACCESS}" = "yes" ]; then
    SHARE_RULE="ip daddr 10.0.2.2 tcp dport 445 return"
fi
install --mode=0644 /dev/stdin /etc/practice_vm_firewall.nft <<EOF
table inet practice_vm_host_loopback
delete table inet practice_vm_host_loopback

table inet practice_vm_host_loopback {
    chain output {
        type filter hook output priority filter; policy accept;
        ip daddr { 10.0.2.2, 255.255.255.255 } jump guest
    }

    chain forward {
        type filter hook forward priority filter; policy accept;
        ip daddr { 10.0.2.2, 255.255.255.255 } jump host_loopback
    }

    # sshd's packets pass even where conntrack lost the session, but never a
    # bare SYN, for which QEMU would open a connection on the host.
    chain guest {
        tcp sport 22 tcp flags & (syn | ack | rst | fin) != syn return
        ${SHARE_RULE}
        jump host_loopback
    }

    chain host_loopback {
        ct state != new return
        udp dport 67 return
        meta l4proto tcp reject with tcp reset
        reject with icmpx admin-prohibited
    }
}
EOF
install --mode=0644 /dev/stdin /etc/systemd/system/practice_vm_firewall.service <<'EOF'
[Unit]
Description=Block new connections to the QEMU host's loopback
DefaultDependencies=no
Wants=network-pre.target
After=systemd-modules-load.service local-fs.target
Before=network-pre.target shutdown.target
Conflicts=shutdown.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/sbin/nft --file /etc/practice_vm_firewall.nft

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now practice_vm_firewall.service
nft --file /etc/practice_vm_firewall.nft

echo "Configuring the clock..."

# The VM's clock stands still while the host sleeps, and nothing tells the VM
# it slept, so timesyncd would correct it only at its next poll, up to 34
# minutes later. A check compares the clock with QEMU's RTC every ten seconds
# and steps it on a gap; timesyncd's longest poll drops to 1024 s for a sleep
# the check misses.
mkdir --parents /etc/systemd/timesyncd.conf.d
printf '%s\n' '[Time]' 'PollIntervalMaxSec=1024' > /etc/systemd/timesyncd.conf.d/60-practice_vm.conf
systemctl restart systemd-timesyncd.service

install --mode=0755 /dev/stdin /usr/local/sbin/practice_vm_clock_check <<'EOF'
#!/bin/bash -eu

# At most one step every five minutes, so an RTC that is wrong for another
# reason cannot turn this into a query against the NTP pool every ten seconds.
# /proc/uptime does not move with the system clock.

THRESHOLD_SECONDS=2
MINIMUM_SECONDS_BETWEEN_STEPS=300
LAST_STEP=0

while sleep 10; do
    RTC=$(cat /sys/class/rtc/rtc0/since_epoch)
    NOW=$(date +%s)
    GAP=$(( RTC > NOW ? RTC - NOW : NOW - RTC ))
    if [ "${GAP}" -le "${THRESHOLD_SECONDS}" ]; then
        continue
    fi

    read -r UPTIME _ < /proc/uptime
    UPTIME=${UPTIME%.*}
    if [ "${LAST_STEP}" -ne 0 ] && [ $(( UPTIME - LAST_STEP )) -lt "${MINIMUM_SECONDS_BETWEEN_STEPS}" ]; then
        continue
    fi

    LAST_STEP=${UPTIME}
    echo "The system clock and the RTC differ by ${GAP} s; setting the clock from the RTC."
    date --utc --set "@${RTC}" > /dev/null
    systemctl restart systemd-timesyncd.service
done
EOF
install --mode=0644 /dev/stdin /etc/systemd/system/practice_vm_clock_check.service <<'EOF'
[Unit]
Description=Correct the clock after the QEMU host slept
After=systemd-timesyncd.service

[Service]
ExecStart=/usr/local/sbin/practice_vm_clock_check
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable practice_vm_clock_check.service
systemctl restart practice_vm_clock_check.service
