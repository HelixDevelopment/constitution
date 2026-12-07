# cm_oracle_strategy_named_and_independent.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-06T14:59:56Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The convention (the machine-checkable contract)](#the-convention-the-machine-checkable-contract)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-ORACLE-STRATEGY-NAMED-AND-INDEPENDENT` for **§11.4.245**.

§11.4.245 mandates that every test **first** identify its **oracle** — the mechanism deciding PASS vs FAIL for
the input it drives — drawn from a closed 7-member strategy set, with *"NO other classes"*:

```text
SPECIFIED | DERIVED | METAMORPHIC | GOLDEN-MASTER/CHARACTERIZATION |
INVARIANT | STATISTICAL | HUMAN
```

Authoring a test **without** naming its oracle strategy produces the *"test agrees with code"* anti-pattern: a
test that asserts whatever the code under test happens to produce, so it passes as long as the code produces
*anything*, and never catches a wrong output.

This gate is the **hard-gated, literally checkable half** of the anchor. It walks Python test-function
definitions and FAILs when either:

- a test has **no** oracle-strategy annotation; or
- the annotated value is **not** one of the closed seven — a typo'd or invented strategy name is caught too, per
  the anchor's *"NO other classes"*.

### The convention (the machine-checkable contract)
Every `def test_*(` / `async def test_*(` function must carry, either as a `#`-comment within **3 lines** of the
`def` line **or** as a line inside the function's own docstring, the pattern

```text
oracle: <STRATEGY>
```

Case-insensitive on both `oracle` and the strategy token; hyphens and underscores are interchangeable, so
`GOLDEN-MASTER` and `GOLDEN_MASTER` are the same closed-set member. The strategy must be one of the seven above
(the set the gate matches is `SPECIFIED | DERIVED | METAMORPHIC | GOLDEN_MASTER | CHARACTERIZATION | INVARIANT |
STATISTICAL | HUMAN`).

## Prerequisites
- `bash`, `python3` (for the AST walk), `git` for the ratchet modes.
- A scan root (default resolved from the gate location; otherwise `--root`).
- For ratchet modes, a baseline file (default per the gate) and optionally an exclusions list.

## Usage examples
```bash
# the pre-build scan
bash scripts/gates/cm_oracle_strategy_named_and_independent.sh

# explicit root and glob
bash scripts/gates/cm_oracle_strategy_named_and_independent.sh --root . --glob 'tests/**/test_*.py'

# ratchet: refuse when any file's count rises above its baseline
bash scripts/gates/cm_oracle_strategy_named_and_independent.sh --baseline config/oracle_baseline.tsv

# record the current counts as the baseline
bash scripts/gates/cm_oracle_strategy_named_and_independent.sh --write-baseline

# adopt NEW files only (never raises or lowers an existing entry), with an audited reason
bash scripts/gates/cm_oracle_strategy_named_and_independent.sh \
  --adopt-new-files --reason "new tests landed 2026-12-04"
```
Flags: `--root`, `--glob`, `--quiet`, `--strict`, `--baseline`, `--base`, `--exclusions`, `--write-baseline`,
`--adopt-new-files`, `--reason`, `--include-third-party`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every scanned test names a closed-set oracle strategy (and, in ratchet mode, no file exceeds its baseline). |
| `1` | At least one test is unannotated or names an out-of-set strategy; or, in ratchet mode, a file's count is above its baseline. |
| `2` | **BLIND / config error** — bad usage, no resolvable root, a missing or malformed baseline, a malformed exclusions list, or an invalid flag combination. |

The BLIND branches are unusually rich here and they matter, because every one of them would otherwise be a silent
pass:

- a **missing or malformed baseline is a config error (rc=2, "BLIND"), never a silent pass**;
- `--base` on a dirty/ambiguous history is **BLIND (rc 2), never a sliding `HEAD~1`**;
- an exclusions list with a broken path segment (`./`, `//`, a trailing slash, a duplicate) or a wrong column
  count is **BLIND**, never collapsed;
- an exclusion **class outside the closed set** `{frozen-red-evidence}` is **BLIND**;
- an exclusion entry that is not a regular file yields **no list** (not a silent skip).

So exit 2 means *the ratchet's own configuration cannot be trusted*, and the counts it would have compared are
meaningless.

## Edge cases
- **Flag combinations are validated, not silently resolved.** `--adopt-new-files` with `--base`,
  `--write-baseline` or `--strict` is refused (2); `--reason` without `--adopt-new-files` is refused (2);
  `--adopt-new-files` with an empty or multi-line `--reason` is refused (2).
- **Adoption never moves an existing entry.** It adds baseline rows only for files that have none — a ratchet
  that could raise an existing entry on demand is not a ratchet.
- **`--base` is the sliding-reference mode and is refused when the history is ambiguous**, because a silently
  chosen base changes what "newly introduced" means.
- **The 3-line window is the contract.** A comment further away than 3 lines from the `def` does not count, and
  neither does an annotation attached to the wrong test.
- **`--strict` vs default** changes whether pre-existing unannotated tests are tolerated under the ratchet; the
  baseline is what makes brownfield adoption possible without a mass edit.
- **Honest scope (§11.4.6).** A PASS proves every scanned test **names** a closed-set strategy. It does **not**
  prove the named oracle is genuinely **structurally independent** of the code under test — that judgement is the
  §11.4.245 reviewer's, and the anchor's own text names it as the third thing an §11.4.194 review verifies.
- **The `# basis: <text>` line is deliberately NOT enforced (CON-044).** Some annotations carry a separate comment
  line stating where the expected value comes from; 115 such lines exist in 8 files under `submodules/llmctl/tests/py`
  (oracle waves b2/b3), always ABOVE a bare `# oracle: X`, while every annotation in this repository's own tracked
  `*.py` files (414 of them, 2026-12-06) puts its justification in the `# oracle: X (reason)` parenthetical. The gate
  accepts both and requires neither, because a presence-only check cannot tell whether the basis text is TRUE or
  independent of the code under test (§11.4.245 leaves independence to the reviewer), so enforcing it would reward
  filler (the "presence ≥ 1" pattern §11.4.227 warns against) and would fail all 414 parenthetical-form annotations.
  **Neither the anchor nor any other governance file defines `# basis:`** — the only definition is the gate's own
  header and this guide, so a gate cannot enforce a grammar the canonical text does not establish; making it
  mandatory (and fixing its grammar) is an operator decision (§11.4.66), to be written into the anchor before the
  gate changes. The decision is documented AND pinned, never a claim left without its check. The counts are
  control-needled (§11.4.273): the same scan finds 752 `def test_` definitions in this repository and 235 in the
  llmctl files, so the zero `# basis:` lines outside `submodules/` is a real zero, not a blind one.
  One consequence is a real rule: **order matters** — the basis line goes ABOVE the oracle
  line, because it occupies one of the 3 window slots (`# basis:` then `# oracle: X` then up to two decorators then
  `def` PASSes; oracle above basis with two decorators FAILs). A lone `# basis:` line is not an annotation, even
  when it carries a strategy token. Pinned by section 8 of the mutation test, which kills the require-basis and
  accept-basis-as-keyword gate variants.

## Internal behaviour
Parses the flag set and validates combinations (exit 2). It resolves `root` (exit 2 if none), guards the
directory, resolves the baseline and exclusions (each BLIND-guarded on malformed input), selects the base
revision for ratchet mode (BLIND when ambiguous), then walks the glob for Python test functions and inspects each
`def`'s surrounding 3 lines and its docstring for an `oracle:` annotation. It compares the strategy against the
closed set, tallies per-file counts, and compares them against the baseline. Exit 1 on any finding or ratchet
exceedance, else 0.

## Related scripts
- `scripts/gates/cm_oracle_strategy_named_and_independent_mutation_test.sh` — the paired §1.1 mutation test; it
  strips an annotation and injects an invented strategy, and proves both flip the gate.
- `config/oracle_ratchet_adoptions.log` — the audited append log for `--adopt-new-files`.
- `scripts/gates/cm_evidence_analyzer_self_validated.sh` — the sibling for oracle-provenance of analyzers.

## Last verified
2026-12-04 — the closed seven-member set, the 3-line annotation window, the ratchet modes, the BLIND config
branches, flags and exit contract read from `scripts/gates/cm_oracle_strategy_named_and_independent.sh` (744
lines) in this worktree.
