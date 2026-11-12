# Documentation Guideline

Read before adding or moving a paragraph in `AGENTS.md`, `docs/`, a skill or a
README.

## Scope

This guideline governs the hand-written documents of the repository: `AGENTS.md`,
which is loaded whole into every agent session; the reference documents under
`docs/`; the plans under `docs/plans/`; the skills under `.opencode/skills/`; and
the READMEs.

## Where a piece of information lives

Every piece of information has exactly one home, chosen by its **kind**, not by
its topic. The table is the routing rule for a new paragraph and for a finding a
session wants to keep.

| Kind of information                                                       | Home                                                                           |
| ------------------------------------------------------------------------- | ------------------------------------------------------------------------------ |
| A rule an agent must follow in every session                              | `AGENTS.md`: one invariant per area, one or two sentences, ending in a pointer |
| The contract, specification or procedure of one task                      | The reference document of that task, listed in `AGENTS.md` → *Reference*       |
| The reasoning behind a decision                                           | The document that owns the decision, never `AGENTS.md`                         |
| A server or host setting (an image tag, a port, a package, a memory size) | The Ansible role or `compose.yaml` that applies it, never prose                |
| A recipe an agent executes with tools                                     | A skill, which points at the document instead of restating it                  |
| Work decided but not yet built                                            | A plan, `docs/plans/<task>.md` (*Plans*)                                       |
| A fact that changes on its own: an installed version, an inventory        | Nowhere. Point at the source: the file system, the role, the release notes     |
| The history of this repository                                            | Git; released versions in `CHANGELOG.md` (`docs/version_control.md`)           |
| A second statement of a rule that already has a home                      | A pointer: `` `docs/<file>.md` → *Section* ``                                  |

Two refinements the table cannot carry:

- **An invariant is not a summary.** `AGENTS.md` names the rule and where it lives;
  the exceptions, the mechanics and the reasoning stay in the reference document.
  When a bullet in `AGENTS.md` grows a sub-list, the sub-list is the contract and
  belongs in the reference document.
- **A version is never written down in prose.** An agent trusts the document over
  the file system, so a stale number is worse than none. An image tag lives only
  in `compose.yaml`; a document points at it and at the release notes behind it.

## Size budgets

Measured in bytes with `LC_ALL=C wc -c`. The target is where a split is planned;
the limit is what no change may push a document over. Both are checked by a
person in review; there is deliberately no gate.

| Kind of document                       | Target       | Limit                          |
| -------------------------------------- | ------------ | ------------------------------ |
| `AGENTS.md`, loaded into every session | about 12,000 | 16,000 (roughly 4,000 tokens)  |
| A reference document under `docs/`     | about 40,000 | 60,000 (roughly 15,000 tokens) |

Above the limit a reader searches instead of reading, misses the rule that is
already there, and writes it a second time. A document near its target is split
**by the task its reader is doing**, not by topic size.

## One home per rule

A rule is stated once. Everywhere else it appears as a pointer in the form
`` `docs/<file>.md` → *Section* ``, which names the document and the heading.
Section names are therefore an interface: a section that is pointed at is a
heading, not a bold paragraph lead, and renaming or moving one means re-pointing
every caller across the repository, hidden directories included:

```bash
rg --hidden --glob '!.git/**' --glob '!.tmp/**' -n -F "Section name" .
```

## Changing a document

- Behavior that is taken back loses its prose in the same commit; a document
  never describes what the code no longer does.
- Whoever touches a paragraph strips the stale forms in it: an old spelling, a
  history sentence, a second copy.

## Shape of a document

- One H1, then one sentence saying who reads the document when, identical to its
  cell in `AGENTS.md` → *Reference*.
- A table of contents wherever a heading, the title included, has more than eight
  direct subsections. `AGENTS.md` is exempt: a file loaded whole has no reader who
  jumps.
- snake_case file names, named after the task.
- English prose, American spelling.
- Markdown tables padded so every cell in a column has the same width
  (`AGENTS.md` → *Output Formatting*).

## Plans

A plan holds work that is decided but not built, so a later session can carry
it out without the conversation that decided it. It is a document under
`docs/plans/`, named after the task, and lives only until the work is done:

| State       | What happens to the file                                                                                                                         |
| ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| Planned     | Committed on its own, before any of its work                                                                                                     |
| In progress | Each step is ticked in the commit that does it                                                                                                   |
| Done        | Deleted in the commit that finishes the work; what stays true (behavior, limits, measured numbers) has moved into its reference document by then |
| Dropped     | Deleted; the commit body says why                                                                                                                |

A plan is not listed in `AGENTS.md` → *Reference*: the directory is the list.
It opens with one sentence naming the area it changes, so a session about to
touch that area knows to read it. Then, in this order:

- **Goal**: what is wrong or missing, as the user sees it.
- **Decisions**: each choice with its reason, and the options rejected with
  theirs. Not the route to them: no conversation, no review notes.
- **Facts it rests on**: each with its source, a library named by file and
  function, never by line or version (*Where a piece of information lives*).
- **Files it owns**: what this plan may change, so plans can run in parallel
  sessions (`AGENTS.md` → *Parallel Sessions*).
- **Steps**: a checkbox list, with the points where the work stops for the user
  and the measurement that decides whether it goes on.
- **Risks**, and every number not yet measured marked as an estimate.

## Review checklist

A change that touches a document is checked for:

1. **Sizes**: `AGENTS.md` under 16,000 bytes, every reference document under
   60,000, and none pushed past its target without a split being planned.
2. **One home**: nothing stated that another document already states; the new text
   ends in a pointer where it touches a neighboring area.
3. **Nothing derivable**: no version, no inventory.
4. **Nothing historical**: no sentence about what used to be.
5. **Pointers resolve**: every `→ *Section*` names an existing heading, and every
   heading that was renamed or moved has had its callers re-pointed.
6. **Privacy**: nothing that `AGENTS.md` → *Privacy* keeps out.
7. **Shape**: the opening sentence matches its row in `AGENTS.md` → *Reference*
   (a plan's names its area, *Plans*), and a table of contents exists where the
   eight-subsection rule asks for one.
