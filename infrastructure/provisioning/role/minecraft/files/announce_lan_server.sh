#!/usr/bin/env bash
#
# Announces the server in the LAN list of every Minecraft Java client on the
# local network, which a dedicated server does not do itself. The client takes
# the server's address from the packet's sender, so this runs on the host, not
# inside Docker's bridge network.
#
# @see https://minecraft.wiki/w/Java_Edition_protocol/Server_List_Ping
#
set -euo pipefail

SERVER_PROPERTIES=/srv/minecraft_server/data/server.properties
PORT=25565

while true; do

    # The message of the day has its one home in compose.yaml.
    MOTD=$(grep --max-count=1 '^motd=' "${SERVER_PROPERTIES}" 2> /dev/null | cut --delimiter='=' --fields=2- || true)

    # A network that is still coming up rejects the packet; the next one follows.
    printf '[MOTD]%s[/MOTD][AD]%s[/AD]' "${MOTD:-Minecraft}" "${PORT}" > /dev/udp/224.0.2.60/4445 || true

    sleep 1.5
done
