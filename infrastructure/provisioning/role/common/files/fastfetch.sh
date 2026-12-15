# Without a terminal fastfetch still prints its cursor escape codes.
if [ "$(id -u)" != "0" ] && [ -t 1 ]; then
    echo
    fastfetch
    echo
fi
