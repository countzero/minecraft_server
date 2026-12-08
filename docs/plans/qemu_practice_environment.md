# QEMU Practice Environment

Moves the practice VMs in `infrastructure/` from VirtualBox to QEMU, on a base
box this repository builds and publishes itself.

## Goal

The practice VMs run on QEMU under the Windows Hypervisor Platform, beside the
other QEMU VMs of the host, and nothing they need lives outside this
repository and public downloads. One playbook still provisions either the VM or
the box; the inventory is the only switch.

## Decisions

- **Two VMs as before**: `minecraft-server-local` (10.0.0.60) mimics the box,
  `minecraft-server-ansible` (10.0.0.61) runs Ansible against it and the box.
  Rejected: Ansible in WSL, which reverses the controller decision in
  `docs/practice_environment.md`.
- **A TAP adapter per VM**, `mc-local` and `mc-ansible`, on which the host holds
  the VM's address plus 100 as a `/32` and routes to the VM; a user-mode card
  carries SSH on `127.0.0.2:40060` and `:40061`. These values collide with no
  other QEMU VM of the host.
- **No bridged adapter.** QEMU on Windows reaches the home network only through
  a TAP bridge, unreliable over Wi-Fi, or a router route; a port proxy carries
  no UDP. Java and Bedrock are tested from Windows over the TAP route, phones on
  the box. Rejected: a FRITZ!Box route to 10.0.0.0/24 with forwarding on
  Windows, which turns the PC into a router.
- **An own base box, built with Packer** from the Debian 13 netinst image with
  the choices the box gets by hand (`docs/plans/box_setup.md` → *Decisions*):
  no desktop, *SSH server* and *standard system utilities*, root disabled, BIOS,
  ifupdown. The VM names its cards `eth0` and `eth1`, as the build and the
  Vagrantfile put the first card in different PCI slots. The box carries no SSH
  host keys and no machine-id, so every VM made from it gets its own. Rejected:
  `debian/trixie64`, a box of a different install, and `cloud-image/debian-13`,
  which brings cloud-init and netplan.
- **The box is a GitHub release asset** of its own, tagged
  `box-debian-13-amd64-<date>` and not marked latest, so the server's releases
  stay what `/releases/latest` serves. `machines.rb` pins its SHA-256 and tries
  the local build in `.local/boxes/` first.
- **`provisioning/` reaches the controller over an SMB share** of the host with
  a local account of its own and a random password, mounted by the controller's
  shell provisioner, so an edit on Windows is live in the next run and a file
  written in the VM lands in the repository. Rejected: rsync, which leaves a run
  started with `vagrant ssh` on stale files.
- **What only a VM needs stays outside Ansible**: `guest.sh` gives the VM its
  TAP address, a firewall against the host's loopback, which QEMU's user-mode
  network exposes as 10.0.2.2, and a clock check for a host that slept. The
  roles never learn they run in a VM.
- **The controller reaches the box as `minecraft.fritz.box`**, resolved by the
  FRITZ!Box from the box's DHCP host name, as fertilizer_management's controller
  resolves its servers through DNS (`docs/plans/box_setup.md` → *Decisions*).
- **Windows-only host code**, written for this repository; nothing is copied
  from the private repositories that run QEMU on the same host.

## Facts it rests on

- vagrant-qemu reads boxes of the provider `libvirt`, a qcow2 `box.img`; with
  `net_device = nil` it adds no network card and `ssh_host`/`ssh_port` name the
  SSH endpoint; on Windows it needs `no_daemonize`: vagrant-qemu `plugin.rb`
  (`box_format: "libvirt"`), `action/import.rb`, `driver.rb` (`start`).
- `bento/debian-13` publishes no libvirt or qemu provider:
  https://app.vagrantup.com/api/v2/box/bento/debian-13
- QEMU's user-mode network forwards the guest's DNS queries to the host's first
  DNS server without reading the Windows hosts file: libslirp `slirp.c`
  (`get_dns_addr`), `socket.c` (`sotranslate_out4`).
- A FRITZ!Box lists DHCP clients under the host name they send, and these names
  are DNS host names: https://fritz.com/apps/knowledge-base/FRITZ-Box-7582-int/3453_unbekannte-gerate-in-der-mesh-ubersicht
  On this host, the PC's own name under `fritz.box` resolves through Windows.
- Each GitHub release asset must be under 2 GiB, with no limit on a release's
  total size or bandwidth:
  https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases
- `gh release create --latest=false` keeps a release from being marked latest:
  https://cli.github.com/manual/gh_release_create
- tap-windows6 publishes no checksums; its `dist.win10.zip` carries `devcon.exe`
  and the attestation-signed driver: https://github.com/OpenVPN/tap-windows6/releases
- qemu.org links Stefan Weil's Windows installers: https://www.qemu.org/download/#windows

## Files it owns

`infrastructure/box/`, `infrastructure/library/`, `infrastructure/scripts/`,
`infrastructure/configuration/`, `infrastructure/Vagrantfile`, `.gitignore`,
`docs/practice_environment.md`, the practice VM rows of `docs/operations.md` →
*Joining*, a section *Base Box Releases* in `docs/version_control.md`, and
`AGENTS.md` → *Privacy*.

## Steps

- [ ] Write the box recipe and `build_box.ps1`; build the box into
      `.local/boxes/`.
- [ ] Boot the box once and check: `eth0` gets an address by DHCP, the disk is
      `/dev/vda`, `debconf-show grub-pc` names an install device, `python3` and
      `python3-apt` are installed, and the image has no SSH host keys.
- [ ] Write `qemu_host.rb`, `prepare_qemu_network.ps1`, `guest.sh`, and rewrite
      `machines.rb` and the `Vagrantfile` for QEMU.
- [ ] Copy the VirtualBox target's backups to `.local/backups/practice_vm/`,
      then destroy the VirtualBox VMs, only while no other session uses them.
- [ ] `vagrant up`; then check: a second run reports `changed=0`, Java joins
      at `minecraft-server-local.home.arpa` and Bedrock for Windows at
      `10.0.0.60:19132`, TCP 25575 does not answer from Windows, a backup runs,
      `vagrant halt` leaves the other QEMU VMs running, and
      `getent hosts fritz.box` answers in the controller.
- [ ] Publish the box release.
- [ ] Move what stays true into `docs/practice_environment.md`,
      `docs/operations.md`, `docs/version_control.md` and `AGENTS.md`; delete
      this plan.

## Risks

- `minecraft.fritz.box` resolves in the controller only while the FRITZ!Box is
  the first DNS server Windows reports; a VPN or a DNS server set by hand
  breaks it for Windows too.
- Public Windows builds of QEMU new enough to reboot a guest under the Windows
  Hypervisor Platform are release candidates, signed with an expired
  certificate, which Smart App Control blocks.
- The SMB share answers on the home network where Windows' firewall allows file
  sharing; a random password guards it.
- The VM boots with BIOS and names its cards `eth0`, the box boots with UEFI and
  predictable names; no role depends on either.
