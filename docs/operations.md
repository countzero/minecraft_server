# Operations

Read when starting, stopping, backing up, restoring or administering the
server, or helping a player join.

## Joining

Java players, on port 25565:

| Address                            | Where it works                                         |
| ---------------------------------- | ------------------------------------------------------ |
| *LAN* list                         | Every network: the box announces itself                |
| `minecraft.local`                  | Every network except guest Wi-Fi that blocks multicast |
| `minecraft.home.arpa`              | At home only, through a hosts-file line on each PC     |
| `minecraft-server-local.home.arpa` | The practice VM, through a hosts-file line on Windows  |
| `minecraft-server-local.local`     | The practice VM, from the home network                 |

At home, each PC gets `192.168.178.x minecraft.home.arpa` in
`C:\Windows\System32\drivers\etc\hosts`, with the address the FRITZ!Box always
gives the box; a FRITZ!Box cannot serve `home.arpa` names itself. Away from
home the line points at the wrong network, so players use the *LAN* list or
`minecraft.local` there.

Bedrock players on a phone or tablet: *Play* → *Servers* → *Add Server*, the
box's address on the current network, port 19132. The first join asks once
whether to trust the server. The key it trusts is
`data/plugins/Geyser-Spigot/nethernet/identity.pem`, which survives restarts
and is part of every backup; a new key asks every Bedrock player again. A Bedrock player needs a Microsoft account, a child account needs
multiplayer allowed, and the name appears with Floodgate's `.` prefix. Bedrock
servers do not show under *LAN Games* yet (GeyserMC/Geyser issue #6853), and
consoles cannot add a server at all.

## Bedrock Updates

Bedrock clients update themselves, and Geyser supports a range of Bedrock
versions (https://geysermc.org/wiki/geyser/supported-versions/). A client newer
than that range sees "Outdated client" until the Geyser pin in `compose.yaml`
moves to a build that supports it; expect that after every Bedrock release,
roughly monthly. The pin is a Modrinth version ID
(https://modrinth.com/plugin/geyser/versions); Floodgate moves only when its
release notes ask for it.

## Why It Looks Like This

- **Pinned image, Paper build and plugin** in `compose.yaml`, so what ran on the
  practice VM is what runs on the box. The image's October 2026 builds crashed
  on CPUs without AVX until PR #4344 reverted the cause
  ([itzg/docker-minecraft-server#4342](https://github.com/itzg/docker-minecraft-server/issues/4342)),
  which is why a tag moves only after reading its release notes.
- **4 GB heap, view distance 8, simulation distance 6** for an i5-4210Y with
  8 GB: estimates until `docs/hardware.md` → *Measurements* holds MSPT.
- **No whitelist, no op, no secrets**: the server is reachable on the local
  network only, and `ONLINE_MODE=true` checks every player against Mojang.
  Rejected: player names in an Ansible vault, a secret to manage for no threat
  on a home network.
- **Backups every two hours** with `itzg/mc-backup`, whose 24-hour default would
  never fire during a session. It reads the RCON password the server writes to
  `data/.rcon-cli.env`, so none is configured.
- **Host folders, not named volumes**, so no Docker command deletes the world.
- **The announcement runs on the host**: the client takes the server's address
  from the packet's sender, which inside Docker's bridge network would be the
  container's ([Server List Ping](https://minecraft.wiki/w/Java_Edition_protocol/Server_List_Ping)).
- **Geyser and Floodgate as Paper plugins**, so Bedrock players share the Java
  world, one simulation runs on the weak CPU, and the backups cover both.
  Rejected: a separate Bedrock Dedicated Server, a second simulation below
  Mojang's CPU minimum with its own world, one accepted client version and no
  RCON.
- **Host networking for both containers**: Bedrock clients connect over
  NetherNet since 26.60, and Geyser tells them which addresses to use, which in
  Docker's bridge network would be the container's
  ([Geyser](https://geysermc.org/blog/preparing-for-nethernet)). With the server
  on every interface, `rcon_guard.nft` drops RCON from anywhere but loopback; it
  has a unit of its own because Debian's `nftables.service` flushes the whole
  ruleset, Docker's included.

## Where Things Live

| Path or unit                            | What it holds                                                |
| --------------------------------------- | ------------------------------------------------------------ |
| `/srv/minecraft_server/compose.yaml`    | The server and its backups, deployed by the `minecraft` role |
| `/srv/minecraft_server/data`            | The world, the server's settings and its plugins             |
| `/srv/minecraft_server/backups`         | One `world-<date>-<time>.tar.gz` per backup                  |
| `/srv/minecraft_server/rcon_guard.nft`  | The nftables rule that keeps RCON on loopback                |
| `data/plugins/Geyser-Spigot/config.yml` | Geyser's config; the role sets only `auth-type: floodgate`   |
| `announce_lan_server.service`           | Sends the *LAN* list announcement every 1.5 s                |
| `avahi-daemon.service`                  | Answers for `<hostname>.local`                               |
| `rcon_guard.service`                    | Loads `rcon_guard.nft` at boot                               |

Every setting lives in `infrastructure/provisioning/role/minecraft/`; a change
made by hand on the box is overwritten by the next production run. Commands below
run on the box in `/srv/minecraft_server`.

## Start and Stop

The server and the announcement start at every boot. A shutdown, by pressing
the power button once or with `sudo systemctl poweroff`, stops the server
gracefully: it saves the world before the container exits, and Docker waits up
to three minutes for it. On the practice VM, with no player online, the save
took about one second.

| Task                    | Command                                         |
| ----------------------- | ----------------------------------------------- |
| Show the state          | `sudo docker compose ps`                        |
| Stop the server         | `sudo docker compose stop`                      |
| Start it again          | `sudo docker compose start`                     |
| Read the last log lines | `sudo docker compose logs --tail 100 minecraft` |

A server stopped with `docker compose stop` stays stopped across reboots until
`docker compose start`. Never run `docker compose down --volumes`
(`AGENTS.md` → *Data Safety*).

## Administration

There is no op: commands go through RCON inside the container.

```Shell
sudo docker compose exec minecraft rcon-cli list
sudo docker compose exec minecraft rcon-cli say Restarting in five minutes
sudo docker compose exec minecraft rcon-cli whitelist add <player>
sudo docker compose exec minecraft rcon-cli whitelist on
```

Entries persist in `data/whitelist.json`, and `whitelist on` persists in
`data/server.properties`; the server has none of either until someone adds them.

## Pregenerating the World

Generating new terrain is the heaviest work the CPU does, so the area around
spawn is generated before anyone explores it, with Chunky:

```Shell
sudo docker compose exec minecraft rcon-cli chunky radius 1500
sudo docker compose exec minecraft rcon-cli chunky start
sudo docker compose exec minecraft rcon-cli chunky progress
```

`chunky pause` and `chunky continue` interrupt and resume it; progress survives
a restart.

## Backups

The backup container saves the world once at start and then every two hours
while a player is online, and deletes backups older than seven days. The disk
is old, so a backup counts only once a copy sits off the box: after a session,
pull them from Windows into the repository's `.local/backups/`:

```powershell
scp -o ConnectTimeout=10 -r ansible@minecraft.home.arpa:/srv/minecraft_server/backups/. .local/backups/
```

A backup on demand: `sudo docker compose exec backup backup now`.

## Restore

Tested on the practice VM. The current world is moved aside, not deleted, until
the restored one is checked:

```Shell
sudo docker compose down
sudo mv data data.before-restore
sudo mkdir data
sudo docker run --rm --volume ./data:/data --volume ./backups:/backups:ro --entrypoint restore-tar-backup itzg/mc-backup:<tag from compose.yaml>
sudo docker compose up --detach --wait
```

`restore-tar-backup` unpacks the newest backup into the empty `data` folder. To
restore an older one, move the newer files out of `backups/` first.
