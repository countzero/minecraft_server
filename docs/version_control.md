# Version Control

Read when writing a commit message or a changelog entry, or cutting a release.

## Commit messages

- The subject is one English sentence in the imperative mood, at most 72
  characters, with no prefix (`feat:`, `fix:`) and no closing period:
  `Pin the Paper build the server runs`. It completes "Applying this commit
  will …".
- One change per commit. A subject that needs "and" to join two unrelated changes
  is two commits; "and" between the parts of one change is fine.
- A body is optional, separated by a blank line and wrapped at 72. It says why,
  not what the diff already shows: the measurement, the release note, the test
  run on the practice environment that showed the fault.
- A commit that makes an existing world, its backups or a step on the box
  unusable without a manual step ends its body with a `BREAKING-CHANGE:` trailer
  naming that step.
- Commits go to `main`. The repository has one maintainer and no pull requests.

## Changelog

`CHANGELOG.md` follows [Common Changelog](https://common-changelog.org). It has no
Unreleased section: a version's section is written as a step of its release
(*Order of operations*), from `git log v<previous>..HEAD`.

```markdown
## [1.1.0] - 2026-12-02

_After pulling: run the production playbook; it recreates the server container._

### Changed
- Move the server to the next Paper build ([`<sha>`](https://github.com/countzero/minecraft_server/commit/<sha>))

[1.1.0]: https://github.com/countzero/minecraft_server/releases/tag/v1.1.0
```

- **Releases** newest first, headed `## [X.Y.Z] - YYYY-MM-DD` with the publish
  date. Each heading's link reference at the foot of the file points at its
  GitHub release page.
- **A notice**, one italic sentence right under the heading, only where a release
  needs one: the first release (`_Initial release._`), or one that asks for a
  step beyond running the production playbook.
- **Groups** `### Changed`, `### Added`, `### Removed`, `### Fixed`, in that order,
  empty ones left out, no blank line between a group heading and its list.
- **Entries** are one line each, in the imperative like a commit subject, and
  readable without their group heading. Breaking changes come first in their
  group, prefixed `**Breaking:**`; then by importance.
  `git log v<previous>..HEAD --grep '^BREAKING-CHANGE:'` lists them.
- **References**: every entry ends with the link of its commit, several joined by
  commas inside one pair of parentheses. No author: the project has one.
- **Leave out** what does not change the box, the server or the practice
  environment: agent instructions, skills, plans, dotfiles, wording-only edits to
  documents. Commits that undo each other between two releases are left out
  together; a change made over several commits is one entry with all their links.

## Versions

Semantic Versioning, decided by what the box needs after a pull:

| Part  | When                                                                                                  |
| ----- | ----------------------------------------------------------------------------------------------------- |
| Major | The world, its backups or the box need a manual step: a reinstall, a migration, a changed data folder |
| Minor | A new image tag, Paper build, plugin, role or setting the production playbook applies                 |
| Patch | A fix that changes nothing a player or the box notices beyond the fix                                 |

The tag `vX.Y.Z` is the only place a version lives. No file carries the current
number; `git describe --tags --abbrev=0` answers it.

## Order of operations

| Step | What                                                                                                       |
| ---- | ---------------------------------------------------------------------------------------------------------- |
| 1    | Record foreign changes with `git status --porcelain -u` (`AGENTS.md` → *Parallel Sessions*)                |
| 2    | The production playbook ran clean on the practice environment (`AGENTS.md` → *Agent Autonomy*)             |
| 3    | Search the diff since the last tag for anything `AGENTS.md` → *Privacy* keeps out; a hit stops the release |
| 4    | Pick the version (*Versions*) and write its section in `CHANGELOG.md` (*Changelog*)                        |
| 5    | Commit `CHANGELOG.md` alone as `Release X.Y.Z` and push                                                    |
| 6    | Publish (*Publishing*)                                                                                     |
| 7    | Verify (*Verify*)                                                                                          |

Only `CHANGELOG.md` is in the release commit, so the tag names a state that was
already tested and pushed.

## Publishing

The tag is created by the release, on the release commit's SHA, not on `main`: a
commit pushed in between would otherwise end up inside the release.

```powershell
git fetch origin
git log --max-count=1 --format='%h %s' origin/main    # must be "Release X.Y.Z"
$notes = Join-Path $env:TEMP 'minecraft_server-release.md'
Set-Content -LiteralPath $notes -Value @'
- [Changelog](https://github.com/countzero/minecraft_server/blob/main/CHANGELOG.md#<anchor>)
- [Code Changes](https://github.com/countzero/minecraft_server/compare/v<previous>...vX.Y.Z)
'@
gh release create vX.Y.Z --target (git rev-parse origin/main) --title vX.Y.Z --notes-file $notes
```

- **The body is the two links**, no summary: the changelog already holds that
  account. The first release has no previous tag and carries only the changelog
  link.
- **The anchor** is GitHub's slug of the heading: lowercase, brackets and periods
  dropped, each space a hyphen, so `## [1.1.0] - 2026-12-02` is
  `#110---2026-12-02`.
- **Type the body** for this release; a copy of the previous one is how one of the
  two versions in the compare link stays old.
- **No draft, no prerelease**: a draft is not a release, and a prerelease is not
  what `/releases/latest` serves.

## Verify

| Check                                          | Command                                                                                    |
| ---------------------------------------------- | ------------------------------------------------------------------------------------------ |
| Not a draft, not a prerelease                  | `gh release view vX.Y.Z --json isDraft,isPrerelease`                                       |
| The tag is on the release commit               | `git fetch --tags; git log --max-count=1 --format='%h %s' vX.Y.Z`                          |
| This release is what `/releases/latest` serves | `gh release view --json tagName`                                                           |
| The changelog anchor lands on the heading      | Open the body's changelog link                                                             |
| The compare link spans the intended commits    | `gh api repos/countzero/minecraft_server/compare/vA...vB --jq '.commits[].commit.message'` |

## Base Box Releases

The practice VMs' base box (`docs/practice_environment.md` → *Base Box*) is
kept as a release of its own, apart from the server's versions. The release
is a copy to restore the box on another PC; Vagrant takes the box from
`.local/boxes/` (`machines.rb`), never from the release:

- **Tag** `box-debian-13-amd64-<date>` on the commit whose recipe built the box,
  the date being the one in the box's file name; **title**
  `Base box debian-13-amd64 <date>`.
- **One asset**, the `.box` file from `.local/boxes/`; the body names its
  SHA-256, which GitHub's own digest of the asset must match.
- **`--latest=false`**, so `/releases/latest` keeps serving the server's
  release.
- **Order**: build, test the box on the practice VMs, push the recipe and the
  `machines.rb` change that names the box, then publish.

```powershell
gh release create box-debian-13-amd64-<date> --target (git rev-parse <recipe commit>) --title 'Base box debian-13-amd64 <date>' --notes-file $notes --latest=false .local/boxes/minecraft-server-debian-13-amd64-<date>.box
gh release view box-debian-13-amd64-<date> --json assets --jq '.assets[].digest'
```

A box release is not listed in `CHANGELOG.md`; the commit that moves
`machines.rb` to a new box is, under *Changed*.

## Editing a published release

The body stays editable, the tag does not: `gh release edit vX.Y.Z --notes-file
<file>` changes the body only. A wrong entry in `CHANGELOG.md` is fixed in an
ordinary commit and goes out with the next release.
