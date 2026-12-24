# Operations

Read when starting, stopping, backing up, restoring or administering the
server, or helping a player join.

- [Joining](#joining)
- [Bedrock Updates](#bedrock-updates)
- [Why It Looks Like This](#why-it-looks-like-this)
- [Where Things Live](#where-things-live)
- [Start and Stop](#start-and-stop)
- [Administration](#administration)
- [Dashboards](#dashboards)
- [Pregenerating the World](#pregenerating-the-world)
- [Installing the Box](#installing-the-box)
- [Backups](#backups): [The NAS Copy](#the-nas-copy), [Checking the NAS Copy](#checking-the-nas-copy)
- [Restore](#restore): [From the Box's Archives](#from-the-boxs-archives), [From the NAS](#from-the-nas), [From Windows](#from-windows)

## Joining

Java players, on port 25565:

| Address                            | Where it works                                         |
| ---------------------------------- | ------------------------------------------------------ |
| *LAN* list                         | Every network: the box announces itself                |
| `minecraft.local`                  | Every network except guest Wi-Fi that blocks multicast |
| `minecraft.fritz.box`              | Behind a FRITZ!Box, which names the box after its host |
| `minecraft-server-local.home.arpa` | The practice VM, through a hosts-file line on Windows  |

A FRITZ!Box answers for the host name a device sends with its DHCP request, so
`minecraft.fritz.box` needs no setup on any PC; behind another router, players
use the *LAN* list or `minecraft.local`.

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
- **No whitelist**: the server is reachable on the local network only, and
  `ONLINE_MODE=true` checks every player against Mojang, so nobody can take an
  op's name. The ops' names live in the controller's `.env`, as no tracked file
  holds player names. Rejected: an Ansible vault, a secret to manage for no
  threat on a home network.
- **Backups every two hours** with `itzg/mc-backup`, whose 24-hour default would
  never fire during a session. It reads the RCON password the server writes to
  `data/.rcon-cli.env`, so none is configured.
- **The newest 50 backups, not seven days**: mc-backup prunes after every
  backup, the one at boot included, so by age a trip would lose every day older
  than a week, the days the box travels switched off counting too, before the
  box is home to copy them to the NAS.
- **restic for the NAS copy**, whose retention counts back from the newest
  snapshot, so weeks without play delete nothing. Rejected: QNAP's snapshot and
  HBS 3 versioning, which count calendar time; Borg, whose `--keep-within`
  counts from now and which has no Windows build.
- **The archive unpacked, not streamed**: restic matches unchanged files only
  file by file. Fed one archive as a tar stream, it stored the whole world
  again after a session that changed 2 of 64 region files.
- **restic's release binary, pinned in the role**: Debian 13 ships an older
  restic and never gets the fixes since. **No repository password**: a lost one
  would lose every NAS backup, and the world is not secret.
- **A kernel SMB mount per run**, with `cache=none`, so writes skip the
  buffered path of open kernel bugs and the check reads what lies on the NAS.
  Rejected: rclone, whose Debian build answers "not found" for a failed read;
  SFTP, which QNAP allows administrators only.
- **The NAS's short name**, which the FRITZ!Box answers; away from home it goes
  to the local router, where `<nas>.fritz.box` would reach public DNS. The run
  never creates a repository, so a foreign host of that name receives nothing.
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
- **A DNS forwarder on the host's loopback**: Docker copies the host's DNS
  servers once, at container start, which at boot can be before the Wi-Fi is
  up; players then cannot log in, and Geyser shuts itself down until the server
  restarts. Started without internet, the container keeps restarting until its
  plugin check gets through; if the internet drops between that check and
  Geyser's start, Bedrock stays off until `docker compose restart minecraft`.
  Rejected: a wait at boot, which misses a later change of network; public DNS
  servers, which some networks block.
- **A reboot only when an update needs it**: every boot writes a world backup,
  so a daily one would push those of real sessions out of the newest 50.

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
| `container_dns.service`                 | Forwards the container's lookups to the network's DNS server |
| `reboot_if_needed.timer`                | Starts the check whether an update needs a reboot            |
| `/usr/local/sbin/reboot_if_needed`      | The check that `reboot_if_needed.service` runs               |
| `nas_backup.timer`                      | Starts the NAS copy after boot and every hour                |
| `/usr/local/sbin/nas_backup`            | The NAS copy that `nas_backup.service` runs                  |
| `/etc/nas_backup/`                      | The NAS copy's settings and login, written from `.env`       |
| `/var/cache/nas_backup/data`            | The archive the last NAS copy unpacked                       |
| `/srv/monitoring/compose.yaml`          | Grafana and VictoriaMetrics, deployed by `monitoring`        |
| `/srv/monitoring/data`                  | The dashboards' history                                      |
| `prometheus-node-exporter.service`      | Reads the box's metrics, on loopback                         |
| `minecraft_players.service`             | Records once a minute who is online                          |

Every setting lives in `infrastructure/provisioning/role/minecraft/`,
`role/nas_backup/` and `role/monitoring/`, the NAS's address and login in the
controller's `.env`; a change made by hand on the box is overwritten by the next
production run. Commands below run on the box in `/srv/minecraft_server`.

## Start and Stop

The server and the announcement start at every boot; the server needs the
internet for it (*Why It Looks Like This*). A shutdown, by pressing
the power button once or with `sudo systemctl poweroff`, stops the server
gracefully: it saves the world before the container exits and has 110 seconds
for it (`compose.yaml`). On the practice VM, with no player online, the save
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

Debian's updates install on their own; at 07:30 UTC the box reboots if one of
them needs it, which Debian marks with `/run/reboot-required`. It skips the day
when a player is online, the server does not answer, or a backup, an update or a
network change is running, and never catches up on a day it was switched off. It
does not wait for Chunky (*Pregenerating the World*).
`sudo journalctl -u reboot_if_needed.service -n 20 --no-pager` shows what the
last checks decided.

## Administration

The players in `MINECRAFT_OPS` in the controller's `.env` are ops, who may use
every command in the game. The `minecraft` role adds them to `data/ops.json` and
removes nobody: to take the rights away, remove the name from `.env` and run
`rcon-cli deop <player>` as below.

Everything else goes through RCON inside the container:

```Shell
sudo docker compose exec minecraft rcon-cli list
sudo docker compose exec minecraft rcon-cli say Restarting in five minutes
sudo docker compose exec minecraft rcon-cli whitelist add <player>
sudo docker compose exec minecraft rcon-cli whitelist on
```

Entries persist in `data/whitelist.json`, and `whitelist on` persists in
`data/server.properties`; the server has none of either until someone adds them.

## Dashboards

`http://minecraft.local` shows whether Java and Bedrock answer, who played when
and for how long, slow ticks, and the box's CPU, memory, temperature, disk and
network. *Game details* at the top opens TickScope's own dashboard. The history
goes back one year.

`http://minecraft.fritz.box` works at home as well, for a phone that does not
resolve `.local` names, but Chrome and Edge ask before they open it: `.box` is a
public top-level domain, and they warn of public sites without HTTPS
(https://blog.google/security/chrome-now-warns-before-insecure-http-connections).

Everyone on the same network sees it without a login, the players' names
included, and nobody can change anything: the dashboards come from the
`monitoring` role. Without a login Grafana's security releases matter
(https://grafana.com/security/security-advisories/): check them monthly and
before the box goes to another home, and move the pin in the role's
`compose.yaml`.

- **Slow ticks**: a tick has 50 ms, and one over 100 ms is a visible stutter.
  The graphs miss work Paper does between two ticks; if the game stutters while
  they look fine, `rcon-cli mspt` includes it. spark finds the cause:
  `rcon-cli -- spark tickmonitor --threshold-tick 100` writes each slow tick and
  the garbage collections to the server's log until it is entered again.
- **Players**: asked once a minute, so a shorter visit can be missed. The dot in
  front of a name marks Bedrock; a Bedrock player with a linked Java account
  shows up as Java.
- **Online** means that the server answers, not that a login works or that a
  Bedrock client's version is supported (*Bedrock Updates*).
- **A gap** means the box was off. A pulled plug loses up to the last five
  minutes, which are kept in memory to spare the SSD.

Why these parts: TickScope counts every tick, where spark's and Paper's own
numbers are averages and maxima that hide how many were slow. Rejected: Beszel,
which has no game metrics and thins the history of short sessions away; Netdata,
several times the memory; Plan, one value per minute; Prometheus, about twice
VictoriaMetrics' memory.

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

## Installing the Box

For a reinstall or a replacement. It erases the box's internal disk, so a
backup must sit off the box first (*Backups*).

1. **BIOS**: power on after AC power loss, *Boot OS Selection* "UEFI Win7", Fast
   Boot off. Linux on boards like this one hangs without a monitor under "UEFI
   Win8".
2. **Stick**: fill in the `BOX_*` keys in the controller's `.env` and run
   `infrastructure/box/build_stick.ps1`. Write the image from `.local/sticks/`
   with Rufus in ISO mode, GPT, UEFI (non CSM), FAT32; in DD mode the box starts
   it in legacy mode only. The installer joins a visible 2.4 GHz network with
   WPA2, not WPA3 alone.
3. **Install**: start the stick from *Save & Exit* → *Boot Override* and press
   Enter on *Graphical install*; it asks nothing. Then wipe the stick and delete
   the image: both hold the Wi-Fi passphrase in plain text.
4. **Router**: let the FRITZ!Box always give the box the same IPv4 address.
   Check it again after step 5, as NetworkManager sends another DHCP client ID.
5. **Network**: with a monitor and keyboard at the box, install
   `network-manager` and save the Wi-Fi as a profile with `nmcli`, reading the
   passphrase with `read -rs`; the `network` role refuses to run without one.
   The role then prefers the cable, falls back to Wi-Fi and turns SSH to
   key-only. If the playbook does not reconnect within five minutes, the box
   restores its old files and reboots. `--skip-tags network_cancel_undo` on a
   run that changes something proves that.
6. **Server**: run the rest of the production playbook, create the NAS
   repository if the machine is new (*The NAS Copy*), and restore the world
   (*Restore*).

Step 5 has not been done on the current box (2026-12-24): it runs on the
installer's Wi-Fi setup, SSH still accepts passwords, and a production run
without `--tags` stops at the `network` role.

## Backups

The backup container saves the world once at start and then every two hours
while a player is online, and keeps the newest 50 backups. With the 1,500-block
pregeneration an archive holds 270 MB, so 50 take about 13.5 GB; explored land
adds about 8 MB per 512-block region. The 50 archives must fit in the 94 GB the
disk has free, which holds until an archive reaches about 1.5 GB, roughly a
3,500-block radius explored; then `PRUNE_BACKUPS_COUNT` comes down. The disk
is old, so a backup counts only once a copy sits off the box: in the NAS
repository at home, or pulled from Windows into the repository's
`.local/backups/`:

```powershell
scp -o ConnectTimeout=10 -r ansible@minecraft.fritz.box:/srv/minecraft_server/backups/. .local/backups/
```

A backup on demand: `sudo docker compose exec backup backup now`.

### The NAS Copy

With `BACKUP_NAS_SHARE` set in the controller's `.env`, `nas_backup.timer`
starts `nas_backup.service` 15 minutes after every boot and an hour after each
run. Away from home the NAS does not answer and the run is skipped. At home the
run takes, of every day that is newer than the repository's newest snapshot,
that day's newest archive, unpacks it into `/var/cache/nas_backup/data` and
backs that folder up with restic. It then keeps one snapshot per day for 14
days, one per week for three months and one per month for a year, each span
counted back from the newest snapshot, and reads 5% of the repository back.
Measured on the practice VM, the first snapshot stores about 250 MiB and a
session around one base about 15 MiB.

The run never creates a repository. For a new machine, once, after the role
has run:

```Shell
sudo mkdir -p /run/nas_repository
sudo bash -c 'set -a; . /etc/nas_backup/nas_backup.env; mount -t cifs "$NAS_BACKUP_SHARE" /run/nas_repository -o credentials=/etc/nas_backup/credentials,vers=3.1.1,cache=none,soft,nounix'
sudo restic --insecure-no-password --repo /run/nas_repository/$(hostname --short) init
sudo umount /run/nas_repository
```

The same mount and `--repo` serve every restic command below. The repository
has no password: `--insecure-no-password` belongs on every call.

### Checking the NAS Copy

A failed run shows only as a failed unit; nothing reports it. After a session at
home:

| Task                     | Command                                                  |
| ------------------------ | -------------------------------------------------------- |
| Result of the last run   | `systemctl status nas_backup.service`                    |
| What it uploaded         | `sudo journalctl -u nas_backup.service -n 40 --no-pager` |
| When the next run starts | `systemctl list-timers nas_backup.timer`                 |
| Run it now               | `sudo systemctl start nas_backup.service`                |

`Result=exec-condition` means the NAS did not answer, `success` that the run
went through. A run that stays active after the NAS went away waits for it and
finishes once it is back. `restic snapshots`, with the share mounted as above,
lists what the NAS holds.

## Restore

Tested on the practice VM. The current world is moved aside, not deleted, until
the restored one is checked.

### From the Box's Archives

```Shell
sudo docker compose down
sudo mv data data.before-restore
sudo mkdir data
sudo docker run --rm --volume ./data:/data --volume ./backups:/backups:ro --entrypoint restore-tar-backup itzg/mc-backup:<tag from compose.yaml>
sudo docker compose up --detach --wait
```

`restore-tar-backup` unpacks the newest backup into the empty `data` folder. To
restore an older one, move the newer files out of `backups/` first.

### From the NAS

With the share mounted as in *The NAS Copy*, `latest` or a snapshot's ID from
`snapshots` picks the world:

```Shell
sudo docker compose down
sudo mv data data.before-restore
sudo mkdir data
sudo restic --insecure-no-password --repo /run/nas_repository/$(hostname --short) restore latest:/var/cache/nas_backup/data --target data
sudo docker compose up --detach --wait
```

A box that is lost is restored the same way on its replacement, after the
`minecraft` and `nas_backup` roles have run; the repository is the old box's
host name.

### From Windows

The Windows build of the restic release that the `nas_backup` role pins reads
the repository straight from the share, with a Windows account that may read
it. Check the download against the SHA-256 on the release page:

```powershell
restic.exe --insecure-no-password --repo \\<nas>\<share>\<host> snapshots
restic.exe --insecure-no-password --repo \\<nas>\<share>\<host> restore latest:/var/cache/nas_backup/data --target <folder>
```

`<folder>` then holds the server's `data` folder, which goes onto the box as in
*From the NAS*.
