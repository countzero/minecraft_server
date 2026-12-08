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
- **Debian 13 netinst over the cable**, hostname `minecraft`, no desktop,
  *SSH server* and *standard system utilities* (which bring `python3` and
  `python3-apt` for Ansible), the whole disk. Installed over Wi-Fi, the
  installer would write the Wi-Fi password into `/etc/network/interfaces`.
- **Root password left empty**, so root is disabled and the first user gets
  `sudo`. That user is named `ansible`, a name that says what logs in and
  reveals nobody; a sudoers drop-in gives it passwordless `sudo`, because an
  agent cannot type a password.
- **The box is reached as `minecraft.fritz.box`**: the FRITZ!Box answers for the
  host name the box sends with its DHCP request, for Windows and for the
  controller VM, whose DNS queries go to the host's first DNS server. No hosts
  file names the box. The FRITZ!Box always gives the box the same IPv4 address,
  so a phone can be given the address as well.
- **`inventory/production/hosts.yml`** holds `minecraft.fritz.box` in
  `minecraft-machines` and `portable-machines`; `ssh.config` gets a
  `Host minecraft.fritz.box` entry (user `ansible`) above the VM wildcard.
- **The `network` role, `portable-machines` only**: installs NetworkManager,
  removes the interfaces from `/etc/network/interfaces` that NetworkManager would
  otherwise ignore, and leaves the cable preferred (NetworkManager's default
  route metric 100 for Ethernet, 600 for Wi-Fi). Wi-Fi profiles are added by hand
  with `nmcli` before a trip and never enter the repository, and the role never
  removes a connection it did not create. It also turns SSH to key-only
  (`PasswordAuthentication no`), refusing while the `ansible` user has no
  authorized key.
- **Automatic undo** for every network or SSH change: before applying, the role
  backs up the old configuration and schedules
  `systemd-run --on-active=5min --timer-property=AccuracySec=1s --unit=network-undo`
  to restore it and reboot; after the playbook reconnects it stops
  `network-undo.timer`.
- **SMART baseline** of the 850 EVO before the server runs, and a long self-test.
- **Portability checks** written as WHEN/THEN, so each passes or fails.

## Facts it rests on

- An empty root password disables root and gives the first user `sudo`:
  https://www.debian.org/releases/trixie/amd64/ch06s03.en.html#user-setup-root
- *Standard system utilities* installs the packages of priority standard
  (https://www.debian.org/releases/trixie/amd64/ch06s03.en.html#pkgsel); among
  them `reportbug` and `apt-listchanges` depend on `python3`, and
  `apt-listchanges` on `python3-apt`, while `smartmontools` and `lm-sensors` are
  optional (https://deb.debian.org/debian/dists/trixie/main/binary-amd64/Packages.xz).
- The netinst image installs non-free firmware it detects (`firmware-iwlwifi`,
  `firmware-realtek`): https://www.debian.org/releases/trixie/amd64/ch02s02.en.html
- The installer writes a Wi-Fi passphrase into `/etc/network/interfaces` as
  `wpa-psk` and makes the file readable by root only: netcfg `write_interface.c`,
  `finish-install.d/55netcfg-copy-config`.
- NetworkManager ignores interfaces listed in `/etc/network/interfaces` while
  `[ifupdown] managed` is false, its default:
  https://manpages.debian.org/trixie/network-manager/NetworkManager.conf.5.en.html
- NetworkManager's default route metric is 100 for Ethernet and 600 for Wi-Fi:
  NetworkManager `src/core/devices/nm-device.c`
  (`nm_device_get_route_metric_default`).
- `systemd-run --on-active=` creates a transient timer and service, named by
  `--unit=`, and `--timer-property=` sets the timer's properties:
  https://manpages.debian.org/trixie/systemd/systemd-run.1.en.html. A timer
  elapses up to `AccuracySec=` late, one minute by default:
  https://manpages.debian.org/trixie/systemd/systemd.timer.5.en.html
- A FRITZ!Box lists DHCP clients under the host name they send, and these names
  are DNS host names: https://fritz.com/apps/knowledge-base/FRITZ-Box-7582-int/3453_unbekannte-gerate-in-der-mesh-ubersicht.
  Since FRITZ!OS 8.50 or 8.51, by model, it no longer hands out `fritz.box` as
  the search domain, so clients must ask for the full name:
  https://download.avm.de/fritzbox/fritzbox-7590/other/fritz.os/info_en.txt
- QEMU's user-mode network forwards the guest's DNS queries to the host's first
  DNS server: libslirp `slirp.c` (`get_dns_addr`).
- ZBOX mini PCs offer "AC Power Loss / Resume" in their setup; the FAQ names no
  model (zotac.com refuses automated clients):
  http://web.archive.org/web/20251226112441/http://www.zotac.com/faq/how-activate-ac-power-loss-resume-zbox-mini-pc
- One owner reported a CI520 of the same series that no longer booted after
  standby until the BIOS battery was reconnected:
  https://forum.kodi.tv/showthread.php?pid=1926120
- Windows can turn mDNS off per network profile through its firewall rule
  *mDNS (UDP-In)*: https://techcommunity.microsoft.com/blog/networkingblog/mdns-in-the-enterprise/3275777
- An iOS app resolves `.local` names only with the *Local Network* permission:
  https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy.
  Android resolves `.local` names since November 2021, except over mobile data
  and VPN: https://source.android.com/docs/core/ota/modular-system/dns-resolver#mdns-local-resolution
- Ansible's check mode adds no apt repository, so the pinned Docker packages are
  missing in a check run on a fresh box: ansible `apt.py` (`install`,
  `package_status`).

## Files it owns

`infrastructure/provisioning/inventory/production/`, the box entry in
`infrastructure/provisioning/ssh.config`, `infrastructure/provisioning/role/network/`
and its line in `playbook/site.yml`, the measurement tables in
`docs/hardware.md`, the box's sections of `docs/operations.md`, and the box's
row in `README.md`.

## Steps

- [ ] **At the box**: BIOS settings; check the thermal pad for leftover film;
      make the Debian 13 netinst stick.
- [ ] **At the box**: install Debian as decided, over the cable; log in over SSH
      from Windows.
- [ ] **At the FRITZ!Box**: check that it lists the box as `minecraft`, and fix
      its IPv4 address.
- [ ] Copy the public key from PowerShell, as Windows has no `ssh-copy-id`:
      `Get-Content $env:USERPROFILE\.ssh\id_ed25519.pub | ssh ansible@minecraft.fritz.box "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"`;
      test it in a second session; add the sudoers drop-in.
- [ ] Run `ansible-playbook --inventory ./inventory/production --check --diff --tags common`;
      `inventory/production/hosts.yml` and the `ssh.config` entry are written.
- [ ] Apply the production playbook with `--tags common,docker`; the `common`
      and `docker` roles already pass on the practice VM
      (`docs/practice_environment.md`).
- [ ] Record `smartctl --all`, which the `common` role installed, start
      `smartctl --test=long`, and put attributes 177 and 241 and the result in
      `docs/hardware.md`.
- [x] Write the `network` role with the automatic undo; on the practice target
      it handed `eth0` to NetworkManager, kept key-only SSH across a reboot,
      reported `changed=0` on the next run, and its undo restored the old files
      and rebooted when the run skipped the cancel.
- [ ] **Stop for the user**, with a monitor and keyboard at the box: apply the
      `network` role over the cable, prove the undo with
      `--skip-tags network_cancel_undo` on a run that changes something, and
      check that the FRITZ!Box still lists the box as `minecraft`. On the box
      the handover cuts the playbook's session, which the practice target's
      TAP card keeps (`AGENTS.md` → *Agent Autonomy*).
- [ ] Check the Geyser pin against the current Bedrock release
      (`docs/operations.md` → *Bedrock Updates*), then apply the `minecraft`
      role.
- [ ] Pregenerate a 1,500-block radius with Chunky; one Java and one Bedrock
      player explore; record the duration, MSPT, the server's memory and CPU
      package temperatures in `docs/hardware.md`. Goes on only with MSPT below
      50 and no thermal throttling; otherwise stop for the user with the
      numbers, to lower the view distance or the heap, or to replace the box
      (`docs/hardware.md` → *Why This Machine*).
- [ ] Copy a backup to `.local/backups/` and restore it on the practice VM
      (`docs/operations.md` → *Restore*).
- [ ] Save a Wi-Fi network on the box with `nmcli`, then run the portability
      checks below; write the results and the procedure for moving the box into
      `docs/operations.md`; delete this plan.

Portability checks:

- WHEN the power button is pressed once with a player online, THEN the log shows
  the world saved before the box turns off.
- WHEN the box is plugged in after a move, THEN it powers on and the server
  accepts a player without anyone logging in.
- WHEN a PC on the same network opens the multiplayer screen, THEN the server is
  listed under *LAN*.
- WHEN a Windows PC joins at `minecraft.local`, THEN it connects.
- WHEN a PC or phone at home joins at `minecraft.fritz.box`, THEN it connects.
- WHEN a phone adds `minecraft.local` with port 19132, THEN it connects.
- WHEN the cable is pulled while a known Wi-Fi is in range, THEN the server is
  reachable again over Wi-Fi within a minute.
- WHEN the box boots with the router's internet unplugged, THEN the server
  starts; joining needs the internet, because `ONLINE_MODE=true`.

## Risks

- On the practice target the network role hands over only `eth0`, while the
  TAP card that carries the playbook stays with ifupdown, so the reconnect
  after a cut session is first tried on the box; a monitor and keyboard are the
  fallback if the undo fails.
- The CPU reached 96 °C in a CPU-only stress test in a 2014 review, so Chunky may
  throttle; MSPT decides, temperatures are recorded.
- Windows can disable mDNS per network profile, and whether Minecraft on a phone
  resolves `minecraft.local` through the system resolver is unknown; an iPhone
  needs the app's *Local Network* permission.
- Geyser's cost is unpublished. On the practice VM, which measures the host
  rather than the box, Bedrock alone took 7 to 8 ms MSPT and 3.5 GB against
  2.9 ms for Java alone; on the box it competes with a 4 GB heap in 8 GB.
- The 850 EVO is from 2014: backups count only off the box.
- `minecraft.fritz.box` resolves only behind a FRITZ!Box that is the first DNS
  server, so production runs elsewhere use the box's current address with
  `--extra-vars ansible_host=…`.
- If another device on the network is already called `minecraft`, the FRITZ!Box
  gives the box another name; the FRITZ!Box check catches it.
