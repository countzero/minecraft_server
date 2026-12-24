# AGENTS.md

Canonical agent-instruction file for this repository, loaded whole into every
session. It carries the always-on rules as one invariant per area; the contracts
behind them are the documents listed in *Reference*, and work not yet built is a
plan under `docs/plans/`.

## Project Overview

Turns a fanless mini PC into a portable Minecraft Java server for the local
network: Debian 13 without a desktop, Docker, and Paper in the
`itzg/minecraft-server` image, for one or two players. The box is carried to
another home, plugged into power and a network, switched on, and joined. Ansible
provisions it from `infrastructure/provisioning/`; a Vagrant practice environment
in `infrastructure/` runs the same playbook on VMs first. `docs/hardware.md`
describes the machine.

## Scratch Files

Every ad-hoc artifact of an agent session (logs, test output, experimental
scripts) goes under `.tmp/sessions/<session-id>/` at the repository root, with
`<session-id>` from `$env:OPENCODE_SESSION_ID`; `.tmp/` is gitignored. Data that
must outlive a session but never be committed (backups pulled off the box, SMART
output) goes under `.local/`.

## Parallel Sessions

Each plan under `docs/plans/` names the files it owns, so one session per plan
can work beside the others in this working tree; no worktrees, because the VMs'
names and addresses are fixed.

- Any uncommitted change or untracked file you did not create belongs to another
  session: never restore, reset, stash, move or delete it. Run
  `git status --porcelain -u` at task start and again before `git commit`.
- `vagrant destroy` and `vagrant provision` run only when no other session uses
  the practice VMs; every other change runs one role with `--limit` and `--tags`
  (`docs/practice_environment.md` → *Sharing the VMs*).
- A file owned by another plan is changed only after asking the user.

## Agent Autonomy

- On the local inventory (the practice VMs) an agent provisions, tests and
  rebuilds without asking.
- On the production inventory (the box) only changes that ran clean on the
  local inventory, only while no player is online (`rcon-cli list`), and only
  after a fresh backup sits off the box (*Data Safety*).
- Network and SSH changes on the box run only through the `network` role's
  automatic undo, which restores the old setting unless the playbook reconnects
  within five minutes.

## Data Safety

- `ONLINE_MODE` stays `true` for the life of the world: offline mode derives
  every player's UUID from the name, so their inventories no longer match.
- Never run `docker compose down --volumes`, never delete anything under
  `/srv/minecraft_server/backups` or `.local/backups/`, and never forget or
  prune snapshots in a NAS repository by hand.
- The world and its backups live in host folders, never in named volumes; a
  backup counts only once a copy sits off the box, in `.local/backups/` or in
  the NAS repository (`docs/operations.md` → *Backups*).

## Server

- Every image, Paper build, plugin and downloaded binary is pinned in the role
  that installs it, never `latest`; read the release notes before moving a pin.
- The server shares the host's network and answers on TCP 25565 (Java) and on
  TCP and UDP 19132 (Bedrock, through Geyser); RCON on 25575 stays on loopback
  (`rcon_guard.nft` in the `minecraft` role). The dashboards answer on TCP 80,
  read-only and without a login; what feeds them stays on loopback
  (`docs/operations.md` → *Dashboards*). Opening another port is the user's
  decision.
- There is no whitelist: the server is reachable on the local network only. The
  only ops are the players in `MINECRAFT_OPS` in `.env`; all other
  administration runs through `docker exec <container> rcon-cli`.

## Privacy

No player names, Wi-Fi names or passwords, local user names, home folder paths or
addresses of a real network in any tracked file or commit message. The practice
VMs' network 10.0.0.0/24 is allowed; the box's address appears only as the
placeholder `192.168.178.x`. Site values and secrets live in the gitignored
`infrastructure/provisioning/.env`, which agents never read;
`.env.example` beside it lists the keys.

## Long-Running Commands

No shell call may wait on a command that can hang: `vagrant up`,
`ansible-playbook`, SSH to the box and `docker logs` each run with an explicit
`timeout`, SSH with `ConnectTimeout` and `ServerAliveInterval`
(`infrastructure/provisioning/ssh.config`), and nothing is followed with `-f`.

## Code Comments

Comments in YAML, Ruby and Bash explain **why**, not **what**; default to none,
and document a rationale once at its authoritative definition. History lives in
git.

## Documentation

Every piece of information has one home, chosen by its kind: a rule every session
follows is one invariant here, with a pointer; the contract and its reasoning live
in the reference document; a setting lives in the role that applies it
(`docs/documentation.md`). A plan is deleted in the commit that finishes it, once
what stays true has moved into its reference document
(`docs/documentation.md` → *Plans*).

## Version Control

- Commit messages, `CHANGELOG.md` entries and releases follow
  `docs/version_control.md`; no commit carries a `Co-Authored-By` trailer.
- Commit and push are **not** performed automatically: each only when the user
  explicitly asks, and "commit" does not imply "push".

## Skills

Each skill under `.opencode/skills/` says in its own description when to load it.

## Output Formatting

Pad every cell of a markdown table so all cells of a column share one width. The
em dash is reserved for interrupted dialogue and a genuine break in thought;
everywhere else use the specific mark. American spelling in code, comments and
English prose.

## Reference

Paths are relative to the repository root; the sentence is the document's own
opening line.

| Document                       | When to read                                                                                              |
| ------------------------------ | --------------------------------------------------------------------------------------------------------- |
| `docs/documentation.md`        | Read before adding or moving a paragraph in `AGENTS.md`, `docs/`, a skill or a README                     |
| `docs/hardware.md`             | Read when choosing settings that depend on the machine, or when replacing it                              |
| `docs/operations.md`           | Read when starting, stopping, backing up, restoring or administering the server, or helping a player join |
| `docs/practice_environment.md` | Read when starting, using or rebuilding the practice VMs, or running a role against them                  |
| `docs/version_control.md`      | Read when writing a commit message or a changelog entry, or cutting a release                             |
