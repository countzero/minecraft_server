# Minecraft Server

A private setup for a portable Minecraft Java server on the local network. A
fanless mini PC runs Debian 13, Docker and [Paper](https://papermc.io/) for one or
two players. It travels: plug it into power and a network, switch it on, and join.

## Joining the Server

| Address               | Where it works                                         |
| --------------------- | ------------------------------------------------------ |
| *LAN* list            | Every network: the box announces itself                |
| `minecraft.local`     | Every network except guest Wi-Fi that blocks multicast |
| `minecraft.home.arpa` | At home only, through one line in each PC's hosts file |

## Status

The work is planned, not built. Each plan under `docs/plans/` carries its goal,
decisions, steps and the files it owns; `AGENTS.md` holds the rules every
session follows.
