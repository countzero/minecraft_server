# Changelog

This changelog follows [Common Changelog](https://common-changelog.org) and this
project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.5.1] - 2026-12-24

### Fixed
- Remove the game details' tiles that never have data on Paper, and say "Nobody online" on those that need a player ([`706931f`](https://github.com/countzero/minecraft_server/commit/706931f))

## [0.5.0] - 2026-12-24

### Added
- Show whether Java and Bedrock answer, who played when, slow ticks and the box's health on a Grafana dashboard at `http://minecraft.local`, readable by everyone on the network ([`a0627d5`](https://github.com/countzero/minecraft_server/commit/a0627d5))

## [0.4.0] - 2026-12-23

_After pulling: name the ops in `MINECRAFT_OPS` in `infrastructure/provisioning/.env` before running the production playbook; without it the server gets none._

### Added
- Make the players named in `MINECRAFT_OPS` ops on the server ([`4cace5e`](https://github.com/countzero/minecraft_server/commit/4cace5e))

## [0.3.1] - 2026-12-23

### Fixed
- Keep the reboot check from rebooting the box every day when it boots an older kernel, and from missing a running backup when its own check fails ([`0e79913`](https://github.com/countzero/minecraft_server/commit/0e79913))

## [0.3.0] - 2026-12-23

### Added
- Reboot the box at 07:30 UTC when an update needs it, no player is online and no backup is running ([`8a92f23`](https://github.com/countzero/minecraft_server/commit/8a92f23))

### Fixed
- Keep logins and Bedrock working when the network comes up after the server or changes, through a DNS forwarder on the box ([`e1d3319`](https://github.com/countzero/minecraft_server/commit/e1d3319))

## [0.2.0] - 2026-12-16

_After pulling: destroy practice VMs made under VirtualBox before `vagrant up`, save the box's Wi-Fi with `nmcli` before the `network` role runs, and create each machine's NAS repository once with `restic init` (`docs/operations.md`)._

### Changed
- Run the practice VMs on QEMU under the Windows Hypervisor Platform instead of VirtualBox, from a base box built with Packer ([`242407c`](https://github.com/countzero/minecraft_server/commit/242407c), [`10a59ab`](https://github.com/countzero/minecraft_server/commit/10a59ab), [`a6d91e2`](https://github.com/countzero/minecraft_server/commit/a6d91e2))
- Lower G1's pause goal to 100 ms and turn on compact object headers, which removed the ticks over 100 ms in a load test ([`3c62f90`](https://github.com/countzero/minecraft_server/commit/3c62f90))
- Move the server image to 2026.12.0 and Paper to build 277 ([`479cb5d`](https://github.com/countzero/minecraft_server/commit/479cb5d), [`fccb636`](https://github.com/countzero/minecraft_server/commit/fccb636))
- Move Docker to 29.10.2, containerd to 2.4.3, Buildx to 0.39.1 and Compose to 5.8.1, and pin `docker-ce-rootless-extras` with them ([`a9a2984`](https://github.com/countzero/minecraft_server/commit/a9a2984))
- Move Geyser to a build that supports Bedrock 26.70 ([`4560264`](https://github.com/countzero/minecraft_server/commit/4560264))
- Keep the newest 50 backups on the box with mc-backup 2026.12.1 instead of seven days ([`5f6139c`](https://github.com/countzero/minecraft_server/commit/5f6139c))

### Added
- Install the box unattended from a preseeded stick with the practice VM's installer answers ([`8b10195`](https://github.com/countzero/minecraft_server/commit/8b10195), [`b51efb5`](https://github.com/countzero/minecraft_server/commit/b51efb5), [`f353532`](https://github.com/countzero/minecraft_server/commit/f353532))
- Add the production inventory for the box at `minecraft.fritz.box`, whose host key is checked against a tracked `known_hosts` ([`812279e`](https://github.com/countzero/minecraft_server/commit/812279e), [`4a128dd`](https://github.com/countzero/minecraft_server/commit/4a128dd))
- Hand the box's network to NetworkManager, preferring the cable over a saved Wi-Fi, and turn SSH key-only, behind an undo that survives a reboot ([`96e6a6a`](https://github.com/countzero/minecraft_server/commit/96e6a6a), [`8cf037b`](https://github.com/countzero/minecraft_server/commit/8cf037b), [`cfab41b`](https://github.com/countzero/minecraft_server/commit/cfab41b))
- Copy the world backups to a restic repository on the NAS whenever the box is at home ([`0d21014`](https://github.com/countzero/minecraft_server/commit/0d21014), [`5c80ef8`](https://github.com/countzero/minecraft_server/commit/5c80ef8), [`44bae50`](https://github.com/countzero/minecraft_server/commit/44bae50))
- Install htop, btop and a fastfetch overview at login ([`d7b00c2`](https://github.com/countzero/minecraft_server/commit/d7b00c2))

### Removed
- Remove the practice target's bridge onto the home network; phones are tested on the box ([`10a59ab`](https://github.com/countzero/minecraft_server/commit/10a59ab))

### Fixed
- Give the world save 110 s at shutdown instead of the image's 60 s ([`c145304`](https://github.com/countzero/minecraft_server/commit/c145304))

## [0.1.0] - 2026-11-12

_Initial release._

### Added
- Add a Vagrant practice environment: a target VM that mimics the box and a controller VM that runs Ansible against it ([`83fe952`](https://github.com/countzero/minecraft_server/commit/83fe952))
- Bridge the practice target onto the home network, so a phone reaches its server ([`fa95baf`](https://github.com/countzero/minecraft_server/commit/fa95baf))
- Upgrade Debian, turn on automatic security updates and install SMART and sensor tools with the `common` role ([`83fe952`](https://github.com/countzero/minecraft_server/commit/83fe952))
- Install Docker CE held at pinned versions, with a stop timeout long enough for the world save ([`83fe952`](https://github.com/countzero/minecraft_server/commit/83fe952), [`e750683`](https://github.com/countzero/minecraft_server/commit/e750683))
- Run a pinned Paper server with Chunky, backed up every two hours while players are online ([`13ccdad`](https://github.com/countzero/minecraft_server/commit/13ccdad))
- Announce the server in the Java *LAN* list and answer for `<hostname>.local` ([`13ccdad`](https://github.com/countzero/minecraft_server/commit/13ccdad))
- Let Bedrock players on phones and tablets join the same world through Geyser and Floodgate ([`6fc481a`](https://github.com/countzero/minecraft_server/commit/6fc481a))
- Keep RCON on loopback while the server shares the host's network ([`6fc481a`](https://github.com/countzero/minecraft_server/commit/6fc481a))

[0.5.1]: https://github.com/countzero/minecraft_server/releases/tag/v0.5.1
[0.5.0]: https://github.com/countzero/minecraft_server/releases/tag/v0.5.0
[0.4.0]: https://github.com/countzero/minecraft_server/releases/tag/v0.4.0
[0.3.1]: https://github.com/countzero/minecraft_server/releases/tag/v0.3.1
[0.3.0]: https://github.com/countzero/minecraft_server/releases/tag/v0.3.0
[0.2.0]: https://github.com/countzero/minecraft_server/releases/tag/v0.2.0
[0.1.0]: https://github.com/countzero/minecraft_server/releases/tag/v0.1.0
