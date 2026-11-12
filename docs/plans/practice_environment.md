# Practice Environment

Builds the Vagrant practice environment and the Ansible base roles in
`infrastructure/`.

## Goal

An agent can change the box's setup without touching the box: it runs the
playbook on a VM that mimics the box, rebuilds that VM when it breaks
something, and only then applies the change to the box. Ansible does not run
natively on Windows, so a second VM runs it.

## Decisions

- **Layout from `fertilizer_management/infrastructure`**: `Vagrantfile`,
  `configuration/machines.rb` and `provisioning/{ansible.cfg, ssh.config,
  inventory/<environment>/hosts.yml, playbook/site.yml, role/<name>/}`. Nothing
  company-specific is copied: no box mirror or its credentials, no
  `authorized_keys` submodule, no `stadtwerk` host names, no proxy, no vault.
- **Two VMs on the existing host-only network 10.0.0.0/24**, defined in this
  order so the target is up before the controller's provisioner runs:
  - `minecraft-server-local` (10.0.0.60): the target, 2 CPUs and about 6 GB like
    the box, no Ansible installed on it.
  - `minecraft-server-ansible` (10.0.0.61): the controller, about 1 GB, primary
    and started by a bare `vagrant up`; it installs Debian's `ansible` package
    and runs the local playbook on every `vagrant up`.
  - Rejected: one VM that is both, because Ansible on the target makes it unlike
    the box and a `vagrant destroy` of the target would take the controller with
    it.
- **Host names** `<machine>.home.arpa`, one line per VM in the Windows hosts file.
- **Base box `bento/debian-13`**, pinned with `box_version`. Rejected:
  `debian/trixie64` (libvirt only), `debian/testing64` (a pre-release snapshot),
  an own Packer box like fertilizer's (needs a mirror to host it).
- **`./provisioning` reaches the controller as a VirtualBox synced folder**, as in
  fertilizer; the bento box ships the Guest Additions this needs.
- **The host's SSH key**: the Vagrantfile reads the user's public key at runtime
  and appends it to both VMs' `authorized_keys`, and SSH agent forwarding lets the
  controller reach the targets with it. Nothing key-related is tracked.
- **Trimmed from the fertilizer copy**: the WinRM, VRDE and Windows branches of
  the Vagrantfile, `library/environment_helper.rb` (fixed CPUs and memory need no
  host detection), the dotfiles of the `common` role, the vault check.
- **`ansible.cfg` sets `inventory = ./inventory/local`**, so the box is reached
  only with an explicit `--inventory ./inventory/production`.
- **Groups**: `ansible-machines` (the controller), `minecraft-machines` (the
  target VM and the box), `portable-machines` (the box only; owned by
  `box_setup.md`). `force_valid_group_names = ignore` allows the dashes.
- **Roles here**: `common` (apt, key-only SSH, smartmontools, lm-sensors,
  unattended-upgrades enabled) and `docker`.
- **Docker CE from Docker's apt repository**, like fertilizer and Docker's
  install guide. Unattended-upgrades covers Debian's security archive only, so
  Docker moves when the playbook runs, never in the middle of a game. Rejected:
  Debian's `docker.io`, whose Compose plugin version would have to be checked
  against `docker_compose_v2`'s minimum.
- **A `docker.service` drop-in with `TimeoutStopSec=180`**, so a shutdown waits
  for the server's save (*Facts it rests on*). A log cap in `daemon.json` keeps
  container logs off the 120 GB disk.

## Facts it rests on

- Windows without WSL is not a supported Ansible control node:
  https://docs.ansible.com/ansible/latest/installation_guide/intro_installation.html
- Vagrant supports VirtualBox 7.2 since 2.4.9:
  https://github.com/hashicorp/vagrant/blob/main/CHANGELOG.md
- `debian/trixie64` offers only the libvirt provider, and Debian stopped
  maintaining Vagrant images: https://vagrantcloud.com/api/v2/box/debian/trixie64,
  https://www.mail-archive.com/debian-cloud@lists.debian.org/msg07119.html
- `bento/debian-13` has a VirtualBox build, and bento's templates install the
  Guest Additions (`packer_templates/scripts/_common/guest_tools_virtualbox.sh`):
  https://portal.cloud.hashicorp.com/vagrant/discover/bento/debian-13
- The VirtualBox 192.168.56.0/21 limit for host-only addresses applies on Linux,
  macOS and Solaris only, and Vagrant skips its check on Windows
  (`plugins/providers/virtualbox/action/network.rb`, `validate_hostonly_ip!`).
- Debian 13's `ansible` package bundles `community.docker` (with
  `docker_compose_v2`) and `community.general` (with `nmcli`):
  https://packages.debian.org/trixie/all/ansible/filelist
- `docker_compose_v2` calls the Docker CLI and needs the Compose plugin 2.18.0 or
  later, no Docker SDK for Python:
  https://docs.ansible.com/ansible/latest/collections/community/docker/docker_compose_v2_module.html
- dockerd waits at shutdown for the longest container `StopTimeout` plus 5 s
  (moby `daemon/daemon.go`, `shutdownTimeout`), but Docker's `docker.service`
  sets no `TimeoutStopSec`, so systemd's default of 90 s
  (`DefaultTimeoutStopSec=`, systemd-system.conf) kills it first.
- Docker CE supports Debian 13: https://docs.docker.com/engine/install/debian/
- A minimal Debian install does not enable unattended-upgrades; the installer
  seeds `enable_auto_updates` false:
  https://lowendbox.com/blog/debians-unattended-upgrades-is-not-enabled-after-you-install-it-why-lets-deep-dive-that/
- The host-only network 10.0.0.0/24 already carries other repositories' VMs at
  .47 to .53 and .123; .60 and .61 are free.

## Files it owns

`infrastructure/Vagrantfile`, `infrastructure/configuration/`,
`infrastructure/provisioning/{ansible.cfg, ssh.config, inventory/local/}`,
`infrastructure/provisioning/role/{common, docker}/`,
`infrastructure/provisioning/playbook/site.yml` (other plans add one line per
role), and `docs/practice_environment.md` with its row in `AGENTS.md` →
*Reference*.

## Steps

- [ ] Write the `Vagrantfile`, `configuration/machines.rb` and the controller's
      inline provisioning; pin `bento/debian-13`.
- [ ] **Stop for the user**: add the two hosts lines on Windows (needs admin
      rights) and confirm `ssh-add -l` lists the key.
- [ ] `vagrant up` both VMs; check that `/home/vagrant/provisioning` is mounted on
      the controller and that it reaches the target with `ansible all -m ping`.
- [ ] Write `ansible.cfg`, `ssh.config` (`Host minecraft-server-*.home.arpa` last,
      after any box entry), `inventory/local/hosts.yml` and `playbook/site.yml`.
- [ ] Write the `common` role; run it twice, the second run reports no change.
- [ ] Write the `docker` role with the drop-in and the log cap; check
      `systemctl show docker --property=TimeoutStopUSec` on the target.
- [ ] `vagrant destroy minecraft-server-local` and `vagrant up` it: the controller
      provisions it from scratch without help.
- [ ] Write `docs/practice_environment.md` (install, daily use, rebuild, running a
      single role) and add its row to `AGENTS.md` → *Reference*; delete this plan.

## Risks

- The bento box's Guest Additions are inferred from its build scripts. Without
  them the synced folder fails; the fallback is an `rsync` folder, which needs
  `rsync` on Windows.
- SSH agent forwarding from Windows through Vagrant needs fertilizer's trigger
  workaround (hashicorp/vagrant#12062) for the always-provisioner.
- Vagrant configures the target's host-only adapter through ifupdown, so the VM
  cannot practice the switch to NetworkManager (`box_setup.md`).
