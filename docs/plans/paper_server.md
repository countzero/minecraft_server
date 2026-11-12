# Paper Server

Adds the `minecraft` Ansible role: the Paper server, its backups, the LAN
announcement and the `minecraft.local` name.

## Goal

One or two players join a Paper server on the box's local network, find it in
their *LAN* list or at `minecraft.local`, and lose at most two hours of play if
the disk dies, once the backups have been pulled off the box.

## Decisions

- **`itzg/minecraft-server` with `TYPE=PAPER`**, pinned to a release that carries
  the revert of the AOT cache (PR #4344), with the Java 25 variant; Paper pinned
  by `VERSION` and `PAPER_BUILD`, so what ran on the VM is what runs on the box.
- **`MEMORY=4G`, view distance 8, simulation distance 6** for an i5-4210Y with
  8 GB: the heap plus the JVM's own overhead leave about 3 GB for Debian, Docker
  and the backup container. Estimates until `box_setup.md` measures MSPT.
- **Chunky** from Modrinth through `MODRINTH_PROJECTS`, pinned to a version, for
  pregenerating the world.
- **Only TCP 25565 published**; RCON stays on the compose network.
- **No whitelist, no op, no secrets**: the server is reachable on the local
  network only and `ONLINE_MODE=true` checks every player against Mojang. A
  whitelist, if one is ever wanted, is added in-game with `rcon-cli whitelist
  add`, which persists in `/data/whitelist.json`. Rejected: an Ansible vault for
  player names, a secret to manage for no threat on a home network.
- **`stop_grace_period: 2m`**, so a shutdown saves the world; the `docker` role's
  drop-in lets systemd wait that long.
- **`itzg/mc-backup`**, pinned: tar every 2 hours, paused while nobody is online,
  backups older than 7 days pruned. It mounts `/data` read-only and reads the
  RCON password the server writes to `/data/.rcon-cli.env`, so no password is
  configured.
- **Bind mounts** `/srv/minecraft_server/data` and `/srv/minecraft_server/backups`,
  never named volumes.
- **`compose.yaml` lives in the role's `files/`**, deployed to
  `/srv/minecraft_server/` and started with `community.docker.docker_compose_v2`.
- **The LAN announcement is a host systemd service**, a Bash loop sending
  `[MOTD]…[/MOTD][AD]25565[/AD]` to 224.0.2.60:4445 every 1.5 s through
  `/dev/udp`. It runs on the host because the client takes the server's address
  from the packet's sender, which inside Docker's bridge network is the
  container's.
- **`avahi-daemon`** gives the box `minecraft.local`; no service file, since the
  Minecraft client does not browse DNS-SD.

## Facts it rests on

- The October 2026 image built on 2026-10-16 crashed with SIGILL on CPUs without
  AVX; PR #4344 reverted it:
  https://github.com/itzg/docker-minecraft-server/issues/4342,
  https://github.com/itzg/docker-minecraft-server/pull/4344
- Pinned image tags take the form `<release>-<java tag>`:
  https://docker-minecraft-server.readthedocs.io/en/latest/versions/java/
- Paper needs Java 25: https://docs.papermc.io/paper/getting-started/
- `MODRINTH_PROJECTS` takes `project:version`:
  https://docker-minecraft-server.readthedocs.io/en/latest/mods-and-plugins/modrinth/
- RCON is on by default with a password generated at every start:
  https://docker-minecraft-server.readthedocs.io/en/latest/configuration/server-properties/
- mc-backup reads `${SRC_DIR}/.rcon-cli.env` when no password is set
  (`scripts/opt/backup-loop.sh`, `load_rcon_password`), and its default interval
  is 24 h: https://github.com/itzg/docker-mc-backup
- Offline mode derives a player's UUID from the name:
  https://minecraft.wiki/w/UUID
- LAN discovery: the client listens on 224.0.2.60:4445, reads the port between
  `[AD]` and `[/AD]`, and uses the sender's address:
  https://minecraft.wiki/w/Java_Edition_protocol/Server_List_Ping
- Bash's `/dev/udp` redirection is enabled by default, and a multicast packet's
  TTL defaults to 1, so the announcement stays on the local network:
  https://www.gnu.org/software/bash/manual/bash.html#Redirections,
  `IP_MULTICAST_TTL(2const)`
- Windows resolves `.local` names through mDNS since Windows 10 1703:
  https://techcommunity.microsoft.com/blog/networkingblog/mdns-in-the-enterprise/3275777

## Files it owns

`infrastructure/provisioning/role/minecraft/` (tasks, `files/compose.yaml`, the
announcement script and its unit), its line in `playbook/site.yml`, and
`docs/operations.md` with its row in `AGENTS.md` → *Reference*.

## Steps

The target VM runs the `docker` role (`docs/practice_environment.md`), so the
steps start now.

- [x] Write `files/compose.yaml` and the tasks that create the folders, deploy
      it and start it; run the role on `minecraft-server-local`.
- [x] **Stop for the user**: add `10.0.0.60 minecraft-server-local.home.arpa` to
      the Windows hosts file (needs admin rights).
- [ ] **Stop for the user**: join from Windows at
      `minecraft-server-local.home.arpa`.
- [x] Check that a backup appears in `/srv/minecraft_server/backups` and that
      `restore-tar-backup` brings an emptied `data` folder back.
- [x] `sudo systemctl poweroff` the VM: the log shows the save finishing before
      the container stops, and the server is back after the next boot. With a
      player online it is a portability check in `box_setup.md`.
- [x] Write the announcement script, its unit and the `avahi-daemon` task; check
      on the VM that the service runs and sends (the *LAN* list itself is a box
      test, see *Risks*).
- [x] Run the role twice; the second run reports no change.
- [x] Write `docs/operations.md` (start, stop, pregenerate with Chunky, back up,
      pull backups to `.local/backups/`, restore, the three addresses) and add
      its row to `AGENTS.md` → *Reference*.
- [ ] Delete this plan once the join works.

## Risks

- The *LAN* list and `minecraft.local` cannot be tested on the VM: its default
  route is the NAT adapter, and the Windows client listens on its own default
  adapter, not the host-only one. `box_setup.md` tests both.
- Whether the Minecraft client accepts a `.local` address is untested.
- `MEMORY=4G` and the distances are estimates until measured on the box.
