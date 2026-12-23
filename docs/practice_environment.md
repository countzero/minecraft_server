# Practice Environment

Read when starting, using or rebuilding the practice VMs, or running a role
against them.

## Machines

Both run on QEMU under the Windows Hypervisor Platform, defined in
`infrastructure/configuration/machines.rb`.

| Machine                    | Address   | What it does                                                       |
| -------------------------- | --------- | ------------------------------------------------------------------ |
| `minecraft-server-local`   | 10.0.0.60 | The target: mimics the box, has no Ansible on it                   |
| `minecraft-server-ansible` | 10.0.0.61 | The controller: runs Debian's `ansible` against the target and box |

Each VM has two network cards. `eth0` is QEMU's user-mode network: the VM's way
out, and SSH from Windows through a forward on `127.0.0.2`. `eth1` sits on a TAP
adapter of its own (`mc-local`, `mc-ansible`), on which Windows holds the VM's
address plus 100 and routes to the VM, so Windows reaches 10.0.0.60 and .61 and
the VMs reach each other through Windows. Nothing on the home network reaches
the VMs.

Each is reached as `<machine>.home.arpa` from the other, through `/etc/hosts`;
the controller reaches the box as `minecraft.fritz.box`, which the FRITZ!Box
resolves. The controller sees `infrastructure/provisioning/` as
`/home/vagrant/provisioning`, an SMB share of Windows, so an edit on Windows is
live in the next run and a file written in the VM lands in the repository.

## Why It Looks Like This

- **A controller VM**, because Windows without WSL is not a supported Ansible
  control node
  ([Ansible](https://docs.ansible.com/ansible/latest/installation_guide/intro_installation.html)).
- **Two VMs, not one**: Ansible on the target would make it unlike the box, and
  rebuilding the target keeps the controller.
- **QEMU under the Windows Hypervisor Platform**, beside the other QEMU VMs of
  the host. Its network on Windows has no host-only mode and no reliable bridge
  over Wi-Fi, hence the TAP adapters and no way in from the home network.
- **An own base box** (*Base Box*): `bento/debian-13` has no build for QEMU, and
  the box this repository builds starts from the same install as the box, so the
  playbook meets the same state on both.
- **What only a VM needs stays outside Ansible**: `configuration/guest.sh` gives
  each VM its TAP address, a firewall against Windows' loopback, which QEMU's
  user-mode network exposes as 10.0.2.2, and a clock check that steps the clock
  after Windows slept. The roles never learn they run in a VM.
- **The local inventory is Ansible's default** (`ansible.cfg`), so the box is
  reached only with an explicit `--inventory ./inventory/production`.
- **Docker CE pinned to exact package versions** in the `docker` role, so the VM
  and the box run the same engine. Unattended-upgrades covers Debian's archive,
  not Docker's repository, so the engine moves only when the pins move.
- **The host's SSH key** (`~/.ssh/id_ed25519.pub`) is read when Vagrant runs and
  authorized on both VMs, so no key is tracked. The controller reaches the target
  and the box with it through agent forwarding; the Vagrantfile runs the
  playbook over Windows' own OpenSSH, because Vagrant's provisioners forward no
  agent ([hashicorp/vagrant#12062](https://github.com/hashicorp/vagrant/issues/12062)).

## Setup on Windows

1. Windows 11 with the *Windows Hypervisor Platform* feature on
   (`Enable-WindowsOptionalFeature -Online -FeatureName HypervisorPlatform`,
   then reboot).
2. Vagrant, Packer and QEMU on `PATH`; `machines.rb` names the oldest QEMU it
   accepts, and `qemu-system-x86_64 -accel help` must list `whpx`. qemu.org links
   the Windows builds (https://www.qemu.org/download/#windows); Smart App
   Control blocks builds that are not signed.
3. `vagrant plugin install vagrant-qemu --plugin-version <version in machines.rb>`.
4. Keep the OpenSSH agent running with the key loaded: `ssh-add -l` lists it.
5. To join the target's server and to log in to the VMs by name from Windows,
   add both to the hosts file (admin rights):

   ```Text
   10.0.0.60 minecraft-server-local.home.arpa
   10.0.0.61 minecraft-server-ansible.home.arpa
   ```

6. Copy `infrastructure/provisioning/.env.example` to `.env` beside it and fill
   it in; the playbook stops without it, and an empty `BACKUP_NAS_SHARE` leaves
   the NAS backup off (`docs/operations.md` → *Backups*).

The first `vagrant up` asks once for administrator rights:
`infrastructure/scripts/prepare_qemu_network.ps1` downloads the TAP driver,
creates the TAP adapters and shares `infrastructure/provisioning/` with a local
account of its own, whose password it keeps under `%LOCALAPPDATA%\minecraft_server`.

VMs created under VirtualBox must go first: `vagrant destroy --force` while
VirtualBox is still installed; the Vagrantfile refuses to start until then.

## Daily Use

Run in `infrastructure/`.

| Task                                            | Command                                                                                                                                                    |
| ----------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Start both VMs; the first start provisions them | `vagrant up`                                                                                                                                               |
| Run the whole playbook                          | `vagrant provision minecraft-server-ansible`                                                                                                               |
| Run one role on the target                      | `vagrant ssh minecraft-server-ansible -- 'cd ~/provisioning && ansible-playbook playbook/site.yml --limit minecraft-server-local.home.arpa --tags docker'` |
| Show what a run would change                    | add `--check --diff` to the `ansible-playbook` call                                                                                                        |
| Open a shell on the target                      | `vagrant ssh minecraft-server-local`                                                                                                                       |
| Open a shell on the controller with your agent  | `ssh -A vagrant@minecraft-server-ansible.home.arpa`                                                                                                        |
| Stop both VMs                                   | `vagrant halt`                                                                                                                                             |
| Rebuild the target from scratch                 | `vagrant destroy minecraft-server-local --force; vagrant up minecraft-server-local; vagrant provision minecraft-server-ansible`                            |

A shell opened with `ssh -A` carries your key on, so Ansible and `ssh` in the
controller reach the target and the box; `vagrant ssh` forwards it as well. A
rebuilt VM has a new host key, which `ssh-keygen -R <name>` clears from
Windows' `known_hosts`.

A `vagrant up` of an existing VM does not provision it; `vagrant provision` does.
A run against a provisioned target reports `changed=0`; anything else is a role
that is not idempotent.

## Sharing the VMs

The VMs are one machine-wide resource: their names and addresses are fixed. A
session that destroys or provisions them while another tests on them breaks that
test, so `vagrant destroy` and `vagrant provision` run only when no other
session uses the VMs, and every other change runs one role with `--limit` and
`--tags` (*Daily Use*). Every call carries a timeout (`AGENTS.md` →
*Long-Running Commands*). The target may reboot itself at 07:30 UTC
(`docs/operations.md` → *Start and Stop*).

## Base Box

`infrastructure/box/` builds the base box with Packer from the Debian netinst
image, with the installer answers the box's stick gets as well
(`http/shared.cfg`); `http/preseed.cfg` adds the VM's own. It differs from the
box where a VM must:

- the first user is `vagrant`, with Vagrant's insecure keys, which Vagrant
  replaces at the first start, and passwordless `sudo`;
- BIOS instead of UEFI, the disk is `/dev/vda`, and the network cards are named
  `eth0` and `eth1`, as the build and the Vagrantfile put the first card in
  different PCI slots;
- no SSH host keys and an empty machine-id, so each VM generates its own at its
  first boot.

`.\infrastructure\box\build_box.ps1` builds it into `.local/boxes/` with its
SHA-256 in a few minutes, and `vagrant up` takes it from there. A new build
gets the date in its name, because Vagrant never replaces a box it already has
under that name; `machines.rb` then takes the new name and checksum. Each build
`machines.rb` names is kept as a release of the repository
(`docs/version_control.md` → *Base Box Releases*), from which
`gh release download box-debian-13-amd64-<date> --dir .local/boxes` restores it
on another PC instead of a new build.

## Limits

The VMs cannot stand in for the box everywhere:

- The `network` role's play is for the box only. A trial on the target, with a
  playbook of its own that applies the role there, hands `eth0` to
  NetworkManager while the TAP card, listed in `/etc/network/interfaces.d/`,
  stays with ifupdown; it leaves the target unlike the box, which a rebuild
  undoes.
- Nothing on the home network reaches the VMs: the *LAN* list, `.local` names
  and phones are tests of the box.
- SMART, sensors, temperatures and MSPT describe the host, not the box.
