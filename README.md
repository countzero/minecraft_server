# Minecraft Server

A private setup for a portable Minecraft Java server on the local network. A
fanless mini PC runs Debian 13, Docker and [Paper](https://papermc.io/) for one or
two players. It travels: plug it into power and a network, switch it on, and join.

## Joining the Server

| Address               | Where it works                                         |
| --------------------- | ------------------------------------------------------ |
| *LAN* list            | Every network: the box announces itself                |
| `minecraft.local`     | Every network except guest Wi-Fi that blocks multicast |
| `minecraft.fritz.box` | Behind a FRITZ!Box, without any setup                  |

## Status

The server runs on the box; changes are tested on a practice VM first
(`docs/practice_environment.md`), and what is left of the box's setup is a plan
in `docs/plans/`. `docs/operations.md` covers the running server, and
`AGENTS.md` holds the rules every session follows.
