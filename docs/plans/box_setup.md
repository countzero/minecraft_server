# Box Setup

Installs Debian on the box, adds the `network` role and the production
inventory, and measures and tests the box.

## Goal

The box runs the same playbook as the practice VM, prefers a cable and falls
back to Wi-Fi, starts the server on its own after power-on, and its limits are
measured rather than estimated.

## Decisions

- **BIOS**: power on after AC power loss, UEFI boot, Secure Boot off if the
  Debian stick does not boot; F8 opens the boot menu. No suspend.
- **Debian 13 netinst**, hostname `minecraft`, no desktop, *SSH server* and
  *standard system utilities* (which bring `python3` for Ansible), the whole
  disk.
- **Root password left empty**, so root is disabled and the first user gets
  `sudo`. That user is named `ansible`, a name that says what logs in and
  reveals nobody; a sudoers drop-in gives it passwordless `sudo`, because an
  agent cannot type a password.
- **The FRITZ!Box always assigns the box the same IPv4 address**, and each home PC
  gets `192.168.178.x minecraft.home.arpa` in its hosts file. The controller VM
  resolves the name through VirtualBox's host resolver, so production runs work
  from home.
- **`inventory/production/hosts.yml`** holds `minecraft.home.arpa` in
  `minecraft-machines` and `portable-machines`; `ssh.config` gets a
  `Host minecraft.home.arpa` entry (user `ansible`) above the VM wildcard.
- **The `network` role, `portable-machines` only**: installs NetworkManager,
  removes the interfaces from `/etc/network/interfaces` that NetworkManager would
  otherwise ignore, and leaves the cable preferred (NetworkManager's default
  route metric 100 for Ethernet, 600 for Wi-Fi). Wi-Fi profiles are added by hand
  with `nmcli` before a trip, and the role never removes a connection it did not
  create. It also turns SSH to key-only (`PasswordAuthentication no`), refusing
  while the `ansible` user has no authorized key.
- **Automatic undo** for every network or SSH change: before applying, the role
  backs up the old configuration and schedules
  `systemd-run --on-active=5min --unit=network-undo` to restore it and reboot;
  after the playbook reconnects it stops `network-undo.timer`.
- **SMART baseline** of the 850 EVO before the server runs, and a long self-test.
- **Portability checks** written as WHEN/THEN, so each passes or fails.

## Facts it rests on

- An empty root password disables root and gives the first user `sudo`:
  https://www.debian.org/releases/trixie/amd64/ch06s03.en.html
- *Standard system utilities* installs `reportbug`, whose `python3-reportbug`
  pulls in `python3` (priorities in
  https://deb.debian.org/debian/indices/override.trixie.main.gz).
- The netinst image installs non-free firmware it detects (`firmware-iwlwifi`,
  `firmware-realtek`): https://www.debian.org/releases/trixie/amd64/ch02s02.en.html
- A Debian install without a desktop configures ifupdown, and NetworkManager
  ignores interfaces listed in `/etc/network/interfaces`:
  https://debian-handbook.info/browse/stable/sect.network-config.html,
  https://wiki.debian.org/NetworkManager
- NetworkManager chooses a default route metric by device type when
  `ipv4.route-metric` is -1:
  https://networkmanager.dev/docs/api/latest/settings-ipv4.html
- `systemd-run --on-active=` creates a transient timer and service, named by
  `--unit=`: `systemd-run(1)`.
- VirtualBox's NAT host resolver answers the guest's DNS queries through the
  host's DNS API: https://www.virtualbox.org/manual/topics/networkingdetails.html
- A FRITZ!Box serves local names only under `fritz.box` and has no static DNS
  entries: https://0l.de/blog/2023/01/fritz-dns/,
  https://www.reddit.com/r/fritzbox/comments/1gikzlu/
- The Zotac C series offers "AC Power Loss / Resume" in its setup:
  https://www.zotac.com/faq/how-activate-ac-power-loss-resume-zbox-mini-pc
- CI520 units of the same series failed to boot after standby:
  https://forum.kodi.tv/showthread.php?pid=1928270

## Files it owns

`infrastructure/provisioning/inventory/production/`, the box entry in
`infrastructure/provisioning/ssh.config`, `infrastructure/provisioning/role/network/`
and its line in `playbook/site.yml`, the measurement tables in
`docs/hardware.md`, and the box's sections of `docs/operations.md`.

## Steps

The first five run now, beside the other plans; the rest wait for their roles.

- [ ] **At the box**: BIOS settings; check the thermal pad for leftover film;
      make the Debian 13 netinst stick.
- [ ] **At the box**: install Debian as decided; log in over SSH from Windows.
- [ ] **At the FRITZ!Box**: fix the box's IPv4 address; add the hosts line on
      each home PC (needs admin rights).
- [ ] Copy the public key from PowerShell (Windows has no `ssh-copy-id`), test it
      in a second session, add the sudoers drop-in.
- [ ] Record `smartctl --all`, start `smartctl --test=long`, and put attributes
      177 and 241 and the result in `docs/hardware.md`.
- [ ] Write `inventory/production/hosts.yml` and the `ssh.config` entry; run
      `ansible-playbook --inventory ./inventory/production --check --diff`; the
      `common` and `docker` roles already pass on the practice VM
      (`docs/practice_environment.md`).
- [ ] Apply the production playbook with `common` and `docker`.
- [ ] Write the `network` role with the automatic undo; apply it over the cable;
      prove the undo by applying a deliberately broken setting.
- [ ] Apply the `minecraft` role (tested on the practice VM, `docs/operations.md`).
- [ ] Pregenerate a 1,500-block radius with Chunky; one Java and one Bedrock
      player explore; record the duration, MSPT, the server's memory and CPU
      package temperatures in `docs/hardware.md`. Goes on only with MSPT below
      50 and no thermal throttling.
- [ ] Run the portability checks below; write the results and the procedure for
      moving the box into `docs/operations.md`; delete this plan.

Portability checks:

- WHEN the power button is pressed once with a player online, THEN the log shows
  the world saved before the box turns off.
- WHEN the box is plugged in after a move, THEN it powers on and the server
  accepts a player without anyone logging in.
- WHEN a PC on the same network opens the multiplayer screen, THEN the server is
  listed under *LAN*.
- WHEN a Windows PC joins at `minecraft.local`, THEN it connects.
- WHEN a home PC joins at `minecraft.home.arpa`, THEN it connects.
- WHEN a phone adds `minecraft.local` with port 19132, THEN it connects.
- WHEN the cable is pulled while a known Wi-Fi is in range, THEN the server is
  reachable again over Wi-Fi within a minute.
- WHEN the box boots with the router's internet unplugged, THEN the server
  starts; joining needs the internet, because `ONLINE_MODE=true`.

## Risks

- The network role cannot be practiced on the VM, whose host-only adapter
  Vagrant configures through ifupdown; a monitor and keyboard are the fallback if
  the undo fails.
- The CPU reached 96 °C in a CPU-only stress test in a 2014 review, so Chunky may
  throttle; MSPT decides, temperatures are recorded.
- Windows can disable mDNS on networks of the *Public* profile; whether phones
  resolve `minecraft.local` is untested (iOS likely, Android unknown).
- Geyser's cost is unpublished. On the practice VM, which measures the host
  rather than the box, Bedrock alone took 7 to 8 ms MSPT and 3.5 GB against
  2.9 ms for Java alone; on the box it competes with a 4 GB heap in 8 GB.
- The 850 EVO is from 2014: backups count only off the box.
- `minecraft.home.arpa` resolves only at home, so production runs elsewhere use
  the box's current address with `--extra-vars ansible_host=…`.
