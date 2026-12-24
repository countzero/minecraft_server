#!/usr/bin/env bash
#
# Writes once a minute who is online and whether Java and Bedrock answer, for
# node_exporter's textfile collector. Runs from minecraft_players.service.
#
set -euo pipefail

OUTPUT=/run/minecraft_players/minecraft.prom

# One exec for all three questions, as each exec costs the weak CPU a process
# start. A server that is stopped or hangs answers none of them.
ask_server() {
    timeout 45 docker compose --project-directory /srv/minecraft_server exec -T minecraft bash -c '
        timeout 10 mc-monitor status --host 127.0.0.1 > /dev/null 2>&1 && echo "up java"
        timeout 10 mc-monitor status-bedrock --host 127.0.0.1 --port 19132 --protocol nethernet > /dev/null 2>&1 && echo "up bedrock"
        timeout 10 rcon-cli list
    ' 2> /dev/null | sed 's/\x1b\[[0-9;]*m//g; s/\r//g' || true
}

write_metrics() {
    local answer=$1 edition name
    local -a names=()
    local -A up=([java]=0 [bedrock]=0) count=([java]=0 [bedrock]=0)

    for edition in java bedrock; do
        if grep --quiet --line-regexp "up ${edition}" <<< "${answer}"; then
            up[${edition}]=1
        fi
    done

    # "There are 2 of a max of 20 players online: Name, .Name"
    IFS=', ' read -r -a names <<< "$(sed -n 's/^There are .* players online: *//p' <<< "${answer}")"

    echo '# TYPE minecraft_player_online gauge'
    for name in "${names[@]}"; do
        [[ ${name} =~ ^[.]?[A-Za-z0-9_]+$ ]] || continue
        # Floodgate puts a dot in front of every Bedrock player's name.
        edition=java
        [[ ${name} != .* ]] || edition=bedrock
        count[${edition}]=$(( count[${edition}] + 1 ))
        echo "minecraft_player_online{player=\"${name}\",edition=\"${edition}\"} 1"
    done

    echo '# TYPE minecraft_up gauge'
    echo '# TYPE minecraft_players_online gauge'
    for edition in java bedrock; do
        echo "minecraft_up{edition=\"${edition}\"} ${up[${edition}]}"
        echo "minecraft_players_online{edition=\"${edition}\"} ${count[${edition}]}"
    done
}

while true; do
    # The rename keeps node_exporter from reading a half-written file.
    write_metrics "$(ask_server)" > "${OUTPUT}.tmp"
    mv "${OUTPUT}.tmp" "${OUTPUT}"
    sleep 60
done
