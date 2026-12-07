# Badge Row Guide — task by task

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:39:28Z |
| Status | active |
| Audience | A first-time user of `scripts/badges/`. No prior reading assumed. |
| Reference | [`../manuals/badge_row_manual.md`](../manuals/badge_row_manual.md) — the badge list, colour rules and exit codes. |

## Table of contents

- [Before anything: what state are you in?](#before-anything-what-state-are-you-in)
- [Task: refresh the committed row](#task-refresh-the-committed-row)
- [Task: fix a red badge](#task-fix-a-red-badge)
- [Task: add a static (link) badge](#task-add-a-static-link-badge)
- [Task: turn formats export on or off for one run](#task-turn-formats-export-on-or-off-for-one-run)
- [Task: prove the computer still works before trusting it](#task-prove-the-computer-still-works-before-trusting-it)
- [Task: diagnose BLIND (exit 2)](#task-diagnose-blind-exit-2)
- [Task: verify the provenance document still matches](#task-verify-the-provenance-document-still-matches)


Every task below ends with **how to know it worked**. A step you cannot verify is a step you have
not done.

---

## Before anything: what state are you in?

```bash
bash scripts/badges/compute_badges.sh --check
echo "exit=$?"
```

| Exit | What it means | Go to |
| --- | --- | --- |
| `0` | the committed row equals the computed row | you are clean; pick a task |
| `1` | a mode ran and disagreed — the README row is stale | [Refresh the row](#task-refresh-the-committed-row) |
| `2` | **BLIND** — a source of truth is missing, no row was computed | [Diagnose BLIND](#task-diagnose-blind-exit-2) |

`exit=$?` on the next line matters. Reading `$?` after a pipeline reports the pipeline's last
stage, not the computer's (§11.4.273).

---

## Task: refresh the committed row

Do this after any change that moves a badge input — a new gate, a new anchor, a CHANGELOG release
heading, a submodule added or removed.

1. See what the row should be:
   ```bash
   bash scripts/badges/compute_badges.sh --print
   ```
2. See the inputs behind it, so a surprise is explained before it is committed:
   ```bash
   bash scripts/badges/compute_badges.sh --facts
   ```
3. Replace the row in `README.md` with the `--print` output. Do not hand-edit individual badges —
   the row is generated output and a partial edit will fail the check in a way that looks
   mysterious.
4. Verify:
   ```bash
   bash scripts/badges/compute_badges.sh --check; echo "exit=$?"   # expect 0
   ```

**It worked when** `--check` exits 0 and `--facts` shows the value you expected for the badge that
moved.

---

## Task: fix a red badge

A red badge is a true statement about the tree, not a rendering fault. Find out which input is
disagreeing before touching anything.

```bash
bash scripts/badges/compute_badges.sh --facts
```

Then match the red badge to its input:

| Red badge | Look at this fact | The usual cause |
| --- | --- | --- |
| `Anchors` | `CANON_SHA` vs `INDEX_SHA` | `Constitution.md` changed and `constitution_index.yaml` was not regenerated — run the generator (`scripts/anchors/constitution_generate.py`) |
| `Groups` | `INDEX_GROUPS` | the index has no `- name:` rows — regenerate it |
| `Gates` | `GATES_UNPAIRED`, `GATES_UNPAIRED_NAMES` | more than 10 % of `cm_*.sh` gates have no `*_mutation_test.sh` / `*_selftest.sh` sibling; `GATES_UNPAIRED_NAMES` names them |
| `Mutation` | `MUTATION_TESTS` vs `GATES_PAIRED` | fewer mutation tests than paired gates |
| `Progressive` | `CANON_SHA` vs `CATALOG_SHA` | `progressive/catalog.json` was not regenerated after `Constitution.md` changed |
| `Submodules` | `SUBMODULES_DECLARED` vs `SUBMODULES_LINKED` | a `path =` in `.gitmodules` has no mode-160000 entry in `git ls-files -s`, or the reverse |
| `Twins` | `TWIN_DOCS`, `TWIN_DOCS_STALE` | (only when the formats-export switch is on) a `.md` was committed after its sibling, and the canon header does not declare the staleness pending |

**It worked when** `--facts` shows the conflicting pair now agreeing and `--check` exits 0.

A red badge you cannot explain is a question for the fact, not for the colour. Never edit the
colour to make it green: that is the exact bluff §11.4.259(C) exists to forbid.

---

## Task: add a static (link) badge

For a badge with no computed value — a link to an external tool, a chat, a docs site.

1. Add one line to `config/static_badges.list`. It must be either
   `![alt](https://url)` or `[![alt](https://url)](https://link)`, with no spaces, quotes, angle
   brackets, backticks or parentheses inside the URLs. `#` starts a comment line.
2. Pick an alt that no derived badge and no earlier static line already uses.
3. Regenerate the row (`--print`) and paste it into `README.md`.
4. Verify:
   ```bash
   bash scripts/badges/compute_badges.sh --check; echo "exit=$?"          # expect 0
   bash scripts/badges/test_static_badges.sh;  echo "exit=$?"             # expect 0
   ```

**It worked when** the badge appears at the end of the row, does not move the Readiness gauge, and
both commands exit 0.

A rejected line makes the computer exit 2 and print **no** row at all — that is deliberate. A
half-valid row would be worse than none.

---

## Task: turn formats export on or off for one run

You rarely need this. The switch ships off, which means only `.md` documents exist and `Twins`
reads gray `markdown only`.

- one run, on: `DOCS_EXPORT=1 bash scripts/badges/compute_badges.sh --check`
- one run, off: `DOCS_EXPORT=0 bash scripts/badges/compute_badges.sh --check`

**It worked when** `--facts` shows `FORMATS_EXPORT=` the value you passed and the `Twins` badge
changes between `markdown only` (off) and `N/M current` (on).

Repository-wide or constitution-wide changes (a policy file, or the conf value) are decisions, not
convenience switches — see the manual. Do not flip the conf to make a red `Twins` go away; that
turns a measured fact into an unasked question.

---

## Task: prove the computer still works before trusting it

Run this whenever you touch the script, the static list, or the switch, and whenever a `--check`
result is surprising.

```bash
bash scripts/badges/compute_badges.sh --selftest; echo "exit=$?"
```

Expected final line: `SELFTEST PASS: golden-good all green, golden-bad red, negative-control
BLIND, amber form ok, PROVISIONAL heading (any case) amber + gauge not green, switch-off Twins
gray + gauge unmoved + lib-absent BLIND`.

**It worked when** exit is 0 and that line is present.

The negative controls are the interesting half: they assert the computer returns **BLIND (2)** —
not a green row — when the index is missing and when `scripts/formats_export_lib.sh` is missing. A
computer that returned green on a missing source would be the defect it exists to catch.

---

## Task: diagnose BLIND (exit 2)

Exit 2 means one source of truth could not be read, so **no row was printed**. The message on
stderr names it. The common ones:

| Message | Fix |
| --- | --- |
| `BLIND: missing source of truth: <file>` | the named file is absent or empty in `--root` — point `--root` at the right tree, or restore the file |
| `BLIND: missing scripts/gates` | `--root` is not a constitution tree |
| `BLIND: index/catalog fields unreadable` | `constitution_index.yaml` exists but has no usable source SHA / anchor count |
| `BLIND: missing source of truth: scripts/formats_export_lib.sh (formats-export switch)` | the switch reader is absent — restore it; do not delete the Twins badge to silence it |
| `BLIND: static badge list is not a readable regular file: <f>` | `config/static_badges.list` is missing, a directory, or unreadable |
| `BLIND: invalid static badge at <f>:<n> (grammar: …)` | a static line breaks the grammar; the message gives file and line number |
| `BLIND: static badge alt '<alt>' at <f>:<n> duplicates a derived or earlier badge alt` | rename the alt |

**It worked when** `--check` exits 0 or 1 (a row was computed) rather than 2.

Exit 2 is not a failure of the tree's quality. It is the computer refusing to answer. Treat it as
"no measurement", never as "nothing wrong".

---

## Task: verify the provenance document still matches

`docs/BADGES.md` must describe every badge in the row.

1. Read the row: `bash scripts/badges/compute_badges.sh --print`
2. For each badge alt, confirm `docs/BADGES.md` has a `## <alt>` section with a `Source:` line.
3. Run the gate:
   ```bash
   bash scripts/gates/cm_badge_machine_derived_source.sh; echo "exit=$?"
   ```

**It worked when** the gate passes and every alt in the row has a section.

Adding a badge without adding its section leaves a badge whose provenance nobody can check — the
gate treats that as a finding, correctly.
