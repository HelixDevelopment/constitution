# `scripts/audit/zero_findings_sweep.sh` — the §11.4.261 zero-findings audit sweep

| Field | Value |
| --- | --- |
| Revision | 15 |
| Created | 2026-12-03 |
| Last modified | 2026-12-06T20:35:32Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Two metrics, not one (measured 2026-12-06)](#two-metrics-not-one-measured-2026-12-06)
- [The closed ten-class vocabulary (measured on this repository)](#the-closed-ten-class-vocabulary-measured-on-this-repository)
- [Carrier vs fork candidate in class 9 (measured 2026-12-06)](#carrier-vs-fork-candidate-in-class-9-measured-2026-12-06)
- [Occurrence vs mention in class 10 (measured 2026-12-07)](#occurrence-vs-mention-in-class-10-measured-2026-12-07)
- [Marker vs word in class 5 (measured 2026-12-06)](#marker-vs-word-in-class-5-measured-2026-12-06)
- [Record shape](#record-shape)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

`scripts/audit/zero_findings_sweep.sh` is the project's **mechanical zero-findings audit
sweep** mandated by Constitution §11.4.261(B): it iterates the closed ten-class finding
vocabulary over the repository's code / config / docs and emits a machine-readable JSONL
ledger that two gates consume:

| Consumer | Reads | Contract |
| --- | --- | --- |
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
| --- | --- | --- |
| `CODE_TOTAL` | the nine **codebase** classes | findings an auditor found by **scanning the tree** |
| `UNIMPLEMENTED_GATE_DEBT` | the **register** classes (`gap`) | the **size of a promise list** — one row per gate name registered as owed in `scripts/gates/gate_ledger_deferrals.tsv`, read from a file, never from the code |

Measured on 2026-12-06: of the **1885** rows the sweep emitted, **585 were registry rows**, so
31% of what was reported as "findings" were not code findings at all. The single `TOTAL` was
therefore **decomposed, not re-baselined** — `CODE_TOTAL` **1299** + `UNIMPLEMENTED_GATE_DEBT`
**585** = the previous `TOTAL` 1884, with each share now carrying its own ceiling in
`docs/findings/zero_findings_ratchet.tsv`, so neither can borrow the other's headroom.

Both metrics are already in that split; the **register** half keeps growing its own way
(`gap` rose from 177 at adoption to 585 today while `danger_zone` fell) — which is exactly why
one number could not describe both. The live values move with every wave — at the 2026-12-06T19:30Z
reading they were `CODE_TOTAL` **695** / `UNIMPLEMENTED_GATE_DEBT` **569** (re-derive them with
`--summary-only`; a quoted pair without its reading time is already wrong).

Which classes are register-kind is **data**, not code:
`docs/findings/zero_findings_class_kinds.tsv` (`<class>\t<code|register>`, one row per class; a
class **not** listed counts as `code` — the conservative direction, so a new class inflates the
visible code number instead of hiding in the register bucket). A missing, malformed, duplicate
or unknown-class registry makes `--summary` / `--summary-only` exit `2` (`CLASS_KINDS_*`) rather
than emit one ambiguous total.

## The closed ten-class vocabulary (measured on this repository)

These class rows are the numbers of the **adoption-day** run, quoted from
`--summary-only` (the ratchet snapshot was generated from the same output); the two metric rows below
the classes carry their own, later reading because those are the numbers this section exists to
explain. Every value here is a dated measurement — re-derive with `--summary-only` before quoting.

| Class | Count | What the detector actually reads | Known limit |
| --- | --- | --- | --- |
| `shortcoming` | 5 | `SHORTCOMING:` / `KNOWN-LIMITATION` markers in code | only *declared* deficiencies are visible |
| `gap` | 177 | rows of `scripts/gates/gate_ledger_deferrals.tsv`: a `CM-*` gate named in the corpus with no implementation site — **register kind**: it is a promise-list size, and it sums into `UNIMPLEMENTED_GATE_DEBT`, never into `CODE_TOTAL` | an invented-but-unregistered gate is invisible |
| `weak_spot` | 174 | scripts under `scripts/` that never enable `set -u` | `set -u` presence is a proxy for unset-variable safety, not a proof |
| `danger_zone` | 16 | a **recursive** `rm` whose target token is a bare `$VAR`, in a file with no `safe_rm_rf` / `${VAR:?}` / `mktemp` guard (§11.4.287) | token-level; a delete assembled at run time is invisible, and one guarded delete marks the whole file guarded |
| `todo_fixme_placeholder` | 137 → **0** | a **marker in marker position** (measured 2026-12-06): `TODO` / `FIXME` / `HACK` / `XXX` as the first token of the line's **first** comment (`x = 1  # TODO: …`, `# FIXME: …`, ` * HACK: …`), or a **bare** `placeholder` / `for now` declaration | prose like “we still need to …” carries no marker; so does a marker written mid-comment (`# see TODO: …`), and one sharing its line with an unbalanced quote |
| `skipped_test` | 0 | a skip marker (`.skip(`, `t.Skip(`, `@pytest.mark.skip`, `@unittest.skip`, `xit(`, `.pending(`) with no authorisation on the line (`SKIP-OK`, `reason=`, `authoris…`, a **quoted message argument**, or a comment-only mention) | an authorisation stated in a nearby comment or a CI variable reads as unauthorised |
| `bluff` | 0 | a `scripts/gates/cm_*.sh` that **has** an `exit` and only ever exits `0` (§11.4.115(F): a guard that cannot FAIL) | a gate that fails through a trailing `[ … ]` test's status is deliberately **not** classified — no false positives for the cost of missing that shape |
| `unresolved_item` | 566 | non-terminal `**Status:**` items in `docs/Issues.md` | reads the checked-in document, not the workable-items database |
| `divergent_stale_orphan` | 22 → **0** | a byte-identical duplicate of a **maintained source** file (§11.4.251 fork candidate), excluding a **tracked symlink** (a pointer, which `sha256sum` follows) and the closed non-source class list (`tests/fixtures/**`, `docs/qa/**`, `.specify/**`) — measured 2026-12-06; see “Carrier vs fork candidate” below | **exact** duplicates only; near-duplicates are invisible, and a genuine fork of a maintained file placed **inside** a fixture / evidence / scaffolding tree is invisible too |
| `uncatalogued_antipattern` | 218 → **0** | a closed denylist on code lines: pipe-to-shell, `--no-verify` (the **whole** flag), `git stash`, `chmod 777` — reported only where the project's SHIPPED code PERFORMS the shape; a shape that is only **MENTIONED** (a message, a usage line, a pattern/regex, a denylist set element, a fixture in a test or per-run-evidence file, a line inside a multi-line help literal) is a carrier (measured 2026-12-07; see “Occurrence vs mention” below) | a heredoc body is still reported; a **real** occurrence inside a test / per-run-evidence file is invisible here; any anti-pattern outside the denylist is invisible |
| **`CODE_TOTAL`** | **695** (2026-12-06T19:30Z) | sum of the nine codebase classes above; 1134 when this table was first written, 695 after the class-9 and class-10 carrier fixes. The number moves with every wave — re-derive it | |
| **`UNIMPLEMENTED_GATE_DEBT`** | **569** (same reading) | sum of the register classes (`gap`): 177 on the adoption day, 569 at this reading | |

Two classes measured `0` on the adoption day (`skipped_test`, `bluff`). That is a
**measurement**, not a disconnected detector: `--selftest` reports
`classes_detected=10/10` because every class — including those two — fires on its planted
violation, and `tests/audit/test_zero_findings_sweep.sh` re-proves each class live-fire in
its own fixture tree (T3–T12).

## Carrier vs fork candidate in class 9 (measured 2026-12-06)

Class 9 asserts the real condition of a §11.4.251 fork candidate: **two MAINTAINED
copies of one thing**. Measured on this repository before the fix — all **22** live
findings were carriers of something else, so the class was counting the repository's
correct use of two opposite patterns:

| Carrier shape | Count | Why it is not a fork candidate |
| --- | --- | --- |
| a **tracked symlink** | 3 | a symlink stores a *pointer*, not a second copy — it is exactly the inherit-by-reference form §11.4.177 **mandates** (`scripts/release.sh -> release/release_all.sh`, `.pi/extensions/*.ts -> plugins/**`). It was reported because `sha256sum` follows the link and so hashed the target's bytes a second time. Git's mode `120000` is authoritative for a tracked file; a non-git root needs no subtraction because its census is `find -type f`, which never lists a link |
| a **test-fixture copy** | 6 | fixture INPUT data: byte-identity there **is** the controlled variable (`er_unchanged/verifier.sh` must equal `er_changed_input/verifier.sh`, and the handoff fixture's `notes_as_first_written.md` is the pre-tamper baseline its golden-bad twin tampers from) |
| a **frozen real-sample copy** | 5 | `gate_audit/_shared/real_sample/` freezes 5 live propagation-gate files “copied verbatim — never hand-edited” (its own README states why: the audit test needs a *real-shaped* gate, and a frozen one cannot chase a moving tree) |
| a **per-run QA evidence copy** | 7 | `docs/qa/**` records a run: identical content across two runs is the **record** of “this run changed nothing”; deleting or linking it would falsify the record |
| the **SpecKit seed** | 1 | `.specify/` is tool scaffolding owned by `specify init`; `memory/constitution.md` is **by construction** a copy of the `templates/constitution-template.md` it is seeded from |

Both exclusions are pinned by assertion, not by prose: `tests/audit/test_zero_findings_sweep.sh`
T31 builds a GIT fixture tree holding one genuine `scripts/` fork beside all four carrier
shapes and requires **exactly one** finding (the real fork); T32 requires the same single
finding from a non-git copy of that tree; and T33 is the paired §1.1 mutation — with the
pre-fix census restored (hash everything, no non-source filter) **all four carrier shapes
fire** (5 findings), which is what makes T31/T32 load-bearing rather than inert.

Invisible by the refined shape: a near-duplicate fork, and a genuine fork of a maintained
source file placed inside a fixture / evidence / scaffolding tree.

## Occurrence vs mention in class 10 (measured 2026-12-07)

Class 10 asserts an **occurrence** of a shape — code that executes it — never a
**mention** (§11.4.201(7)(a)). Measured on this repository before the fix: **all 231**
live findings were carriers, so the class was measuring “how often this codebase names
security-review vocabulary”, not anti-patterns. A rule that fires on correct code is
itself the defect (§11.4.201(1)). Seven refinements, each asserting the shape's real
condition, took the class from **231 → 0**:

| Refinement | What it asserts | Measured yield |
| --- | --- | --- |
| Whole-flag match | `--no-verify` must not match the unrelated `--no-verify-signatures`; a substring is a false match, not a finding | 1 |
| Shell data-string filter | in a `*.sh` file a shape inside a data string (`'…'`, or a `"…"` outside any `$( )` / backtick substitution) is a mention — an install usage line, a user message, a pattern definition or a fixture payload is not an executed command | 60 |
| Docstring code-span filter | in a `*.py` file an ODD number of backticks before the shape means it sits inside a markdown code-span in prose (Python has no backtick operator) | 25 |
| Retired entry | `eval[[:space:]]+"?\$` matched all 82 dynamic-eval sites, every one idiomatic (bash-3.2 nameref emulation, saved-trap restore, function extraction, config parsing, test-harness dispatch) | 82 |
| **File role** | a test / fixture / per-run-evidence file is not shipped behaviour, and a fixture OF a forbidden shape must exist for its own detector to be testable (§11.4.27(A)) — decided from the path, structurally | 64 |
| **Multi-line literal** | a line that begins inside a single-quoted shell literal opened on an earlier line is DATA (a `printf`/help body); a line-oriented scan cannot see the opening quote | 3 |
| **Pattern position** | after `=~` the rest of a `[[ ]]` test is a regular expression, so the shape is NAMED as the thing being matched | 1 |
| **Denylist collection** | a standalone string element of a `FORBIDDEN`/`DENY`/`BLOCK`/`ALLOW` set, or a `re.compile(` span, NAMES the shape rather than executing it | 1 |

The filter is deliberately CONSERVATIVE in the false-positive direction: it never hides a
real occurrence.

- A line that re-enters code via `eval` or a shell `-c` **keeps** its finding.
- A shape inside a `$( )` / backtick command substitution is executed code, so it fires
  (this is the same PATH distinction `scripts/hooks/guard-destructive-paths.py` models for
  §11.4.287).
- Every match on a line is scanned, so an occurrence standing beside a mention on the same
  line still fires.
- Heredoc bodies are **not** modelled as data: a shape there still reports.
- The `=~` suppression is LINE-WIDE: a real occurrence sharing one line with a `=~` test is
  not reported (measured and stated, not silently dropped).

The last four refinements are STRUCTURAL rather than textual, and each is pinned by a paired
§1.1 mutation in `tests/audit/test_zero_findings_sweep.sh` (T34–T38) proving it is
load-bearing: with the role filter disabled the three test/evidence fixture shapes fire again,
and `--selftest`'s negative control carries one fixture per rule (a test-role fixture, a
multi-line help literal, a `=~` pattern, a `FORBIDDEN_TOKENS` set element) so a regression in
any rule fails the sweep's own self-validation. Residual 0 on this repository means zero
shapes whose ROLE and CONSTRUCTION make them an execution; the honest limits above are what a
zero does **not** claim.

The `eval "$…"` entry was retired rather than tuned, with the reason recorded in-source:
the token cannot distinguish idiomatic indirection from injection, and the RISK it stood for
(an eval'd string executing a destructive or forbidden command) is enforced at the runtime
hook seam, which models the path — `guard-destructive-paths.py` recurses into `eval`
(§11.4.287(A)) and `guard-forbidden-commands.sh` blocks the forbidden commands.

## Marker vs word in class 5 (measured 2026-12-06)

Class 5 asserts a **marker** — a note the author left for themselves — never the marker
**word** (§11.4.201(7)(a)). Measured on this repository before the fix: **139 findings,
139 CARRIERS, 0 real**, so the class was measuring “how often this codebase names TODO
and placeholder”, not unfinished work. That is a rule firing on correct code, which is
itself the defect (§11.4.201(1)). Two earlier refinements (case-sensitive open-item
markers; prose markers confined to comment lines) removed part of the carrier set; what
remained was every marker NAMED inside a comment ABOUT markers, because detecting
placeholders is this repository's own subject matter.

The rule now requires **marker position**, judged line by line. Per-refinement yields
are measured on the 140 findings the previous rule emitted on this tree (139 on the first
measurement, 140 after concurrent work added one), classified by which refinement
rejects each:

| Refinement | What it asserts | Findings it rejects |
| --- | --- | --- |
| Marker heads the line's FIRST comment | a later `#` is content (TAP's `not ok … # TODO` directive, a quoted word) and a token mid-sentence is the object of a sentence, not a label | 125 |
| The token is in a comment at all | `PLACEHOLDER_RE = re.compile(…)`, a `sed s/CON-777/CON-XXX/` argument, `for m in … "XXX-MUTATION"` — code and data, not a note | 13 |
| The comment marker is not inside a literal | quote parity before the marker: `printf '# TODO: …'` WRITES a marker into a fixture, and a `"# placeholder …"` test string is a fixture payload | 2 |
| Marker label, not an enumeration of words | `TODO/TBD` and `FIXME / xxx+` enumerate the words the code treats as a marker | 0 on the deduped stream (2 on the underlying match lines — both sit later in files that already report an earlier line); retained because it is a distinct assertion, not because it moves today's count |

Both directions are pinned by test: `tests/audit/test_zero_findings_sweep.sh` T28
asserts every measured carrier form reports nothing, T29 asserts a real marker still
fires in all five shapes it is written, and T30 is the paired §1.1 mutation — with the
marker-position rule disabled in a scratch copy, T28's carrier fixture fires (4
findings), so T28 passes because the rule works, not because the fixture is inert. The
`--selftest` negative-control tree carries the same carrier forms.

Stated limits (§11.4.6): a marker sharing its line with an unbalanced quote is not seen;
`--` comments (SQL / Lua / Haskell) are not matched because no scanned extension uses
them; a marker written mid-comment (`# see TODO: …`) is not a finding. A TODO written as
prose (“we still need to …”) carries no marker at all — it is tracked through
`unresolved_item`, not here.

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
| --- | --- | --- |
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
| --- | --- |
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
2026-12-06T19:30Z — `--selftest` → `golden-good=OK golden-bad=OK negative-control=OK`,
`classes_detected=10/10` (it also asserts the metric separation on the golden-bad fixture and the
class-10 mention carriers on the negative-control fixture); `--summary-only` emits ten per-class rows
plus `CODE_TOTAL` **695** and `UNIMPLEMENTED_GATE_DEBT` **569**, with **no** bare `TOTAL`;
`tests/audit/test_zero_findings_sweep.sh` → `pass=43 fail=0` (T23–T33 cover the class-9 fork census,
the class-10 occurrence-vs-mention contract and their paired mutations);
`cm_zero_findings_audit_sweep.sh` → PASS.

Those two metrics are **moving**: they read 1164/585, then 1004/585, then 863/581, then 695/569 across
the same day, because each wave fixes findings or registers/retires gates. Quote them with their
reading time or not at all.

One residual is NOT a moving number but a red gate: `cm_zero_findings_monotone_ratchet.sh` on the live
tree is **FAIL** at this reading — `class='shortcoming' live=6 > ceiling=5` — every other class and both
metrics sit under their ceilings. And `cm_every_finding_closed_or_tracked.sh` FAILs on the PRE-EXISTING
open rows (the checked-in ledger holds 1749 rows against 1264 on a fresh sweep, so most of those rows
are stale) — not caused by, and not fixed by, this document. Regenerating
`docs/findings/zero_findings_ledger.jsonl` is a separate dispositioning pass.
