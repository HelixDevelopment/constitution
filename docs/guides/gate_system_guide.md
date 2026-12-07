# Gate System Guide — task by task

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-06T20:56:39Z |
| Status | active |
| Status summary | The jobs people actually do with `scripts/gates/`: run one gate, read a failure, add a gate, pair it with a mutation, register a deferral, unblock a red ratchet. |
| Authority | The scripts govern; this guide is organised by task. Read [the manual](../manuals/gate_system_manual.md) once for the model, then work from here. |
| Scope | Universal (§11.4.17). |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Contents](#contents)
- [Task 1 — Run a single gate and read its answer](#task-1-run-a-single-gate-and-read-its-answer)
- [Task 2 — A gate is failing and I do not know why](#task-2-a-gate-is-failing-and-i-do-not-know-why)
- [Task 3 — Add a new gate](#task-3-add-a-new-gate)
  - [Step 1 — decide whether the gate is really new](#step-1-decide-whether-the-gate-is-really-new)
  - [Step 2 — write `cm_<name>.sh`](#step-2-write-cm_namesh)
  - [Step 3 — pair it with a mutation test](#step-3-pair-it-with-a-mutation-test)
  - [Step 4 — write the §11.4.18 companion doc](#step-4-write-the-11418-companion-doc)
  - [Step 5 — check the ledger](#step-5-check-the-ledger)
- [Task 4 — Pair the new gate with a mutation test](#task-4-pair-the-new-gate-with-a-mutation-test)
  - [Option A — use the shared harness (preferred)](#option-a-use-the-shared-harness-preferred)
  - [Option B — a fixture-based test](#option-b-a-fixture-based-test)
  - [The mutation must be behavioural](#the-mutation-must-be-behavioural)
  - [Do not mutate the tracked tree](#do-not-mutate-the-tracked-tree)
- [Task 5 — The ledger says my gate name is UNIMPLEMENTED](#task-5-the-ledger-says-my-gate-name-is-unimplemented)
- [Task 6 — Register a deferral instead of landing the gate today](#task-6-register-a-deferral-instead-of-landing-the-gate-today)
- [Task 7 — The ratchet is red because a name vanished](#task-7-the-ratchet-is-red-because-a-name-vanished)
- [Task 8 — Run the whole anchor-propagation family](#task-8-run-the-whole-anchor-propagation-family)
- [Task 9 — A propagation gate reports DIVERGENT](#task-9-a-propagation-gate-reports-divergent)
- [Task 10 — Add an anchor to the propagation family](#task-10-add-an-anchor-to-the-propagation-family)
- [Task 11 — My gate reads an environment variable](#task-11-my-gate-reads-an-environment-variable)
- [Task 12 — A gate reports SKIP / exit 2 and I need to know if that is fine](#task-12-a-gate-reports-skip-exit-2-and-i-need-to-know-if-that-is-fine)
- [Task 13 — Read a batch suite's output without being fooled](#task-13-read-a-batch-suites-output-without-being-fooled)


Related: [gate system manual](../manuals/gate_system_manual.md) · [gate system FAQ](../faq/gate_system_faq.md)

## Contents

- [Task 1 — Run a single gate and read its answer](#task-1--run-a-single-gate-and-read-its-answer)
- [Task 2 — A gate is failing and I do not know why](#task-2--a-gate-is-failing-and-i-do-not-know-why)
- [Task 3 — Add a new gate](#task-3--add-a-new-gate)
- [Task 4 — Pair the new gate with a mutation test](#task-4--pair-the-new-gate-with-a-mutation-test)
- [Task 5 — The ledger says my gate name is UNIMPLEMENTED](#task-5--the-ledger-says-my-gate-name-is-unimplemented)
- [Task 6 — Register a deferral instead of landing the gate today](#task-6--register-a-deferral-instead-of-landing-the-gate-today)
- [Task 7 — The ratchet is red because a name vanished](#task-7--the-ratchet-is-red-because-a-name-vanished)
- [Task 8 — Run the whole anchor-propagation family](#task-8--run-the-whole-anchor-propagation-family)
- [Task 9 — A propagation gate reports DIVERGENT](#task-9--a-propagation-gate-reports-divergent)
- [Task 10 — Add an anchor to the propagation family](#task-10--add-an-anchor-to-the-propagation-family)
- [Task 11 — My gate reads an environment variable](#task-11--my-gate-reads-an-environment-variable)
- [Task 12 — A gate reports SKIP / exit 2 and I need to know if that is fine](#task-12--a-gate-reports-skip--exit-2-and-i-need-to-know-if-that-is-fine)
- [Task 13 — Read a batch suite's output without being fooled](#task-13--read-a-batch-suites-output-without-being-fooled)

---

## Task 1 — Run a single gate and read its answer

1. Read the gate's own header — it is the authority for flags, inputs and exit codes.

   ```bash
   bash scripts/gates/cm_docs_composite_sync.sh --help
   ```

2. Run it from the repository root.

   ```bash
   bash scripts/gates/cm_docs_composite_sync.sh
   ```

3. Read the **verdict line**, not just the exit code.

   ```
   ✅ CM-DOCS-COMPOSITE-SYNC: PASS — 9 check(s), every §11.4.60 class instance has .html + .pdf siblings no older than its .md (root=/path)…
   ```
   ```
   ❌ CM-DOCS-COMPOSITE-SYNC: FAIL — 4 composite-sync violation(s) across 9 check(s) (plus 0 WARN(s)). §11.4.60 requires each class instance's .html and .pdf to be no older than its .md (regenerate: scripts/testing/export_docs_formats.sh).
   ```
   ```
   ⚠ CM-DOCS-COMPOSITE-SYNC: SKIPPED (exit 2, UNVERIFIED — NOT a PASS) — the formats-export switch is OFF (source: …).
   ```

**Verify it worked:** `echo $?` gives `0`, `1` or `2` and the printed verdict agrees with it. If
they disagree, the gate is defective — report it; do not trust either half.

Gate names you will reach for most often:

| Need | Gate |
| --- | --- |
| Is every named `CM-*` gate implemented or deferred? | `cm_gate_ledger_ratchet.sh` |
| Are the tracked documents' exports in step? | `cm_docs_composite_sync.sh` |
| Does any gate read an unlisted env var? | `cm_gate_env_reads_allowlisted.sh` |
| Is every anchor block present exactly once and identical? | `cm_covenant_114_<N>_propagation.sh` |

---

## Task 2 — A gate is failing and I do not know why

Work in this order. Do not skip to step 4.

1. **Read the FAIL line in full.** It names the offending path and, in almost every gate, the
   remedy command. If the remedy exists in the tree, the fix is usually running it.
2. **Re-run with the gate's own verbosity flag** (usually `--quiet` off, or no flag). FAIL lines
   always print; `--quiet` only hides per-item PASS lines.
3. **Check that the failure is about the tree and not about your checkout.**

   ```bash
   git status --porcelain -- docs/        # is the tree mid-edit?
   stat -c '%n %y' docs/Issues.md docs/Issues.html
   ```

   This matters more than it sounds: `cm_docs_composite_sync.sh` compares mtimes at
   **nanosecond** resolution, and a fresh `git checkout` or worktree writes a `.md` and its
   `.html` milliseconds apart. Measured 2026-12-04 on a clean worktree:
   `docs/Issues.html` was 6,000,019 ns **older** than `docs/Issues.md` and the gate reported four
   `STALE` violations on content nobody had edited. If the delta is sub-second and the tree is
   not mid-edit, regenerate the exports and re-run before concluding anything.

   ```bash
   bash scripts/testing/export_docs_formats.sh    # only if this script exists in your tree
   ```

4. **Prove the gate can still detect the defect it claims.** Run its paired mutation test. If the
   pair is VALID, the gate is trustworthy and the failure is real. If the pair is broken, the gate
   is unvalidated instrumentation and its FAIL proves nothing.

   ```bash
   bash scripts/gates/cm_docs_composite_sync_mutation_test.sh
   # expect: META: PASS — … load-bearing …
   ```

5. **Only then** fix the tree.

**Verify:** the gate prints its `✅ … PASS —` line and `$?` is `0`, and the mutation test still
passes afterwards (a fix that breaks the pair is not a fix).

---

## Task 3 — Add a new gate

### Step 1 — decide whether the gate is really new

If the check is "does anchor §11.4.N's block appear in every mirror", it belongs to the
propagation family and you must **not** write a standalone gate. Go to
[Task 10](#task-10--add-an-anchor-to-the-propagation-family).

### Step 2 — write `cm_<name>.sh`

Reproduce this shape (the header is the documentation; §11.4.18):

```bash
#!/usr/bin/env bash
# cm_my_check.sh — CM-MY-CHECK gate (§11.4.N).
#
# ── Purpose ────────────────────────────────────────────────────────────────
# The condition, where it is asserted, and what FAIL means in user terms.
# ── Usage ──────────────────────────────────────────────────────────────────
#   cm_my_check.sh [--root <dir>] [-h]
# ── Inputs ─────────────────────────────────────────────────────────────────
# ── Outputs ────────────────────────────────────────────────────────────────
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND / usage.
# ── Cross-references ───────────────────────────────────────────────────────
#   §11.4.N, cm_my_check_mutation_test.sh
set -u
GATE="CM-MY-CHECK"
root=""
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || { echo "$GATE: --root needs a value" >&2; exit 2; }; root="$2"; shift 2 ;;
    -h|--help) sed -n '2,24p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "$GATE: unknown argument: $1" >&2; exit 2 ;;
  esac
done
[ -n "$root" ] || root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

# … the check …

echo "✅ $GATE: PASS — <n> checked, <the count, because the count is part of the claim>"
exit 0
```

Rules that are not optional:

- `GATE="CM-MY-CHECK"` must appear **as a literal assignment**. The ledger's instrument looks for
  the token inside an executable `.sh` file; a token that appears only in a comment or a `.md`
  file is a carrier and does not count.
- The file must be **`git add`ed**. An untracked file is not an implementation site (a fresh clone
  would not have it) and the ledger will drop it, so your gate will read `UNIMPLEMENTED` on any
  other machine.
- Do **not** end with `exit 0` unconditionally or `|| true`. Failure masking is what
  `CM-CODEGRAPH-SAFE-INDEX-PATH` exists to stop, and it is a review finding everywhere.
- Print the count on PASS. "PASS" over zero checks and PASS over nine checks must not look alike
  (§11.4.201(6)).

### Step 3 — pair it with a mutation test

See [Task 4](#task-4--pair-the-new-gate-with-a-mutation-test). A gate landed without one is
unvalidated instrumentation; §1.1 forbids shipping it.

### Step 4 — write the §11.4.18 companion doc

`docs/scripts/cm_my_check.md` — and it is the fleet's norm, not an exception. Measured 2026-12-06T19:27Z: 249
scripts match `scripts/gates/cm_*.sh` once their 255 `*_mutation_test.sh` and 2 `*_selftest.sh` companions are
excluded, and **all 249 already carry a `docs/scripts/<same-name>.md`**. `ls docs/scripts/cm_*.md` returns
497 — one doc per gate, one per mutation test, and a few for multi-part gates. A new gate landed without
its companion re-opens the gap, so this is a standing obligation, not a one-off cleanup.
Re-measure before quoting (`bash scripts/badges/compute_badges.sh --facts | grep '^GATES='` and
`ls docs/scripts/cm_*.md | wc -l`): the fleet grows, and a count in prose rots the moment it is written.
(The 2026-12-04 note in this spot said 4 documented gates out of 224, and a later one said 232 of 234;
both were already wrong when they were written.)

### Step 5 — check the ledger

```bash
bash scripts/gates/cm_gate_ledger_ratchet.sh --quiet
```

**Verify:** the last two lines read

```
LEDGER: unimplemented=<n> baseline=<b> fails=0
✅ CM-GATE-LEDGER-RATCHET: PASS — every named CM-* gate is implemented-or-deferred …
```

`fails=0` is the pass condition. `unimplemented` may be less than `baseline` (that is the
intended direction) but never more.

---

## Task 4 — Pair the new gate with a mutation test

A mutation test must show five things, and a one-directional flip is not a pair:

| # | Show |
| --- | --- |
| 0 | the named assertion PASSes before the mutation |
| 1 | that **same named** assertion flips to FAIL |
| 1b | the named **stable** assertions do not move (the mutation is surgical) |
| 2 | the named assertion returns to PASS when restored |
| 3 | the tracked file is byte-identical before and after |

### Option A — use the shared harness (preferred)

`scripts/gates/lib/gate_mutation_harness.sh` implements copy-out / mutate / run / read the named
verdict / restore / checksum once, so five mutation tests do not become five drifting copies
(§11.4.251). Source it and drive it; it is `sh`, not bash.

### Option B — a fixture-based test

Build throwaway fixture trees under `mktemp -d` and assert per case, with a golden-TRUE
(compliant tree → PASS) and at least one golden-FALSE (a shape that must **not** FAIL). Verified
shape from `cm_docs_composite_sync_mutation_test.sh`:

```bash
META PASS: COMPLIANT tree passes (rc=0)
META PASS: M1 backdated docs/Issues.html FAILs (rc=1)
META PASS: M6 siblings with the SAME mtime PASS (not older != strictly newer) (rc=0)
META PASS: S1 switch OFF reports UNVERIFIED (rc 2, not 0) (rc=2)
META: PASS — CM-DOCS-COMPOSITE-SYNC is load-bearing: 5 mutations FAIL the gate, and 3 golden-FALSE/unverified cases are correctly NOT reported as PASS.
```

### The mutation must be behavioural

A mutation that only deletes the literal strings the gate greps for is a **refused tautology**: it
proves the gate can read its own source, not that it can catch the defect. The harness runs a parse
check so a "flip" can never be a syntax error.

### Do not mutate the tracked tree

Copy out, mutate the copy, run, restore, and checksum both sides. The real tree is never edited
(§11.4.84 single-resource-owner).

**Verify:**

```bash
bash scripts/gates/cm_my_check_mutation_test.sh; echo $?
# 0, with a terminal line of the form
#   === MUTATION PAIR VALID ===
# or
#   META: PASS — …
```

---

## Task 5 — The ledger says my gate name is UNIMPLEMENTED

Symptom:

```
LEDGER-FAIL: ratchet violated — unimplemented=3 exceeds checked-in baseline=0 …
```

Run the ledger generator by hand and look at the row for your gate:

```bash
bash scripts/gates/gate_ledger.sh generate scripts scripts/gates/gate_ledger_deferrals.tsv Constitution.md \
  | grep -F 'CM-MY-CHECK'
```

The third field is the evidence — the file the tool found, or `-`.

| Row | Meaning | Fix |
| --- | --- | --- |
| `IMPLEMENTED <path>` | found | nothing to do |
| `DEFERRED <item>` | registered | nothing to do |
| `UNIMPLEMENTED -` | neither | land the gate, or register a deferral (Task 6) |

If you believe the gate **is** implemented, check the four ways the instrument can legitimately
miss it:

1. **The token is only in a comment or in prose.** It must be in executable text — the `GATE=`
   assignment or an echoed string.
2. **The file is untracked.** `git status --porcelain -- scripts/` — if your file shows `??`, the
   ledger deliberately ignores it. `git add` it.
3. **The file is not `*.sh`.** The instrument only scans `*.sh`.
4. **The file is a `*_mutation_test.sh`.** That sibling is excluded by design: it is the harness,
   not the gate.

**Verify:** re-run `cm_gate_ledger_ratchet.sh --quiet` and see `unimplemented` fall by one.

---

## Task 6 — Register a deferral instead of landing the gate today

A deferral is a promise with a tracker id attached. It is legal and it is visible. It is not a way
to make a red gate green silently, because the count it protects is monotone-decreasing and every
row names a tracked item.

1. Pick the tracked item that owns the work (§11.4.197 — a started requirement may never sit
   un-wired in the backlog).
2. Append one row to `scripts/gates/gate_ledger_deferrals.tsv`:

   ```
   <GATE-TOKEN>	<tracked-item-id>	<optional note>
   ```

   TAB-separated. Field 1 is the exact gate token, field 2 the item id.
3. Re-run the ledger.

**Verify:**

```bash
bash scripts/gates/gate_ledger.sh generate scripts scripts/gates/gate_ledger_deferrals.tsv Constitution.md \
  | grep -F '<GATE-TOKEN>'
# → <GATE-TOKEN>	DEFERRED	<tracked-item-id>
bash scripts/gates/cm_gate_ledger_ratchet.sh --quiet   # fails=0
```

Two ways out of the debt, both visible: land the gate (row becomes IMPLEMENTED), or close the
item and delete the row (the name must then also be a legal retirement — see Task 7 if the corpus
still mentions it).

---

## Task 7 — The ratchet is red because a name vanished

Symptom:

```
LEDGER-FAIL: gate CM-OLD-THING vanished from the corpus with no removal citation in …/gate_ledger_removals.tsv
```

The check exists because deleting a name is the cheapest way to lower an unimplemented count.

Two legitimate endings:

**A — the gate is still wanted.** Restore the name to the corpus (and the implementation).

**B — the gate was deliberately repealed.** Cite the removal:

1. Add a row to `scripts/gates/gate_ledger_removals.tsv`: `<GATE-TOKEN>\t<removal-citation>`. The
   citation is the visible record of the decision — a §11.4.166-class repeal, an operator decision,
   or the change that superseded it.
2. Remove the name from the corpus.
3. Re-run.

**Verify:** `cm_gate_ledger_ratchet.sh --quiet` → `fails=0`. Also confirm the gate name is gone
from `gate_ledger_prev_names.txt` at the next rotation, or the check will keep comparing against a
name the corpus no longer has — in which case the removal citation is what keeps it green.

---

## Task 8 — Run the whole anchor-propagation family

```bash
CONSUMER_ROOT="$PWD" bash scripts/gates/covenant_propagation_suite.sh gates --root "$PWD"
```

Exit `0` = every entry `0`. Exit `1` = at least one entry non-zero.

**Read the last four lines, not only the exit code** (measured 2026-12-06 on a fully initialised
checkout; on a non-recursive clone the carrier count shrinks and the NOTE below appears):

```text
suite(gates): 117 entries, 117 exit-0, 0 non-zero — over 47 carrier(s)
```

On a **non-recursive clone** the same command prints the honest scope note instead of a wide count:

```text
suite(gates): NOTE — only 6 carrier(s) audited. On a non-recursive clone most
suite(gates):        carriers live inside uninitialised submodules and are NOT audited.
suite(gates):        A GREEN verdict here covers a far smaller surface than a fully
suite(gates):        populated checkout (§11.4.6 — the count is part of the claim).
```

`117 entries` = the 114 data-pack rows + the suite's own three self-entries. The carrier count is the
honest scope of the claim; re-derive it rather than quoting this one.

To run the paired mutations for the whole family:

```bash
bash scripts/gates/covenant_propagation_suite.sh mutations
```

**Verify:** the summary line's arithmetic — `E = N - B` — and that no entry name is printed twice.
If you want that checked mechanically rather than by eye, pipe the output through the verdict-set
checker (Task 13).

---

## Task 9 — A propagation gate reports DIVERGENT

Symptom (real, measured on this tree 2026-12-04):

```
❌ DIVERGENT   CLAUDE.md  — 11.4.176 block differs from AGENTS.md (§11.4.157 lockstep violation)
❌ DIVERGENT   GEMINI.md  — 11.4.176 block differs from AGENTS.md (§11.4.157 lockstep violation)
❌ DIVERGENT   QWEN.md  — 11.4.176 block differs from AGENTS.md (§11.4.157 lockstep violation)
❌ CM-COVENANT-114-176-PROPAGATION: FAIL — anchor-block integrity violated for §11.4.176
```

`AGENTS.md` is the reference the others are compared against. The block text must be **byte
identical** across every carrier that carries it.

1. Diff the block, not the file:

   ```bash
   CONSUMER_ROOT="$PWD" bash scripts/gates/cm_covenant_114_176_propagation.sh --root "$PWD" | grep -i divergent
   ```

2. Read the block in `AGENTS.md` and in each divergent carrier, and find the first differing byte.
   Typical causes: a reformatted table cell, a re-wrapped line, an em dash turned into a hyphen, a
   stale copy from before an amendment.
3. Make the copies identical to the reference — by copying the block, not by re-typing it.
4. Re-run the single gate, then the suite.

**Verify:** `0 DIVERGENT` in that gate's summary, and the suite back to `N exit-0, 0 non-zero`.

Do **not** "fix" this by deleting the block from the divergent carrier. The gate would then report
`MISSING`, which is the same failure with less information.

---

## Task 10 — Add an anchor to the propagation family

Adding a row to the data pack is **not** enough, and it is the mistake people make. The ledger's
instrument requires a real, executable, non-mutation `.sh` gate site naming the gate; a data-pack
row alone is a carrier (§11.4.201(7)(a)).

1. Add the anchor row to `scripts/gates/covenant_propagation_anchors.tsv`.
2. Regenerate the wrappers:

   ```bash
   bash scripts/gates/covenant_propagation_wrappers_generate.sh
   ```

3. Confirm the set is consistent:

   ```bash
   bash scripts/gates/covenant_propagation_wrappers_generate.sh --check
   # PASS — every wrapper matches the data pack
   ```

4. Never hand-edit `cm_covenant_114_<N>_propagation.sh` or its mutation test. They are generated.
   Edit the engine or the data pack (§11.4.77).

**Verify:** the new wrapper file exists, `--check` exits `0`, the new gate appears in
`covenant_propagation_suite.sh gates` output, and `cm_gate_ledger_ratchet.sh --quiet` still reports
`fails=0`.

---

## Task 11 — My gate reads an environment variable

A gate verdict must not be changeable by ambient environment.

1. Run the census:

   ```bash
   bash scripts/gates/cm_gate_env_reads_allowlisted.sh
   # VERDICT: PASS CM-GATE-ENV-READS-ALLOWLISTED: gates=… reads=… guarded=… allowlisted=… uncovered=0 stale=0 needle=ok
   ```

2. If your read shows up as `uncovered`, choose one:

   **Route it through the override helper** — the right answer for anything a test needs to vary:

   ```bash
   . scripts/lib/gate_env_override.sh
   value="$(cm_gate_env_set MY_VAR "default")"
   ```

   The helper honours the variable only under `HELIX_TEST_MODE=1`, a temp-root path, or a trusted
   production path, so a stray exported variable cannot flip a verdict.

   **Or allowlist it** with a kind from the closed set and a justification, in
   `config/gate_env_allowlist.tsv` (columns: gate-glob, VAR, kind, justification).

3. Re-run the census.

**Verify:** `uncovered=0` **and** `needle=ok`. A `needle` that is not `ok` means the census
instrument itself is blind (exit 2), and its report proves nothing either way (§11.4.273).

---

## Task 12 — A gate reports SKIP / exit 2 and I need to know if that is fine

Exit `2` means one of three different things. Read the message.

| The message says | It means | Is that fine? |
| --- | --- | --- |
| `SKIPPED (exit 2, UNVERIFIED — NOT a PASS) — the formats-export switch is OFF` | a policy switch is off; the check would be meaningless | yes, if the switch is intentionally off — but do not report it as PASS |
| `SKIPPED (exit 2, UNVERIFIED) — zero class instances found` | the fleet is empty; an empty fleet and a clean fleet must not look alike | yes, on a genuinely empty tree; a defect on a populated one |
| `BLIND: …` | the instrument could not see | **no** — fix the instrument before trusting any result |
| `unknown argument: …` | usage error | no — you called it wrong |

The rule: **`SKIP` is never `PASS`.** Whatever consumes the gate must not fold `2` into green.

**Verify:** with a populated tree, a gate that reports `BLIND` on your input should report `PASS`
or `FAIL` once the input is fixed. If it does not, the gate is the defect.

---

## Task 13 — Read a batch suite's output without being fooled

A suite can print a failing entry and still exit `0` if its accounting is damaged. That is not a
hypothesis: the checker's own header records reviewer mutants `RX1` and `RX3` producing exactly
that shape.

```bash
out=$(mktemp)
CONSUMER_ROOT="$PWD" bash scripts/gates/covenant_propagation_suite.sh gates --root "$PWD" > "$out"; rc=$?
bash scripts/gates/suite_verdict_set_check.sh --profile covenant-gates --rc "$rc" --file "$out"
```

Exit `0` and one `VERDICT-SET: VALID — …` line is the only acceptable reading. Exit `1` names the
broken rule id (`C-B0`, `C-NZ`, `C-NAMED`, `S-ZN`, …).

**Verify:** the checker's own mutation test proves each rule is load-bearing under
`suite_verdict_set_check_mutation_test.sh`.
