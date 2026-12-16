# Box Setup

Installs Debian on the box from a preseeded stick built in `infrastructure/box/`,
adds the `network` role and the production inventory, and measures and tests the
box.

## Goal

The box is installed without a question and with the answers the practice VM
gets, runs the same playbook, prefers a cable and falls back to Wi-Fi, starts the
server on its own after power-on, and its limits are measured rather than
estimated. The hand install ticked the GNOME desktop, whose login screen
suspends the box, which then drops off the network.

## Decisions

- **BIOS**: power on after AC power loss, *Boot OS Selection* "UEFI Win7",
  Fast Boot off; the stick starts from *Save & Exit* → *Boot Override*, as F8
  did not open the boot menu. No suspend. "UEFI Win7" is UEFI with the CSM,
  under which Linux on these boards also boots without a monitor. The setup
  shows no Secure Boot item. Rejected: "UEFI Win8", under which Linux on these
  boards hangs without a monitor; "Legacy only", under which the installer asks
  for the boot loader's disk.
- **Debian 13 netinst over Wi-Fi, installed unattended from a preseeded
  stick**, because the box has no cable where it stands and a hand install
  ticks the GNOME desktop by default: hostname `minecraft`, no desktop,
  *SSH server* and *standard system utilities*, `python3` and `python3-apt`
  named for Ansible, the whole internal disk. The installer joins a visible
  2.4 GHz network on channels 1 to 11 with WPA2, alone or mixed with WPA3 while
  the FRITZ!Box keeps its compatibility option for older devices on; it cannot
  join WPA3 alone. It writes the passphrase into `/etc/network/interfaces`,
  readable by root only, until the `network` role's handover removes that
  stanza. Rejected: removing the desktop from the hand install, because the
  desktop brought NetworkManager, which then holds the Wi-Fi.
- **The stick**: `infrastructure/box/build_stick.ps1` takes the netinst image
  pinned in `debian-13-amd64.pkr.hcl`, checks its SHA-256, and in a
  `debian:trixie` container, which gets its files by `docker cp` because the
  Docker daemon runs in a VM that sees no folder of this repository, appends
  the answer files and the Windows public key to both installer initrds (`install.amd/initrd.gz` and
  `install.amd/gtk/initrd.gz`), rewrites their lines in `md5sum.txt` and
  repacks with `xorriso … -boot_image any replay` into `.local/sticks/`.
  Both initrds, because the menu's default *Graphical install* and the BIOS
  menu's speech-synthesis timeout boot the graphical one; the boot menu stays as
  Debian ships it. Written with Rufus in ISO mode, partition scheme GPT for
  UEFI (non CSM), FAT32, as the box's firmware starts that stick in UEFI mode;
  the answers sit in the initrds, which ISO mode copies unchanged. Rejected:
  Rufus's DD mode, whose stick the box's firmware starts only in legacy mode;
  Rufus's file-adding option, which is for Windows only; `preseed/url`, which
  loads only after the network the preseed configures.
- **One shared answer file**: `infrastructure/box/http/shared.cfg` holds what
  the practice VM and the box share (locale, tasks, root disabled, the atomic
  partitioning and its confirmations); `http/preseed.cfg` keeps the VM's own
  answers (user `vagrant`, `/dev/vda`) and `stick/preseed.cfg` the box's. Both
  pull it in with `preseed/include`, and the Packer boot line stays. An
  included file overrides the one including it, so the files never set the same
  key.
- **The box's answers**: `debconf/priority critical`, without which the
  installer stops at its list of Wi-Fi networks; `netcfg/choose_interface auto`,
  which falls back to the Wi-Fi card when no cable has link;
  `netcfg/wireless_show_essids manual`, because a preseeded network name counts
  only when the scan lists it; the disk chosen in
  `partman/early_command` as the first disk udev does not put on USB, leaving
  the question open when none qualifies; `partman-efi/non_efi_system true` and
  `grub-installer/force-efi-extra-removable true` for the 2014 firmware;
  `preseed/late_command` installs the public key for `ansible` (0700, 0600) and
  `/etc/sudoers.d/ansible` (0440), checked with `visudo -c`.
- **Secrets from `.env`**: `BOX_WIFI_SSID`, `BOX_WIFI_PASSPHRASE` and
  `BOX_ANSIBLE_PASSWORD` in `infrastructure/provisioning/.env`, under its
  character subset. The script hands them to the container through the
  environment, which writes the Wi-Fi answers and the password's SHA-512 crypt
  hash into a generated answer file, so only the image in `.local/sticks/` and
  the stick hold them. The password comes from `openssl rand -hex 8`, whose
  digits and letters a to f sit on the same keys on a US and a German keyboard.
  The public key is read at build time, so no key and no user name is tracked.
- **Root password left empty**, so root is disabled and the first user gets
  `sudo`. That user is named `ansible`, a name that says what logs in and
  reveals nobody; the preseed's sudoers drop-in gives it passwordless `sudo`,
  because an agent cannot type a password. It has a password of its own, so the
  console stays a way in when the network fails. Rejected: a locked account,
  which leaves only an `init=/bin/bash` boot.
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
  with `nmcli` and never enter the repository, and the role never removes a
  connection it did not create. The Wi-Fi the box runs on is saved as a profile
  before the handover, which otherwise leaves the box offline until the undo;
  the passphrase is read with `read -rs`, never typed into a command line. It also turns SSH to key-only
  (`PasswordAuthentication no`), refusing while the `ansible` user has no
  authorized key.
- **Automatic undo** for every network or SSH change: before applying, the role
  backs up the old configuration and schedules
  `systemd-run --on-active=5min --timer-property=AccuracySec=1s --unit=network-undo`
  to restore it and reboot; after the playbook reconnects it stops
  `network-undo.timer`. The undo restores `/etc/network/interfaces` readable
  by root only, because the installer's copy holds the Wi-Fi passphrase. A
  marker file holds the undo pending, and the enabled
  `network-undo-at-boot.timer` runs it five minutes after a reboot inside that
  window, as the transient timer does not survive one; the cancel removes the
  marker and the backup of the passphrase. The handover refuses to start while
  the old file joins a Wi-Fi network and no saved profile connects on its own.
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
  `firmware-realtek`): https://www.debian.org/releases/trixie/amd64/ch02s02.en.html.
  The AC 3160 loads `iwlwifi-3160-17.ucode`: linux `iwlwifi/cfg/7000.c`.
- Debian advises writing its images to the stick unchanged:
  https://www.debian.org/releases/trixie/amd64/ch04s03.en.html. Rufus's DD
  mode writes the image byte for byte, and its installation options are for
  Windows only: https://github.com/pbatard/rufus/wiki/FAQ, Rufus
  `src/format.c` (`WriteDrive`). On the box, the stick written in DD mode got
  no UEFI entry under *Boot Override*, only "Launch EFI Shell", and started in
  legacy mode only; written in ISO mode as GPT on FAT32 it started in UEFI
  mode and installed without a question. An AMI Aptio setup that lists no
  UEFI entry for a Debian stick written with `dd`:
  https://superuser.com/questions/1878777/no-boot-option-for-usb-boot-in-aptio-setup-ami-2-22
- On ZBOX boards of this generation "uEFI Win7" keeps the CSM on, as the manual
  pairs it with the *Launch Storage OpROM policy* only the CSM has:
  https://www.manualslib.com/manual/862781/Zotac-Zbox.html?page=28. On AMI
  boards with the same menu, Linux hung without a monitor under "UEFI Win8" and
  booted under "UEFI Win7": https://unix.stackexchange.com/questions/794014.
  ZOTAC names F8 for the boot menu (http://www.zotac.com/lv-ru/faq/how-install-os-zbox-mini-pc,
  read as a search snippet), which did not react on the box.
- On a machine with enough RAM and disk, tasksel preselects the desktop and
  GNOME and then leaves *SSH server* unticked: tasksel `tests/desktop`,
  `tests/server`. GNOME's power plugin suspends after 900 s on mains power, the
  GDM login screen included, and Debian keeps that default: gnome-settings-daemon
  `org.gnome.settings-daemon.plugins.power.gschema.xml.in`, gdm3
  `debian/greeter.dconf-defaults`, https://bugs.debian.org/893964. It does not
  inside a VM: gnome-settings-daemon `gsd-power-manager.c`.
- With `network-manager` installed, the installer hands the network to it and
  leaves `/etc/network/interfaces` with loopback only; without it, ifupdown:
  netcfg `finish-install.d/55netcfg-copy-config`.
- The installer loads a `preseed.cfg` at the initrd's root without a boot
  parameter, before the first question:
  https://www.debian.org/releases/trixie/amd64/apbs02.en.html. *Install* boots
  `install.amd/initrd.gz`, *Graphical install*, the default, and the speech
  entries boot `install.amd/gtk/initrd.gz`, and the BIOS menu starts speech
  synthesis after 30 seconds: debian-cd `tools/boot/trixie/boot-x86`, the
  installer's `debian-cd_info.tar.gz` (`gtk.cfg`, `spkgtk.cfg`). The UEFI menu
  has no timeout, so it waits for Enter: same files, `grub/grub.cfg`.
- An initrd is a series of cpio archives, so one appended with
  `cpio -H newc -A` is read as well:
  https://docs.kernel.org/driver-api/early-userspace/buffer-format.html,
  https://wiki.debian.org/DebianInstaller/Preseed/EditIso. `xorriso
  -boot_image any replay` keeps the image's El Torito and System Area boot
  setup: https://www.gnu.org/software/xorriso/man_1_xorriso.html,
  https://wiki.debian.org/RepackBootableISO
- `preseed/include` resolves a relative name beside the including file, and the
  included file's answers override the including one's:
  https://www.debian.org/releases/trixie/amd64/apbs05.en.html (B.5.3), preseed
  `preseed.sh` (`preseed_location`).
- netcfg asks for the Wi-Fi network at priority high even when it is preseeded,
  so only priority critical skips it: netcfg `wireless.c`
  (`netcfg_wireless_show_essids`), https://bugs.debian.org/687687. With
  `choose_interface auto` and no link, it falls back to the wireless card:
  netcfg `netcfg.c` (`main`), `netcfg-common.c` (`netcfg_get_interface`). A
  preseeded `netcfg/wireless_essid` is taken only when the scan lists it,
  unless `netcfg/wireless_show_essids` is `manual`: netcfg `wireless.c`. The
  passphrase is a `string` of 8 to 63 characters: netcfg
  `debian/netcfg-common.templates`, `netcfg.h`. `netcfg/hostname` overrides a
  name from DHCP: netcfg `dhcp.c` (`netcfg_activate_dhcp`).
- In UEFI mode the atomic recipe adds an EFI system partition on GPT:
  partman-auto `recipes-amd64-efi/atomic`, partman-partitioning
  `lib/disk-label.sh` (`default_disk_label`). partman skips the installer's
  disk only when the whole disk is mounted on `/cdrom`, which misses a USB
  stick mounted by partition, and `list-devices disk` lists the stick:
  partman-auto `lib/auto-shared.sh` (`get_auto_disks`), debian-installer-utils
  `list-devices-linux`. `partman-efi/non_efi_system` false would install for
  BIOS: partman-efi `init.d/efi`.
- `preseed/late_command` runs before the install finishes, with the target at
  `/target`, and `in-target` runs a command chrooted there:
  https://www.debian.org/releases/trixie/amd64/apbs05.en.html (B.5.1),
  debian-installer-utils `in-target`. `passwd/user-password-crypted` takes a
  crypt hash: https://www.debian.org/releases/trixie/amd64/apbs04.en.html.
  `visudo -c` without a path also checks the include files' owner and mode:
  https://manpages.debian.org/trixie/sudo/visudo.8.en.html
- The installer joins WPA/WPA2-PSK networks
  (https://www.debian.org/releases/trixie/amd64/ch06s03.en.html) and never sets
  `key_mgmt`, which wpa_supplicant defaults to `WPA-PSK WPA-EAP`, so no SAE, nor
  `ieee80211w`, so no PMF: netcfg `wpa.c`. A FRITZ!Box in WPA2/WPA3 mode lets
  WPA2 devices without PMF join only with its compatibility option on:
  https://uk.fritz.com/service/knowledge-base/dok/FRITZ-Box-7490/3481_Does-the-FRITZ-Box-support-WPA3.
  The installer puts `wpasupplicant` on the target: netcfg `netcfg.c`.
- Without a country, the world regulatory domain lets a client only listen on
  5 GHz and on channels 12 and 13: wireless-regdb `db.txt`.
- The installer writes a Wi-Fi passphrase into `/etc/network/interfaces` as
  `wpa-psk`, keeps that file for a Wi-Fi install since netcfg 1.182, and makes
  it readable by root only: netcfg `write_interface.c`, changelog 1.182.
- NetworkManager saves a profile from `nmcli connection add` to
  `/etc/NetworkManager/system-connections/` with mode 0600 and autoconnects it
  once the device is managed:
  https://manpages.debian.org/trixie/network-manager/nm-settings-nmcli.5.en.html.
  Its DHCP client ID is the MAC address, while ifupdown's `dhcpcd` sends a DUID,
  so the router sees a new client after the handover: same page,
  https://manpages.debian.org/trixie/dhcpcd-base/dhcpcd.conf.5.en.html
- Shims signed only with Microsoft's 2023 UEFI CA do not boot under Secure
  Boot on firmware that trusts only the 2011 CA:
  https://techcommunity.microsoft.com/blog/linuxandopensourceblog/what-it-teams-need-to-know-about-linux-secure-boot-certificates-expiring-in-2026/4530725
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

`infrastructure/box/`, `infrastructure/provisioning/inventory/production/`, the
box entry in `infrastructure/provisioning/ssh.config`,
`infrastructure/provisioning/role/network/` and its line in `playbook/site.yml`,
the measurement tables in `docs/hardware.md`, the box's sections of
`docs/operations.md`, and the box's row in `README.md`. With the user's consent,
from `docs/plans/nas_backup.md`: the `BOX_*` keys in
`infrastructure/provisioning/.env.example` and `docs/practice_environment.md` →
*Base Box*.

## Steps

- [x] Make the Debian 13.8 netinst stick: SHA256 checked, Rufus in DD mode.
- [x] Split `infrastructure/box/http/preseed.cfg` into `shared.cfg` and the
      VM's own answers, and update `docs/practice_environment.md` → *Base Box*;
      build the base box and compare its installed packages
      (`dpkg-query -W`) with the box `machines.rb` names. A difference stops
      for the user.
- [x] Write `stick/preseed.cfg`, `build_stick.ps1` and the `BOX_*` keys in
      `.env.example`, and build the image.
- [x] Test the image under QEMU with UEFI firmware, attached as a USB disk
      beside an empty disk, over the wired network: *Graphical install* runs
      without a question onto the empty disk, and `ansible` logs in with the key
      and runs `sudo -n true`; `/boot/efi` lands on the empty disk also when the
      stick sorts before it. The Wi-Fi answers stay untested until the box.
- [x] **Stop for the user**: fill in the `BOX_*` keys in `.env`; check that
      the FRITZ!Box's 2.4 GHz network is visible and its compatibility option
      on; build the stick and write it with Rufus in ISO mode as GPT for UEFI
      (non CSM).
- [ ] **At the box**: BIOS settings; check the thermal pad for leftover film.
- [x] **At the box**: boot the stick, press Enter on *Graphical install*, and
      wait for the installed system; the
      hand install holds nothing to keep. `ssh ansible@minecraft.fritz.box`
      from Windows logs in with the key. The box booted in UEFI mode, from
      the whole SSD, without a desktop.
- [ ] Wipe the stick, as it holds the Wi-Fi passphrase.
- [ ] **At the FRITZ!Box**: check that it lists the box as `minecraft`, and fix
      its IPv4 address.
- [x] Run `ansible-playbook --inventory ./inventory/production --check --diff --tags common`;
      `inventory/production/hosts.yml` and the `ssh.config` entry are written.
- [x] Apply the production playbook with `--tags common,docker`; the `common`
      and `docker` roles already pass on the practice VM
      (`docs/practice_environment.md`).
- [x] Record `smartctl --all`, which the `common` role installed, start
      `smartctl --test=long`, and put attributes 177 and 241 and the result in
      `docs/hardware.md`.
- [x] Write the `network` role with the automatic undo; on the practice target
      it handed `eth0` to NetworkManager, kept key-only SSH across a reboot,
      reported `changed=0` on the next run, and its undo restored the old files
      and rebooted when the run skipped the cancel.
- [x] Make the undo restore `/etc/network/interfaces` with mode 0600; prove it
      on the practice target.
- [ ] **Stop for the user**, with a monitor and keyboard at the box: save the
      Wi-Fi the box runs on with `nmcli`, apply the `network` role over it, prove
      the undo with
      `--skip-tags network_cancel_undo` on a run that changes something, and
      check that the FRITZ!Box still lists the box as `minecraft`. On the box
      the handover cuts the playbook's session, which the practice target's
      TAP card keeps (`AGENTS.md` → *Agent Autonomy*).
- [x] Check the Geyser pin against the current Bedrock release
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
- [ ] Run the portability checks below; write the results and the procedures
      for moving the box and for reinstalling it from the stick into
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
  after a cut session is first tried on the box, over Wi-Fi rather than a
  cable; a monitor and keyboard are the fallback if the undo fails.
- After the handover NetworkManager asks the FRITZ!Box with another DHCP client
  ID, so without the fixed IPv4 address the box may come back at a new one.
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
- The USB test in `partman/early_command` is untested on the box: if udev
  reports the stick without a USB bus or path and lists it first, the
  installer targets the stick and fails, rather than touching the internal disk.
- A Wi-Fi name or passphrase with a character outside `.env`'s subset, a space
  for instance, does not fit; the build stops, and the choice returns to the
  user. A wrong passphrase makes the installer ask again in a loop instead of
  stopping.
- The image in `.local/sticks/`, the stick, and the installer's log under
  `/var/log/installer/` (root only) hold the Wi-Fi passphrase in plain text.
- `xorriso`'s replay may miss boot setup it cannot reproduce; the QEMU test
  covers UEFI, the box's mode, and not BIOS.
