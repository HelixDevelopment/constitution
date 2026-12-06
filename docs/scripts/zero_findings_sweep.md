# `scripts/audit/zero_findings_sweep.sh` — the §11.4.261 zero-findings audit sweep

**Revision:** 10
**Last modified:** 2026-12-06T17:39:22Z

## Overview

`scripts/audit/zero_findings_sweep.sh` is the project's **mechanical zero-findings audit
sweep** mandated by Constitution §11.4.261(B): it iterates the closed ten-class finding
vocabulary over the repository's code / config / docs and emits a machine-readable JSONL
ledger that two gates consume:

| Consumer | Reads | Contract |
|---|---|---|
| `scripts/gates/cm_zero_findings_audit_sweep.sh` | this script | present, executable, `bash -n` clean, names all 10 vocabulary classes + all 3 fixture classes, `--selftest` exits 0 |
| `scripts/gates/cm_zero_findings_monotone_ratchet.sh` | `docs/findings/zero_findings_ledger.jsonl` + `docs/findings/zero_findings_ratchet.tsv` + `docs/findings/zero_findings_class_kinds.tsv` | per-class live count ≤ checked-in ceiling; a class absent from the snapshot tolerates zero; the reserved `CODE_TOTAL` and `UNIMPLEMENTED_GATE_DEBT` rows ceiling **one metric each** (never a shared total — see *Two metrics, not one*) |
| `scripts/gates/cm_every_finding_closed_or_tracked.sh` (registered deferral `OWED-GATE-021`) | the same ledger | each row's `status` ∈ {`closed`, `tracked`} with its evidence fields |

The sweep is a **text scanner**, not a semantic analyser. Every class is detected
approximately; the per-class limits are enumerated below and in the script header. A class
reporting `0` means *the detector's shape is not present*, never *the class cannot occur* —
the `--selftest` mode proves each detector fires on a planted violation, which is the only
claim this tool makes (§11.4.107(10)).

## Prerequisites

- `bash`, `git` (optional — the tool falls back to `find`), `grep`, `awk`, `sed`, `sort`,
  `cut`, `sha256sum`, `mktemp`, and `python3` only for the test's JSON shape check.
- No shared library, no network, no credentials.
- A full run over this repository (10,724 tracked files) takes ≈10 s and is read-only.

## Usage examples

```bash
# the ratchet baseline: per-class counts + CODE_TOTAL + UNIMPLEMENTED_GATE_DEBT (no ledger)
scripts/audit/zero_findings_sweep.sh --summary-only

# an explicit class-kind registry (default: <this repo>/docs/findings/zero_findings_class_kinds.tsv)
scripts/audit/zero_findings_sweep.sh --summary-only --class-kinds /path/to/zero_findings_class_kinds.tsv

# regenerate the checked-in ledger (atomic write: temp file + rename)
scripts/audit/zero_findings_sweep.sh --root . --out docs/findings/zero_findings_ledger.jsonl --summary

# CI / pre-build: the machinery gate (also proves --selftest)
bash scripts/gates/cm_zero_findings_audit_sweep.sh

# the ratchet gate: live counts vs the checked-in ceiling
bash scripts/gates/cm_zero_findings_monotone_ratchet.sh

# prove the sweep itself still distinguishes clean from dirty
scripts/audit/zero_findings_sweep.sh --selftest
# -> selftest: golden-good=OK golden-bad=OK negative-control=OK (bad_findings=10, classes_detected=10/10)

# one ledger row per finding, on stdout, piped anywhere
scripts/audit/zero_findings_sweep.sh | jq -r 'select(.class=="danger_zone") | .file + ":" + (.line|tostring)'
```

Rebuild the ratchet snapshot from the sweep's own output — never hand-pick the numbers:

```bash
{ printf '# <class>\t<max-count>\n'; scripts/audit/zero_findings_sweep.sh --summary-only; } \
  > docs/findings/zero_findings_ratchet.tsv
```

## Two metrics, not one (measured 2026-12-06)

The closed vocabulary mixes **two incompatible measurements**, and summing them produced a
number that could not honestly be called code debt:

| Metric | Sums | What it measures |
|---|---|---|
| `CODE_TOTAL` | the nine **codebase** classes | findings an auditor found by **scanning the tree** |
| `UNIMPLEMENTED_GATE_DEBT` | the **register** classes (`gap`) | the **size of a promise list** — one row per gate name registered as owed in `scripts/gates/gate_ledger_deferrals.tsv`, read from a file, never from the code |

Measured on 2026-12-06: of the **1885** rows the sweep emitted, **585 were registry rows**, so
31% of what was reported as "findings" were not code findings at all. The single `TOTAL` was
therefore **decomposed, not re-baselined** — `CODE_TOTAL` **1299** + `UNIMPLEMENTED_GATE_DEBT`
**585** = the previous `TOTAL` 1884, with each share now carrying its own ceiling in
`docs/findings/zero_findings_ratchet.tsv`, so neither can borrow the other's headroom.

Both metrics are already in that split; the **register** half keeps growing its own way
(`gap` rose from 177 at adoption to 585 today while `danger_zone` fell) — which is exactly why
one number could not describe both. The live values on 2026-12-07 were `CODE_TOTAL` 1164 /
`UNIMPLEMENTED_GATE_DEBT` 585 (dated measurements, not constants).

Which classes are register-kind is **data**, not code:
`docs/findings/zero_findings_class_kinds.tsv` (`<class>\t<code|register>`, one row per class; a
class **not** listed counts as `code` — the conservative direction, so a new class inflates the
visible code number instead of hiding in the register bucket). A missing, malformed, duplicate
or unknown-class registry makes `--summary` / `--summary-only` exit `2` (`CLASS_KINDS_*`) rather
than emit one ambiguous total.

## The closed ten-class vocabulary (measured on this repository)

These are the numbers of the adoption-day run, quoted from
`--summary-only` (the ratchet snapshot was generated from the same output):

| Class | Count | What the detector actually reads | Known limit |
|---|---|---|---|
| `shortcoming` | 5 | `SHORTCOMING:` / `KNOWN-LIMITATION` markers in code | only *declared* deficiencies are visible |
| `gap` | 177 | rows of `scripts/gates/gate_ledger_deferrals.tsv`: a `CM-*` gate named in the corpus with no implementation site — **register kind**: it is a promise-list size, and it sums into `UNIMPLEMENTED_GATE_DEBT`, never into `CODE_TOTAL` | an invented-but-unregistered gate is invisible |
| `weak_spot` | 174 | scripts under `scripts/` that never enable `set -u` | `set -u` presence is a proxy for unset-variable safety, not a proof |
| `danger_zone` | 16 | a **recursive** `rm` whose target token is a bare `$VAR`, in a file with no `safe_rm_rf` / `${VAR:?}` / `mktemp` guard (§11.4.287) | token-level; a delete assembled at run time is invisible, and one guarded delete marks the whole file guarded |
| `todo_fixme_placeholder` | 137 | `TODO` / `FIXME` anywhere in code; `XXX` / `HACK` / “for now” / “placeholder” on a **comment** line only | prose like “we still need to …” is invisible; a fixture string containing the marker is a candidate, not a fact |
| `skipped_test` | 0 | a skip marker (`.skip(`, `t.Skip(`, `@pytest.mark.skip`, `@unittest.skip`, `xit(`, `.pending(`) with no authorisation on the line (`SKIP-OK`, `reason=`, `authoris…`, a **quoted message argument**, or a comment-only mention) | an authorisation stated in a nearby comment or a CI variable reads as unauthorised |
| `bluff` | 0 | a `scripts/gates/cm_*.sh` that **has** an `exit` and only ever exits `0` (§11.4.115(F): a guard that cannot FAIL) | a gate that fails through a trailing `[ … ]` test's status is deliberately **not** classified — no false positives for the cost of missing that shape |
| `unresolved_item` | 566 | non-terminal `**Status:**` items in `docs/Issues.md` | reads the checked-in document, not the workable-items database |
| `divergent_stale_orphan` | 18 | byte-identical duplicate tracked files (§11.4.251 fork candidates) | **exact** duplicates only; near-duplicates are invisible. Generated propagation wrappers and test fixtures show up as candidates that need dispositioning |
| `uncatalogued_antipattern` | 218 → **71** | a closed denylist on code lines: pipe-to-shell, `--no-verify` (the **whole** flag), `git stash`, `chmod 777` — excluding comment-only lines, `guardrails:allow` escapes, and shapes that are only **MENTIONED** (measured 2026-12-07; see “Occurrence vs mention” below) | a denylisted string inside a Python/Go/JS string literal or a heredoc body is still reported (it is a carrier, §11.4.201(7)(a)); any anti-pattern outside the denylist is invisible |
| **`CODE_TOTAL`** | **1134** | sum of the nine codebase classes above | |
| **`UNIMPLEMENTED_GATE_DEBT`** | **177** | sum of the register classes (`gap`) | |

Two classes measured `0` on the adoption day (`skipped_test`, `bluff`). That is a
**measurement**, not a disconnected detector: `--selftest` reports
`classes_detected=10/10` because every class — including those two — fires on its planted
violation, and `tests/audit/test_zero_findings_sweep.sh` re-proves each class live-fire in
its own fixture tree (T3–T12).

## Occurrence vs mention in class 10 (measured 2026-12-07)

Class 10 asserts an **occurrence** of a shape — code that executes it — never a
**mention** (§11.4.201(7)(a)). Measured on this repository before the fix: **all 231**
live findings were carriers, so the class was measuring “how often this codebase names
security-review vocabulary”, not anti-patterns. A rule that fires on correct code is
itself the defect (§11.4.201(1)). Three refinements, each asserting the shape's real
condition, took the class from **231 → 71**:

| Refinement | What it asserts | Measured yield |
|---|---|---|
| Whole-flag match | `--no-verify` must not match the unrelated `--no-verify-signatures`; a substring is a false match, not a finding | 1 |
| Shell data-string filter | in a `*.sh` file a shape inside a data string (`'…'`, or a `"…"` outside any `$( )` / backtick substitution) is a mention — an install usage line, a user message, a pattern definition or a fixture payload is not an executed command | 60 |
| Docstring code-span filter | in a `*.py` file an ODD number of backticks before the shape means it sits inside a markdown code-span in prose (Python has no backtick operator) | 25 |
| Retired entry | `eval[[:space:]]+"?\$` matched all 82 dynamic-eval sites, every one idiomatic (bash-3.2 nameref emulation, saved-trap restore, function extraction, config parsing, test-harness dispatch) | 82 |

The filter is deliberately CONSERVATIVE in the false-positive direction: it never hides a
real occurrence.

- A line that re-enters code via `eval` or a shell `-c` **keeps** its finding.
- A shape inside a `$( )` / backtick command substitution is executed code, so it fires
  (this is the same PATH distinction `scripts/hooks/guard-destructive-paths.py` models for
  §11.4.287).
- Every match on a line is scanned, so an occurrence standing beside a mention on the same
  line still fires.
- Heredoc bodies and Python/Go/JS string literals are **not** modelled as data: a shape
  there still reports. That is where the residual 71 lives — a Python mutation corpus, a
  `chmod 777` fixture directory, `git commit --no-verify` inside a `mktemp` fixture repo,
  the guard's own rule, and the project's own `curl | bash` installer being tested.

The `eval "$…"` entry was retired rather than tuned, with the reason recorded in-source:
the token cannot distinguish idiomatic indirection from injection, and the RISK it stood for
(an eval'd string executing a destructive or forbidden command) is enforced at the runtime
hook seam, which models the path — `guard-destructive-paths.py` recurses into `eval`
(§11.4.287(A)) and `guard-forbidden-commands.sh` blocks the forbidden commands.

## Record shape

One JSON object per line, deterministic order (vocabulary order, then file, then line),
no timestamps and no absolute paths, so the checked-in ledger diffs honestly:

```json
{"finding_id":"ZF-0001","class":"shortcoming","file":"scripts/x.sh","line":42,
 "description":"declared deficiency marker (SHORTCOMING:/KNOWN-LIMITATION) in source",
 "status":"open","tracker_ref":"","mitigation_evidence":"","sweep_version":"1.0.0"}
```

`status` is the §11.4.261(D) closed disposition set:

| Status | Meaning here | When it is emitted |
|---|---|---|
| `tracked` | already carried by a checked-in registry | `gap` (its `OWED-GATE-*` id from the deferral registry), `unresolved_item` (its `CON-*` id from `docs/Issues.md`) |
| `closed` | repaired with defect-layer evidence | not emitted by the sweep — a closed finding stops being detected |
| `open` | real, and not yet carried by any registry | everything else. Honest default; never faked |

Consequence worth stating plainly: because the seven registry-less classes emit `open`,
`scripts/gates/cm_every_finding_closed_or_tracked.sh` (registered deferral `OWED-GATE-021`)
now reports those rows instead of passing vacuously on an absent ledger. That is the true
state — the debt needs a tracked item or a fix — not a defect of this sweep.

## Edge cases

- **Empty tree.** An empty directory reports zero findings (no phantom row).
- **Non-git tree.** `git ls-files` is used only when the scan root *is* its own repository
  (its `rev-parse --show-toplevel` equals the root); otherwise `find -type f`. A scan root
  nested inside a foreign repository therefore never lists foreign files.
- **Zero-byte files** are excluded from the duplicate detector (every empty file hashes the
  same and would otherwise dominate the class).
- **Self-exclusion.** `scripts/audit/`, `tests/audit/`, `docs/findings/` and this guide are
  excluded from the scan: they necessarily *contain* the patterns the sweep searches for
  (a carrier, not a finding — §11.4.201(7)(a)).
- **Determinism.** Two runs over an unchanged tree are byte-identical (§11.4.50) — asserted
  by test case T15, because a churning ledger cannot be a ratchet baseline.
- **Read-only.** The sweep never mutates the tree it audits (test case T16).

## Internal behaviour

1. Resolve the scan root (`--root`, else the repository containing the script — never the
   caller's cwd), enumerate files, write the per-extension work lists.
2. Run the ten detectors, each appending `class / file / line / status / tracker_ref /
   mitigation_evidence / description` rows.
3. Sort by (vocabulary index, file, line) and either render JSONL (`rows_to_jsonl`), render
the per-class counts plus `CODE_TOTAL` and `UNIMPLEMENTED_GATE_DEBT` (`--summary-only`), or
both. Both metrics are computed from the SAME rows, split by the class-kind registry — the
summary is refused (exit `2`) when that registry cannot be read, so there is never one
ambiguous total.
4. `--out` writes `"$out.tmp.$$"` then renames — a partial ledger is never left behind.
5. `--selftest` builds three `mktemp -d` fixture trees and runs the **real** detectors over
   each: `golden_good` must yield 0 findings, `golden_bad` must yield at least one finding
   for **every** class, `negative_control` (prose TODO, guarded `rm -rf "${D:?}"`,
   `SKIP-OK reason=…`, a gate that can fail, a `guardrails:allow` escape, a closed item)
   must yield 0. Exit 0 only when all three hold.

## Related scripts

| Path | Relation |
|---|---|
| `scripts/gates/cm_zero_findings_audit_sweep.sh` | machinery gate over this script (+ paired mutation test) |
| `scripts/gates/cm_zero_findings_monotone_ratchet.sh` | ceiling gate over the ledger + ratchet snapshot (+ paired mutation test) |
| `scripts/gates/cm_every_finding_closed_or_tracked.sh` | disposition gate over the ledger (deferral `OWED-GATE-021`) |
| `scripts/gates/gate_ledger_deferrals.tsv` | the `gap` class's source of truth (§11.4.227(A)) |
| `docs/Issues.md` | the `unresolved_item` class's source of truth |
| `docs/findings/zero_findings_ledger.jsonl` | the checked-in ledger |
| `docs/findings/zero_findings_ratchet.tsv` | the checked-in monotone-decreasing ceilings (per-class + the two metric ceilings) |
| `docs/findings/zero_findings_class_kinds.tsv` | the code-vs-register class-kind registry the two metrics split by |
| `tests/audit/test_zero_findings_sweep.sh` | 24-case behavioural test: fixtures, per-class live-fire, record shape, determinism, read-only, paired mutation, gate integration, and the metric separation (T20–T22) |
| `scripts/lib/safe_rm.sh` | the `safe_rm_rf` helper the `danger_zone` class looks for (§11.4.287) |

Constitution anchors: §11.4.261, §11.4.107(10), §11.4.201, §11.4.50, §11.4.287, §11.4.251,
§11.4.115(F), §11.4.227(A), §11.4.15/§11.4.33, §11.4.6, §1.1, §11.4.18.

## Last verified date
2026-12-07 — `--selftest` → `classes_detected=10/10` (it also asserts the metric separation on
the golden-bad fixture and the class-10 mention carriers on the negative-control fixture);
`--summary-only` emits ten per-class rows plus `CODE_TOTAL` **1004** (was 1164) and
`UNIMPLEMENTED_GATE_DEBT` **585**, with **no** bare `TOTAL`; `tests/audit/test_zero_findings_sweep.sh`
→ `pass=32 fail=0` (T23–T27 cover the class-10 occurrence-vs-mention contract incl. a paired
mutation); `cm_zero_findings_audit_sweep.sh` → PASS; `cm_zero_findings_monotone_ratchet.sh
--from-ledger` → PASS against the checked-in ledger with every ceiling unchanged (the live
tree now sits BELOW each ceiling). Two honest residuals: the checked-in
`docs/findings/zero_findings_ledger.jsonl` predates this refinement (1749 rows; a fresh sweep
emits 1589 — regenerating it is a separate dispositioning pass), and
`cm_every_finding_closed_or_tracked.sh` FAILs on the PRE-EXISTING open rows (615 in the
checked-in ledger, 455 on a fresh sweep) — not caused by, and not fixed by, this change.
