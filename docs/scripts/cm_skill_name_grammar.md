# cm_skill_name_grammar.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
  - [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Enforces that every `SKILL.md` this project ships declares a `name:` that Pi will
actually accept.

## Overview

Pi requires a skill's `name:` to match `^[a-z0-9-]+$` — lowercase letters, digits and
hyphens only. A name with capitals or spaces is not rejected outright: Pi prints a
one-time startup warning and continues:

```
[Skill warnings]
  auto (project) ~/Projects/constitution/.pi/skills/multitrack/SKILL.md
    name contains invalid characters (must be lowercase a-z, 0-9, hyphens only)
```

That warning is printed once, at load, in a stream of other output. Four of this
project's own skills carried invalid names (`Action Prefix System`, `Multitrack`,
`Reporting Workable Items`, `Workable Item Lifecycle`) for an unknown period because
nothing asserted the condition and the warning was easy to scroll past.

This gate asserts it (§11.4.201 — a defect that only appears as a startup warning
needs a gate, not discipline).

## Prerequisites

None beyond `bash`, `grep`, `sed`, `find`.

## Usage

```bash
# the repo's own trees
bash scripts/gates/cm_skill_name_grammar.sh

# another project
bash scripts/gates/cm_skill_name_grammar.sh --root /path/to/project
```

Output is one line per violation plus a summary:

```
BAD-NAME  .../.pi/skills/multitrack/SKILL.md  name='Multitrack'  (must match ^[a-z0-9-]+$: lowercase a-z, 0-9, hyphens only)
CM-SKILL-NAME-GRAMMAR: scanned=12 invalid=1 missing_name=0 trees='.pi/skills skills'
```

### Exit codes

| Exit | Meaning |
| --- | --- |
| 0 | every skill name is valid |
| 1 | at least one invalid name — the violation lines name the file and value |
| 2 | **BLIND** — no skill tree found, no `SKILL.md` at all, or a `SKILL.md` with no `name:` field. Never a pass (§11.4.201(6)) |
| 64 | usage error |

## Edge cases

- **Two trees are scanned.** `.pi/skills` is what Pi auto-loads for this project (where
  the warnings came from); `skills/` is the canonical tree symlinked into
  `~/.pi/agent/skills` on this host. Either can drift independently, so both are checked.
- **Quoted names are accepted.** Some trees write `name: "foo"`. The quotes are stripped
  before the grammar check, because Pi accepts the quoted form.
- **A missing `name:` is BLIND, not a violation.** A skill that cannot be loaded by name
  is a different failure from a skill with a bad name, and it exits 2 so the two are
  never conflated.
- **Zero `SKILL.md` files is BLIND.** A scanner that sees nothing must not report clean —
  that is the false-null this family of gates exists to prevent.
- **This does not re-check §11.4.29.** Directory naming is that anchor's job. This gate
  checks the frontmatter Pi actually parses.

## Internal behaviour

1. Resolve `--root` (default: the repo the script lives in).
2. Collect the present skill trees from `.pi/skills` and `skills`.
3. `find` each tree at depth 2 for `SKILL.md`.
4. For each: read the first `name:` line, strip whitespace and surrounding quotes,
   test against `^[a-z0-9-]+$`.
5. Print violations; exit 2 on blind/missing-name, 1 on violations, 0 otherwise.

## Related scripts

- `tests/gates/cm_skill_name_grammar_mutation_test.sh` — the §1.1 paired mutation
  (6 cases: capitalised, spaced, underscored, empty name, absent tree, valid-name
  golden-FALSE).
- `scripts/gates/cm_doc_reachability.sh` — the sibling "is the artefact present and
  reachable" gate.

## Last verified

`2026-12-05` — gate PASS on the live repo (12 skills, 0 invalid); mutation test 6/6;
`CM-GATE-LEDGER-RATCHET` PASS with `unimplemented=0`.
