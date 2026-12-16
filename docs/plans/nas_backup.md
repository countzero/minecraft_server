# NAS Backup

Copies the world backups from the box into a restic repository on a NAS at
home with Grandfather-Father-Son retention, and keeps the NAS's address and
secrets in a gitignored `.env`.

## Goal

Today a backup counts only once someone pulls it by hand with `scp` into
`.local/backups/` on Windows, and the box keeps its own archives for seven days
on a 2014 SSD. A backup should reach the NAS on its own whenever the box is at
home, keep a long history that thins out with age, and survive months without
play. The NAS name, account and passwords stay out of the repository, so others
can use it with their own NAS, or with none.

## Decisions

- **Engine: restic on the box**, run by a systemd timer of the host, with a
  repository on the NAS. `restic forget` implements GFS and measures its
  windows from the newest snapshot, so a long break without play never ages
  the history away. Rejected:
  - Borg 1.4: `--keep-within` counts from now, its FAQ advises against a
    repository on a network filesystem, and it has no Windows build. Kopia and
    rustic: outside Debian, and neither has an SMB backend either; Kopia cannot
    keep a number of play days that lie weeks apart. Duplicacy, Duplicity,
    rdiff-backup and rsnapshot: retention by age from now, or no deduplication,
    or no encryption.
  - QNAP snapshot Smart Versioning and HBS 3 Smart Versioning as the GFS: both
    count calendar time, so a long break empties them unless a floor holds;
    snapshots in QTS cover the whole volume; HBS 3 writes `.qdff` that needs
    QNAP's tool to restore. QTS has no job that deletes old files from a share,
    so the box would have to prune anyway.
  - mc-backup's own `restic` method: the container exits when the repository is
    unreachable at start, which on a box that travels is most starts.
- **restic is the upstream release binary, pinned with its SHA-256 in the
  role**, not Debian's package. Debian 13 ships 0.18.0 and never gets a later
  one, as restic left Debian testing; 0.19 and 0.20 fixed, among others, a
  crash on a key or config file an interrupted upload left short, `forget`
  ignoring `RESTIC_HOST`, and two security holes in `restore`. The repository
  format is the same, and the Windows build of the same release restores from
  it. The pin moves only after its release notes are
  read, like every other pin (`AGENTS.md` → *Server*).
- **The repository has no password** (`--insecure-no-password` on every restic
  call): a lost password would lose every NAS backup, and a Minecraft world is
  not secret. Its files are still authenticated, so `check` finds damage.
  The share is closed to every other NAS user, and neither the share nor SMB
  encrypts, so whoever gets the NAS's disks or listens on the home network can
  read the world. `restic key passwd` sets a password later if the share ever
  goes to a cloud. Rejected: a restic password, one more
  secret whose loss costs every backup.
- **Transport: a kernel CIFS mount with restic's local backend**, mounted by the
  run and unmounted after it, never at boot, with
  `vers=3.1.1,cache=none,soft,nounix,echo_interval=10` and no `seal`. Without
  the page cache, writes skip the buffered path two open kernel bugs need, and
  `check` reads what lies on the NAS rather than what the box remembers;
  `nounix` keeps the SMB3 POSIX extensions off, so `chmod` succeeds without
  effect. The box runs Debian's security kernel, which `unattended-upgrades`
  installs. The local backend writes each file under a temporary name and
  renames it. Rejected: restic's `rclone:` backend with Debian's rclone,
  whose `serve restic` answers 404 when listing or reading fails (a pruned
  repository was wiped this way) and whose SMB backend writes in place;
  `rest-server` in a container on the NAS, which avoids the kernel client but
  is a service outside Ansible's reach; SFTP and rsync over SSH, which QTS
  allows administrators only.
- **mc-backup keeps the last 50 archives instead of seven days**
  (`PRUNE_BACKUPS_COUNT: "50"`, `PRUNE_BACKUPS_DAYS: "0"`). It prunes after
  every backup, the one at each boot included, so by age a trip loses every
  day older than a week, travel days with the box switched off counting too,
  and the first boot at home prunes before the NAS run starts. By count the box
  keeps eight days of daily play or many sparse weekends, and its disk use has
  a ceiling of about 15 GB (22 GB with the largest worlds), below today's 24 GB
  for a week of daily play. Rejected: 30 days, up to 100 GB of the 120 GB disk.
  The schedule, the `scp` pull and the documented restore stay unchanged.
  Each run lists the archives under a shared `flock` on mc-backup's
  `.mc-backup-lock`, so none still being written is read, and takes the newest
  archive of each day that the repository lacks; the others of that day would
  only be pruned. The archive is extracted into `/var/cache/nas_backup/data`,
  and restic backs up that folder: it matches unchanged files file by file, but
  fed the same archive as one tar stream it stored the whole world again after
  a session that changed 2 of 64 region files (*Risks*). An archive that fails
  to extract, left by a power cut while mc-backup wrote it, is skipped with a
  log line. The folder's fixed path keeps all snapshots in one group for the
  retention. `--time` is the archive's name, which mc-backup
  writes in UTC, converted to the box's time zone, so a snapshot lands in the
  day it was played, not the day it was uploaded. Only archives newer than the
  repository's newest snapshot are taken, so one that retention pruned from the
  repository is never uploaded again; a `src=<name>` tag names each snapshot's
  archive.
- **Each run** starts with `restic unlock`, which removes only locks of a dead
  process on this machine or older than 30 minutes, so a power cut never blocks
  the next run. After a run that added a snapshot it runs `forget --prune` and
  `check --read-data-subset=5%`. Every non-zero exit of restic fails the unit;
  only "not at home" and a skipped archive do not. The share is mounted in the
  service's own mount namespace (`PrivateMounts=yes`), so a run that is killed
  or times out leaves no mount behind.
- **A failed run shows only as a failed unit**: `docs/operations.md` →
  *Backups* says how to check after a session (`systemctl status nas_backup`
  and the newest snapshot on the NAS). Rejected: a chat message through RCON,
  and an e-mail or push message, which needs an account and more secrets.
- **Retention**, a setting in the role: one snapshot per day for 14 days, one
  per week for three months, one per month for a year:
  `--keep-within-daily 14d --keep-within-weekly 3m --keep-within-monthly 1y`.
  Each window reaches back from the newest snapshot, not from today, so weeks
  without play delete nothing; the first backup after a break prunes what has
  fallen out. restic ORs the rules, and a snapshot that is the newest of its
  day and its week counts once. That keeps 14 to 36 snapshots, by how often
  someone plays; in the repository's first year its first snapshot is kept as
  well. Rejected: `--keep-daily 14 --keep-weekly 13 --keep-monthly 12`,
  which counts play days rather than calendar spans, so one weekend a month
  keeps seven weekends of dailies and no monthlies.
- **At home or not**: the run resolves the NAS name and opens TCP 445 within
  three seconds, and skips quietly otherwise (`ExecCondition=`). Then the
  repository itself must answer: restic exits 10 for a path without a
  repository, and the run never calls `restic init`, so a foreign host under the
  same name, or an empty mount point, receives nothing. Rejected: comparing the
  gateway's MAC address, one more private value for a case the repository check
  already covers.
- **Triggers**: a timer 15 minutes after boot and an hour after each run. The
  box travels switched off, so arriving home is a boot, and mc-backup's
  startup backup is in place by then. Rejected: a NetworkManager dispatcher
  hook, which only adds the case of a cable plugged into a running box.
- **One repository per machine** in the NAS share, named after the machine's
  host name, which is also restic's `--host` on every call, so the snapshots
  form one group whatever the environment says. The practice VM tests against
  the real NAS without touching the box's history.
- **A role of its own, `nas_backup`**, after `minecraft` for
  `minecraft-machines`, with tag `nas_backup`. With `BACKUP_NAS_SHARE` empty it
  installs nothing, so a copy of the repository without a NAS keeps the `scp`
  pull as its only off-box copy.
- **`.env` beside `ansible.cfg`** (`infrastructure/provisioning/.env`, the only
  folder the controller VM sees), gitignored, with `.env.example` tracked
  holding every key with an empty value. The file is required: a missing one
  stops the run with a message to copy `.env.example`, so a forgotten file
  never passes for "no NAS". Ansible reads it with the `ansible.builtin.ini`
  lookup (`type=properties`, `case_sensitive=true`, `interpolation=false`),
  asserts the keys before it writes anything, and writes the secrets to
  root-only files on the box with `no_log: true` and `diff: false`. Values are
  unquoted and use `[A-Za-z0-9._~+/@,:=-]` only, the subset that Ansible's
  parser, systemd's `EnvironmentFile=` and Compose read alike; passwords come
  from `openssl rand -hex 32`. Agents never read `.env`. Keys:
  `BACKUP_NAS_SHARE` (`//<host>/<share>`), `BACKUP_NAS_USER`,
  `BACKUP_NAS_PASSWORD`. The host is the NAS's short name: the FRITZ!Box
  answers it as a plain DNS query, without the search domain FRITZ!OS no longer
  hands out, and away from home the short name goes to the local router, where
  `<nas>.fritz.box` would reach public DNS. Rejected: the full name, which
  leaves home; an address, which another home's router may give to any
  device.
- **What else moves to `.env`**: the box's host name (`minecraft.fritz.box` in
  the production inventory and `ssh.config`), as the last step, once
  `docs/plans/box_setup.md` is done: that plan owns both files until then.
  Server settings (heap, view distance, MOTD) stay in `compose.yaml`
  (`docs/documentation.md` → *Where a piece of information lives*).
- **On the NAS**, a QNAP TBS-464 with QTS 5.2, done by hand:
  - A shared folder `Minecraft` of its own, not a subfolder of an existing
    share, because QTS caps a subfolder's rights at the share's. Its *Network
    Recycle Bin* off, or `prune` never frees space; its SMB encryption off. No
    *Microsoft Networking host access* list: the practice VM reaches the NAS
    from the Windows PC's address.
  - A local user, not an administrator, read/write on that share only,
    explicit *Deny* on every share `everyone` can open, application privileges
    down to Microsoft Networking. No quota: the repository stays under 3 GB
    by *Risks*, and QTS would turn quotas on for every user at once.
  - No snapshot schedule on the NAS's thick volume for now: it would protect
    against a box that prunes wrongly, as the box's account can delete because
    `prune` must, but it covers every share on the volume and its space
    (*Risks*).
  - The NAS's host name lives only in `.env` (`AGENTS.md` → *Privacy*).
- **Both copies count** as off the box: the NAS repository at home, the `scp`
  pull into `.local/backups/` everywhere else (`AGENTS.md` → *Data Safety*,
  *Agent Autonomy*).

## Facts it rests on

- restic `forget`: rules are ORed, weeks are ISO weeks, the default grouping is
  host and paths, and the docs name `--keep-within-*` for irregular backups:
  https://restic.readthedocs.io/en/stable/060_forget.html
- restic's `--keep-within-*` windows reach back from the newest snapshot
  (`findLatestTimestamp`), keep the newest snapshot of each calendar day, ISO
  week or month, and take durations in `y`, `m`, `d`, `h` only (`1w` is
  rejected): restic `internal/restic/snapshot_policy.go` (`ApplyPolicy`),
  `internal/restic/duration.go` (`ParseDuration`)
- `--time` is parsed as `2006-01-02 15:04:05` in the process's local zone:
  restic `cmd/restic/cmd_backup.go` (`runBackup`). restic leaves its own cache
  folder out of a backup, so a folder inside `RESTIC_CACHE_DIR` became an
  empty snapshot on the practice VM.
- restic exit codes 0, 1, 3, 10 (no repository), 11 (locked), 12 (wrong
  password), 130, for every command that opens a repository:
  https://restic.readthedocs.io/en/stable/075_scripting.html; an empty
  repository path gives 10 before anything is written: restic
  `internal/backend/local/local.go` (`open`)
- restic acts on stale locks only in `restic unlock`; any other command stops
  at a foreign exclusive lock: restic `internal/restic/lock.go`
  (`checkForOtherLocks`, `RemoveStaleLocks`)
- restic's local backend saves to a temporary file, syncs and renames it:
  restic `internal/backend/local/local.go` (`Save`). The docs advise against
  CIFS on older kernels only:
  https://restic.readthedocs.io/en/stable/030_preparing_a_new_repo.html
  (*Local*), https://github.com/restic/restic/issues/2659. Since 0.17.0,
  `--insecure-no-password` operates a repository with an empty password; it
  must be given to every command, and `key passwd` can set a password later
  (same page, *Repositories with empty password*).
- restic 0.18.1 to 0.20.0 fix `forget` ignoring `RESTIC_HOST` (#5325), a crash
  on a key or config file shorter than its encryption overhead (#21977) and
  two security fixes in `restore`, for file owners and for writes outside the
  target (#22178, #22180):
  https://github.com/restic/restic/blob/master/CHANGELOG.md.
  Debian 13 ships 0.18.0 and restic left testing:
  https://tracker.debian.org/pkg/restic. Release binaries are signed with the
  key the docs name:
  https://restic.readthedocs.io/en/stable/020_installation.html (*Official
  Binaries*)
- Kernel CIFS without POSIX extensions turns `chmod` into the DOS read-only
  attribute or drops it, never an error: Linux `fs/smb/client/inode.c`
  (`cifs_setattr_nounix`); restic 0.18's `chmod` failures (#5342, #5595) came
  from FUSE mounts: https://github.com/restic/restic/issues/5342
- The zero-filled writes Borg hit on CIFS lived in writeback code that kernel
  6.10 replaced with netfs: https://github.com/borgbackup/borg/issues/8409,
  https://www.spinics.net/lists/linux-cifs/msg34055.html. An open 6.12 bug
  loses buffered writes on encrypted mounts and reports it to `fsync`:
  https://lkml.iu.edu/2608.2/05764.html
- Borg's `--keep-within` counts from now, and its FAQ advises against network
  filesystems: https://borgbackup.readthedocs.io/en/stable/usage/prune.html,
  https://borgbackup.readthedocs.io/en/stable/faq.html. Kopia caps every
  `keep-*` count by a window from the newest snapshot: kopia
  `snapshot/policy/retention_policy.go`
- rclone's `serve restic` answered 404 when listing or reading failed until
  1.66: https://github.com/restic/restic/issues/4612,
  https://github.com/rclone/rclone/pull/7550; its SMB backend in Debian 13's
  1.60.1 opens the final name with `O_TRUNC`: rclone `backend/smb/smb.go`
  (`Object.Update`)
- `mount.cifs`: `soft` is the default, `cache=none` bypasses the page cache,
  `echo_interval` defaults to 60 s and reconnect waits twice that,
  `credentials=` takes `username=` and `password=`:
  https://manpages.debian.org/trixie/cifs-utils/mount.cifs.8.en.html
- `ExecCondition=` exit 1 to 254 skips the unit without failing it;
  `Type=oneshot` has no start timeout:
  https://manpages.debian.org/trixie/systemd/systemd.service.5.en.html
- mc-backup holds an exclusive `flock` on `$DEST_DIR/.mc-backup-lock` while it
  writes an archive and prunes after releasing it, writes the archive under its
  final name, names it with `TZ`, which defaults to `Etc/UTC`, and has no
  uncompressed tar: itzg/docker-mc-backup `scripts/opt/backup-loop.sh` (main
  loop, `tar()`). It prunes after every backup, by age unless
  `PRUNE_BACKUPS_DAYS` is 0 and by count when `PRUNE_BACKUPS_COUNT` is set, and
  since 2026.12.0 counts only regular files, not the `latest` link (same file,
  `tar()` → `_find_extra_backups`). A shared `flock` on the same inode waits for an exclusive
  one: https://man7.org/linux/man-pages/man2/flock.2.html
- QTS caps a subfolder's rights at the share's ("This is a system
  limitation"): https://www.qnap.com/en/how-to/faq/article/may-i-set-up-read-only-permission-for-the-shared-folder-but-subfolder-as-readwrite;
  `everyone` holds every local user, and *Deny* beats every other right:
  https://docs.qnap.com/operating-system/qts/5.2.x/en-us/conflicts-in-shared-folder-permissions-54363A37.html
- Only QNAP administrators log in over SSH, and SFTP needs SSH:
  https://docs.qnap.com/operating-system/qts/5.2.x/en-us/configuring-ssh-connections-928DF42B.html
- QTS quotas are off by default and turned on for all users at once:
  https://docs.qnap.com/operating-system/qts/5.2.x/en-us/quota-conflicts-68B4C873.html
- The TBS-464 has an Intel Celeron N5105 and 8 GB and runs QTS 5.2:
  https://www.qnap.com/en/product/tbs-464/specs/hardware; with 4 GB or more an
  Intel NAS keeps 256 snapshots per volume:
  https://docs.qnap.com/operating-system/qts/5.2.x/en-us/snapshot-storage-limitations-8CFEE707.html
- QTS snapshots cover a thick or thin volume, never a static one; *Smart
  Snapshot Space Management* deletes the oldest below 32 GB free:
  https://docs.qnap.com/operating-system/qts/5.2.x/en-us/snapshot-global-settings-832D81FF.html.
  On a thick volume, data written after a snapshot grows the snapshot's space
  by the same size: https://www.qnap.com/en/how-to/faq/article/frequently-asked-questions-about-snapshots
- QNAP Smart Versioning counts calendar periods:
  https://www.qnap.com/en/how-to/faq/article/how-does-smart-versioning-work-in-hbs-or-hdp-for-pc-vm
- A rewritten chunk moves to a new run of sectors in its region file, and the
  8 KiB header is rewritten with every chunk: Minecraft
  `net/minecraft/world/level/chunk/storage/RegionFile.java` (`write`), which
  Paper leaves unchanged. An Overworld chunk takes about 9.8 KiB:
  https://onlinemo.de/world, linked from
  https://github.com/pop4959/Chunky/wiki/Pregeneration; a radius of 1,500 is
  35,721 chunks: Chunky `Selection.java`
- The `ini` lookup with `type=properties` reads a file without sections through
  Python's `configparser`, and a missing file fails with an unclear error, so
  the role tests `is file` first: ansible `lib/ansible/plugins/lookup/ini.py`
  (`LookupModule.run`); `no_log` drops the diff: ansible
  `lib/ansible/executor/task_result.py` (`censor_result`)
- systemd's `EnvironmentFile=` syntax:
  https://manpages.debian.org/trixie/systemd/systemd.exec.5.en.html (*Environment*)
- FRITZ!OS 8.50 no longer hands out `fritz.box` as the search domain:
  https://download.avm.de/fritzbox/fritzbox-7530-ax/other/fritz.os/info_en.txt.
  `.box` is a delegated top-level domain, so away from a FRITZ!Box a
  `fritz.box` name is asked of public DNS:
  https://www.iana.org/domains/root/db/box.html. On the practice VM, whose DNS
  queries go to the FRITZ!Box, glibc's resolver sent the NAS's short name as is
  and the FRITZ!Box answered it, with no search domain in `/etc/resolv.conf`.
- An NTLMv2 response is checked against password guesses offline:
  https://attack.mitre.org/techniques/T1557/001/

## Files it owns

`infrastructure/provisioning/role/nas_backup/` and its play in
`playbook/site.yml`; `infrastructure/provisioning/.env.example` and the `.env`
line in `.gitignore`; the mc-backup tag and its prune settings in
`role/minecraft/files/compose.yaml`;
`docs/operations.md` → *Backups*, *Restore* and the rows the role adds to
*Where Things Live*; `docs/practice_environment.md` → *Setup on Windows*, for
the `.env` step; `AGENTS.md` → *Data Safety*, *Agent Autonomy* and *Privacy*,
for the off-box rule and the `.env` rule, and `AGENTS.md` → *Server*, for the
pinned binary. Once `docs/plans/box_setup.md` is
deleted, also `infrastructure/provisioning/inventory/production/hosts.yml` and
the box's entry in `infrastructure/provisioning/ssh.config`, for the host name.

## Steps

- [x] Read the mc-backup release notes and move the pin to a tag that removes a
      failed archive and counts only files when pruning (2026.12.1 or later),
      so the documented restore never unpacks a truncated newest archive; keep
      the last 50 archives instead of seven days, and say so in
      `docs/operations.md` → *Backups*.
- [x] Write the `nas_backup` role, `.env.example`, the `.gitignore` line, the
      play and the `.env` step in `docs/practice_environment.md`. On the
      practice target, an empty `BACKUP_NAS_SHARE` installs nothing and a
      missing `.env` stops the run with its message.
- [x] **Stop for the user, at the NAS**: create the shared folder and the user
      as decided; fill in `infrastructure/provisioning/.env` from
      `.env.example`, with the NAS account's password from
      `openssl rand -hex 32`.
- [x] On the practice target: apply the role, `restic init` by hand, check in
      `/proc/fs/cifs/DebugData` that the mount negotiated neither POSIX
      extensions nor encryption, and measure what a snapshot adds (*Added to
      the repository*) for an unchanged world and after a play session around
      one spot. Goes on while the session adds under 100 MB, about a third of
      the world; otherwise stop for the user with the numbers.
- [x] On the practice target: a run with the NAS unreachable skips without a
      failed unit; a run against a share without a repository writes nothing;
      a truncated archive is skipped; a run killed mid-upload leaves no mount
      and the next run working; a run whose NAS drops away mid-upload waits
      and finishes once it returns, and stopping it, as a shutdown does,
      takes about 20 s; the retention keeps 37, 27 and 14 snapshots of three
      play patterns in a scratch repository; a second run reports nothing new;
      the timer runs the backup 15 minutes after a boot; `changed=0` on the
      next playbook run.
- [x] Restore on the practice target from the NAS: the newest snapshot equals
      its source archive file by file; with the server stopped and `data`
      moved aside, `restic restore latest:/var/cache/nas_backup/data --target data`
      brings the server back; list the snapshots from Windows with the
      release's `restic.exe`.
- [x] Write `docs/operations.md` → *Backups* (how the NAS copy works, how to
      check it after a session) and *Restore* (from the NAS, on the box and
      from Windows) and the `AGENTS.md` rules.
- [x] On the box, once `docs/plans/box_setup.md` has applied the `minecraft`
      role: apply `nas_backup`, `restic init` the box's repository, and check
      the first snapshot after a boot at home: the short NAS name resolves, and
      the snapshot's time is its archive's name in the box's time zone, which
      the practice VM, running on UTC, could not show. The box runs on UTC as
      well, so the times equal the archive names. The timer's first run, when
      the role started it, failed for lack of a repository; after `restic init`
      the first snapshot stored 255 MiB, the next day's 9 MiB, and the check
      found no errors.
- [ ] After the first sessions on the box, compare what each snapshot adds
      with the emulated sizes in *Risks*.
- [ ] Once `docs/plans/box_setup.md` is done, move the box's host name
      (`minecraft.fritz.box`) into `.env`; that plan owns the files involved
      until then. Delete this plan.

## Risks

- Sizes were measured on the practice VM with the world pregenerated to a
  radius of 1,500 and play emulated by force-loading chunks, not with a player.
  A rewritten chunk moves within its region file, so every region file touched
  is stored almost whole again:

  | Quantity                                  | Measured                       |
  | ----------------------------------------- | ------------------------------ |
  | Pregeneration                             | 9 min, 371 MB, 64 region files |
  | One `tar.gz` backup                       | 256 MB                         |
  | First snapshot on the NAS                 | 252 MiB stored                 |
  | Snapshot of an unchanged world            | 0.3 MiB stored                 |
  | 10 min at one base (2 region files)       | 14 MiB stored                  |
  | 8 areas across the map (14 region files)  | 72 MiB stored                  |
  | The same 8 areas fed as one tar stream    | 203 MiB stored                 |

  With one session between kept snapshots, the repository holds about 0.5 to
  0.8 GB at one base and up to 2.9 GB exploring; plain `tar.gz` copies of the
  same 14 to 36 days would take 3.6 to 9.2 GB. Exploring past the pregenerated
  square also grows the world.
- Of a trip with more than 50 backups, about eight days of daily play, only the
  last 50 reach the NAS; the `scp` pull is the only way to keep the rest.
- The box's NAS account can delete, because `prune` must, and no NAS snapshot
  protects the share: a box that deletes wrongly, through a bug or an
  attacker, loses the NAS's history, and only the box's last 50 archives and
  the `scp` pull remain. A daily snapshot of the volume, kept 14 days, would
  close this; on a thick volume it keeps every block changed after it in the
  storage pool's free space, for everything on the volume, and below 32 GB
  free QTS deletes the oldest snapshots first.
- Away from home a device of the NAS's name on the other network receives an
  NTLMv2 login, which a long random password keeps from being cracked.
- Whether the box resolves the short name is shown on the practice VM only,
  which asks the same FRITZ!Box; the first run at home on the box confirms it.
- A 6.12 report of zero-filled writes on CIFS was never explained; the
  partial `check` after every snapshot is what would find it.
- Not tested: a run while mc-backup writes an archive, which the shared
  `flock` keeps apart (*Facts it rests on*).
