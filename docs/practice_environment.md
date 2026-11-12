# Practice Environment

Read when starting, using or rebuilding the practice VMs, or running a role
against them.

## Machines

Both run on the VirtualBox host-only network 10.0.0.0/24, defined in
`infrastructure/configuration/machines.rb`.

| Machine                    | Address   | What it does                                                       |
| -------------------------- | --------- | ------------------------------------------------------------------ |
| `minecraft-server-local`   | 10.0.0.60 | The target: mimics the box, has no Ansible on it                   |
| `minecraft-server-ansible` | 10.0.0.61 | The controller: runs Debian's `ansible` against the target and box |

The target also has a bridged adapter on the home network, so a phone reaches
its server: the router assigns its address, and Windows finds it as
`minecraft-server-local.local`. `machines.rb` bridges the first host adapter
that is up with a routable address; `MINECRAFT_SERVER_BRIDGE` names another one.

Each is reached as `<machine>.home.arpa` from the other, through `/etc/hosts`.
The controller sees `infrastructure/provisioning/` as
`/home/vagrant/provisioning`, a VirtualBox synced folder, so an edit on Windows
is live in the next run.

## Why It Looks Like This

- **A controller VM**, because Windows without WSL is not a supported Ansible
  control node
  ([Ansible](https://docs.ansible.com/ansible/latest/installation_guide/intro_installation.html)).
- **Two VMs, not one**: Ansible on the target would make it unlike the box, and
  rebuilding the target keeps the controller.
- **Base box `bento/debian-13`**, pinned in `machines.rb`: `debian/trixie64` has
  only a libvirt build and Debian stopped maintaining Vagrant images, and an own
  Packer box would need a mirror to host it.
- **The local inventory is Ansible's default** (`ansible.cfg`), so the box is
  reached only with an explicit `--inventory ./inventory/production`.
- **Docker CE pinned to exact package versions** in the `docker` role, so the VM
  and the box run the same engine. Unattended-upgrades covers Debian's archive,
  not Docker's repository, so the engine moves only when the pins move.
- **The host's SSH key** (`~/.ssh/id_ed25519.pub`) is read when Vagrant runs and
  authorized on both VMs, so no key is tracked. The controller reaches the target
  with it through agent forwarding, which works for its provisioner only through
  a trigger that runs `vagrant ssh`
  ([hashicorp/vagrant#12062](https://github.com/hashicorp/vagrant/issues/12062)).

## Setup on Windows

1. Install VirtualBox and a Vagrant release that supports it; VirtualBox 7.2
   needs Vagrant 2.4.9 or newer.
2. Keep the OpenSSH agent running with the key loaded: `ssh-add -l` lists it.
3. To join the target's server from Windows, add
   `10.0.0.60 minecraft-server-local.home.arpa` to the hosts file (admin rights).

## Daily Use

Run in `infrastructure/`.

| Task                                            | Command                                                                                                                                                    |
| ----------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Start both VMs; the first start provisions them | `vagrant up`                                                                                                                                               |
| Run the whole playbook                          | `vagrant provision minecraft-server-ansible`                                                                                                               |
| Run one role on the target                      | `vagrant ssh minecraft-server-ansible -- 'cd ~/provisioning && ansible-playbook playbook/site.yml --limit minecraft-server-local.home.arpa --tags docker'` |
| Show what a run would change                    | add `--check --diff` to the `ansible-playbook` call                                                                                                        |
| Open a shell on the target                      | `vagrant ssh minecraft-server-local`                                                                                                                       |
| Stop both VMs                                   | `vagrant halt`                                                                                                                                             |
| Rebuild the target from scratch                 | `vagrant destroy minecraft-server-local --force; vagrant up minecraft-server-local; vagrant provision minecraft-server-ansible`                            |

A `vagrant up` of an existing VM does not provision it; `vagrant provision` does.
A run against a provisioned target reports `changed=0`; anything else is a role
that is not idempotent.

## Sharing the VMs

The VMs are one machine-wide resource: their names and addresses are fixed. A
session that destroys or provisions them while another tests on them breaks that
test, so `vagrant destroy` and `vagrant provision` run only when no other
session uses the VMs, and every other change runs one role with `--limit` and
`--tags` (*Daily Use*). Every call carries a timeout (`AGENTS.md` →
*Long-Running Commands*).

## Base Box Quirks

The bento box differs from a fresh Debian install in ways the setup corrects,
each at the line that does it:

- GRUB's install device is empty, so the first upgrade of `grub-pc` fails;
  `machines.rb` selects `/dev/sda` before Ansible runs.
- `10periodic` turns off the automatic updates and the `apt-daily` services are
  masked; the `common` role overrides the one and unmasks the other.
- Its Debian point release is older than the current one; the `common` role
  upgrades it.

## Limits

The VMs cannot stand in for the box everywhere:

- Vagrant configures the target's network through ifupdown, so the `network`
  role is tested on the box only.
- The target's first default route is the NAT adapter, which carries the *LAN*
  list announcement away from the home network; the list is a box test.
- The bridged adapter runs over the host's Wi-Fi, through which IPv6 may be
  unreliable: one Java join at `minecraft-server-local.local` timed out while
  later ones over IPv4 joined, and the cause was not captured.
- SMART, sensors, temperatures and MSPT describe the host, not the box.
