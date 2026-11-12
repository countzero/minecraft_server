# Changelog

This changelog follows [Common Changelog](https://common-changelog.org) and this
project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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

[0.1.0]: https://github.com/countzero/minecraft_server/releases/tag/v0.1.0
