# Bedrock Players

Adds Geyser and Floodgate to the `minecraft` role, so Bedrock players on phones
and tablets join the Java world.

## Goal

Players on Android or iOS join the same world as the Java players, without a
Java account, by entering the box's address and port 19132 in the Servers tab.

## Decisions

- **Geyser and Floodgate as Paper plugins**: one world for both editions, one
  simulation on the box's weak CPU, and the existing backups and `rcon-cli`
  cover it. Rejected: a separate Bedrock Dedicated Server, which would run a
  second simulation on a CPU below Mojang's minimum, keep its own world, accept
  only the one client version it was built for, and need its own backup tool.
- **Phones and tablets only.** Consoles cannot add a server; every workaround
  for Geyser needs internet or a third-party app.
- **Floodgate with `auth-type: floodgate`**, so a Bedrock player needs a
  Microsoft account but no Java account; `ONLINE_MODE` stays `true`. Bedrock
  names get Floodgate's `.` prefix, so they never collide with Java names.
- **Host networking for the server and backup containers.** Geyser's NetherNet
  transport tells the client which addresses to reach it on; inside Docker's
  bridge network that is the container's address, and a fixed address would be
  wrong in the next home. Rejected: Geyser standalone in its own host-network
  container, a second JVM in 8 GB.
- **TCP and UDP 19132 open on the box**, beside TCP 25565. `AGENTS.md` →
  *Server* changes with it.
- **RCON stays off the network**: with host networking it would listen on every
  interface, so an nftables rule drops TCP 25575 except on loopback; the backup
  container reaches it on `localhost`.
- **Pins**: Geyser from Modrinth by version ID (all Geyser builds are published
  as beta, which itzg skips by default); Floodgate from download.geysermc.org by
  build URL, since Modrinth has no Paper build of it. Geyser moves after every
  Bedrock release that it lags behind, roughly monthly.

## Facts it rests on

- Bedrock clients connect only over NetherNet since 26.60, which needs the
  server's port on TCP (signaling) and UDP (WebRTC); Geyser supports it from
  build 1237: https://geysermc.org/blog/preparing-for-nethernet,
  https://geysermc.org/wiki/geyser/port-forwarding/
- Geyser's supported Bedrock and Java versions:
  https://geysermc.org/wiki/geyser/supported-versions/
- Geyser on Modrinth (`geyser`, loader `paper`); Floodgate on Modrinth has only
  Fabric and NeoForge builds: https://api.modrinth.com/v2/project/geyser,
  https://api.modrinth.com/v2/project/floodgate
- itzg pins a Modrinth project by version ID, which overrides its compatibility
  checks, and installs other plugins from URLs in `PLUGINS`:
  https://docker-minecraft-server.readthedocs.io/en/latest/mods-and-plugins/modrinth/,
  https://docker-minecraft-server.readthedocs.io/en/latest/mods-and-plugins/
- Floodgate lets Bedrock accounts join without a Java account, with
  `auth-type: floodgate` in Geyser's config: https://geysermc.org/wiki/floodgate/
- Geyser's NetherNet library needs `libcrypto.so.3`; it failed on Alpine images
  and worked on the glibc `java25` image: GeyserMC/Geyser issues #6852, #6807.
- Geyser servers do not appear under *LAN Games* for 26.60 clients:
  GeyserMC/Geyser issue #6853.
- Consoles cannot add servers: https://help.minecraft.net/hc/en-us/articles/4410316619533
- A first join by IP asks the player to trust the server's key once; the key
  must stay the same: https://mojang.github.io/bedrock-protocol-docs/guides/nether-net-onboarding-guide/

## Files it owns

`infrastructure/provisioning/role/minecraft/` (the compose file, a Geyser
config, the nftables rule), the Bedrock rows of `docs/operations.md`, and
`AGENTS.md` → *Server*.

## Steps

- [x] Add Geyser and Floodgate with their pins; move both containers to host
      networking with the backup on `RCON_HOST: localhost`; run the role on the
      practice VM and check the log for NetherNet starting without a
      `libcrypto` error.
- [x] Set `auth-type: floodgate` in Geyser's config through the role, keeping
      the server key across restarts.
- [x] Add the nftables rule; from Windows, TCP 25565 and 19132 answer and
      25575 does not.
- [x] A Java player still joins at `minecraft-server-local.home.arpa`; backups
      still run.
- [x] **Stop for the user**: a Bedrock client joins from a phone, through the
      practice VM's bridged adapter on the home network.
- [ ] Measure the server's memory and MSPT with one Java and one Bedrock player
      online at the same time. Measured so far on the VM, one player at a
      time: Java alone 2.9 ms average MSPT; Bedrock alone 7 to 8 ms and 3.5 GB.
- [x] Update `AGENTS.md` → *Server* and `docs/operations.md` (joining from
      Bedrock, the trust prompt, moving the Geyser pin).
- [ ] Delete this plan once the measurement is in `docs/operations.md`.

## Risks

- A Bedrock release Geyser does not support yet locks Bedrock players out until
  the pin moves.
- Geyser's memory and CPU cost is unpublished; on the box it competes with a
  4 GB heap in 8 GB. Measured on the VM first, then on the box.
- Players at another home need the box's current address; whether phones
  resolve `minecraft.local` is untested (iOS likely, Android unknown).
- Without internet nobody joins, Bedrock players included.
