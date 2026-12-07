# Gate System FAQ

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-06T20:56:39Z |
| Status | active |
| Status summary | Short answers to the questions people actually ask about `scripts/gates/`, each tied to the script or registry that settles it. |
| Authority | The scripts govern. §11.4.227(A), §1.1, §11.4.201, §11.4.69, §11.4.18. |
| Scope | Universal (§11.4.17). |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Contents](#contents)
- [Concepts](#concepts)
  - [What is a "gate", exactly?](#what-is-a-gate-exactly)
  - [How many gates are there, and how many mutation tests?](#how-many-gates-are-there-and-how-many-mutation-tests)
  - [Is a gate the same as a test?](#is-a-gate-the-same-as-a-test)
  - [Why do gates have their own `lib/` directory?](#why-do-gates-have-their-own-lib-directory)
  - [Where do gate implementations live?](#where-do-gate-implementations-live)
- [Running gates](#running-gates)
  - [Is there one command that runs every gate?](#is-there-one-command-that-runs-every-gate)
  - [The propagation suite exits 1 with one non-zero entry. Which one?](#the-propagation-suite-exits-1-with-one-non-zero-entry-which-one)
  - [The suite says "only 6 carrier(s) audited". Is that a failure?](#the-suite-says-only-6-carriers-audited-is-that-a-failure)
  - [How do I see a gate's flags?](#how-do-i-see-a-gates-flags)
  - [Can I run a gate from anywhere?](#can-i-run-a-gate-from-anywhere)
- [Exit codes and SKIP](#exit-codes-and-skip)
  - [What does exit 2 mean?](#what-does-exit-2-mean)
  - [Is SKIP a pass?](#is-skip-a-pass)
  - [A gate exited 2 but printed nothing alarming. Was it green?](#a-gate-exited-2-but-printed-nothing-alarming-was-it-green)
  - [Why do some gates exit 64 and others 2 for the same usage error?](#why-do-some-gates-exit-64-and-others-2-for-the-same-usage-error)
  - [The ledger exits 1 but the gate exits 1 for a different reason. Confusing?](#the-ledger-exits-1-but-the-gate-exits-1-for-a-different-reason-confusing)
- [The ledger and the ratchet](#the-ledger-and-the-ratchet)
  - [What is the ledger actually measuring?](#what-is-the-ledger-actually-measuring)
  - [`gate_ledger_baseline.txt` contains `0`. Is that unset?](#gate_ledger_baselinetxt-contains-0-is-that-unset)
  - [Why was a file I wrote ignored as "untracked"?](#why-was-a-file-i-wrote-ignored-as-untracked)
  - [My file is tracked and has the token. Why still UNIMPLEMENTED?](#my-file-is-tracked-and-has-the-token-why-still-unimplemented)
  - [What happens if I delete a gate name from the corpus to lower the count?](#what-happens-if-i-delete-a-gate-name-from-the-corpus-to-lower-the-count)
  - [Can I raise the baseline?](#can-i-raise-the-baseline)
  - [What are the four non-gate entries?](#what-are-the-four-non-gate-entries)
  - [How do I see that list myself?](#how-do-i-see-that-list-myself)
- [Mutation tests](#mutation-tests)
  - [What makes a mutation pair valid?](#what-makes-a-mutation-pair-valid)
  - [What does "the mutation must change behaviour" mean?](#what-does-the-mutation-must-change-behaviour-mean)
  - [Do mutation tests edit the real tree?](#do-mutation-tests-edit-the-real-tree)
  - [Can I see the mutation harness's interface?](#can-i-see-the-mutation-harnesss-interface)
  - [What is the canonical mutation for a landed fix?](#what-is-the-canonical-mutation-for-a-landed-fix)
- [The propagation family](#the-propagation-family)
  - [Why are there 115 near-identical scripts?](#why-are-there-115-near-identical-scripts)
  - [Can I edit `cm_covenant_114_162_propagation.sh` directly?](#can-i-edit-cm_covenant_114_162_propagationsh-directly)
  - [What does POINTER-INHERITANCE-SKIP mean?](#what-does-pointer-inheritance-skip-mean)
  - [DIVERGENT appeared on three files. What is compared to what?](#divergent-appeared-on-three-files-what-is-compared-to-what)
  - [The same anchor appears twice in one file. Is that DUPLICATED?](#the-same-anchor-appears-twice-in-one-file-is-that-duplicated)
- [Adding and changing gates](#adding-and-changing-gates)
  - [Do I need to register my gate anywhere besides the file?](#do-i-need-to-register-my-gate-anywhere-besides-the-file)
  - [Must my gate read environment variables in a special way?](#must-my-gate-read-environment-variables-in-a-special-way)
  - [Every gate has a `docs/scripts/cm_*.md`? I only see four.](#every-gate-has-a-docsscriptscm_md-i-only-see-four)
  - [Should my gate also print a `VERDICT:` line?](#should-my-gate-also-print-a-verdict-line)
- [What the system does *not* do](#what-the-system-does-not-do)
  - [Does a green gate mean the artifact is correct?](#does-a-green-gate-mean-the-artifact-is-correct)
  - [Does the system enforce that every gate has a mutation test?](#does-the-system-enforce-that-every-gate-has-a-mutation-test)
  - [Does a first-run STALE verdict on a fresh checkout prove the docs are stale?](#does-a-first-run-stale-verdict-on-a-fresh-checkout-prove-the-docs-are-stale)
  - [Does the ledger tell me whether a gate's *check* is any good?](#does-the-ledger-tell-me-whether-a-gates-check-is-any-good)
  - [Does the ledger follow a child process?](#does-the-ledger-follow-a-child-process)
  - [Will the ledger notice a gate that exists but never runs?](#will-the-ledger-notice-a-gate-that-exists-but-never-runs)
  - [Is the mutation-score threshold enforced?](#is-the-mutation-score-threshold-enforced)


Related: [gate system manual](../manuals/gate_system_manual.md) · [gate system guide](../guides/gate_system_guide.md)

## Contents

- [Concepts](#concepts)
- [Running gates](#running-gates)
- [Exit codes and SKIP](#exit-codes-and-skip)
- [The ledger and the ratchet](#the-ledger-and-the-ratchet)
- [Mutation tests](#mutation-tests)
- [The propagation family](#the-propagation-family)
- [Adding and changing gates](#adding-and-changing-gates)
- [What the system does *not* do](#what-the-system-does-not-do)

## Concepts

### What is a "gate", exactly?

An executable script that fails when a condition is false, prints its answer, and names itself with
a `CM-…` token. 249 of them at the 2026-12-06T19:27Z snapshot (derive the live count — the fleet grows
every wave). See
[manual §1](../manuals/gate_system_manual.md#1-what-a-gate-is).

### How many gates are there, and how many mutation tests?

Measured 2026-12-06T19:27Z: **522** `*.sh` files in `scripts/gates/`, of which **255** are
`*_mutation_test.sh` siblings and **249** are gates (three more mutation tests live under `tests/gates/`,
so the mutation-test total is **258**). Done with:

```bash
ls scripts/gates/*.sh | wc -l                                    # 522
ls scripts/gates/*_mutation_test.sh | wc -l                      # 255
ls scripts/gates/*_selftest.sh | wc -l                           # 2
bash scripts/badges/compute_badges.sh --facts | grep -E '^(GATES|MUTATION_TESTS)='   # GATES=249 MUTATION_TESTS=258
```

So 249 gates and 258 mutation tests — and the three numbers (522 files, 255 siblings, 249 gates) do
**not** balance, because the directory also holds helpers, the suite runner, engine libraries and two
`*_selftest.sh` scripts that are neither. **Do not subtract the file counts.** A bare subtraction, or a
bare same-name pairing scan, overstates the gap and names the wrong files. The badge definition is: a
gate is a `cm_*.sh` with no `_mutation_test.sh` / `_selftest.sh` suffix, and it is PAIRED when a sibling
mutation test, an outside `_selftest.sh`, or a `tests/gates/` mutation test exists (`GATES_PAIRED`).
Read the lines. What can be said safely: **nothing mechanically enforces pairing**, so the real
gap is whatever a named-by-name review says it is.

### Is a gate the same as a test?

No. A test asserts behaviour of code; a gate asserts a property of the **tree** — that documents
are exported, that a name has an implementation, that anchors match. The overlap is the paired
mutation test, which is a test whose subject is a gate.

### Why do gates have their own `lib/` directory?

Because many gates run the same shape of check and copies drift. The propagation family is the
extreme case: 115 wrappers, one engine, one mutation engine, one data pack (§11.4.251).

### Where do gate implementations live?

Mostly `scripts/gates/`, but **not only** there. The ledger scans `scripts/` recursively because
real gate sites also live in `scripts/hooks/`, `scripts/multitrack/`,
`scripts/doc_integrity/wire/`, `scripts/helix_code/` and `scripts/`. `CM-CODEGRAPH-SAFE-INDEX-PATH`
has no wrapper here at all — `scripts/codegraph/codegraph_guard.sh` implements it.

## Running gates

### Is there one command that runs every gate?

**No.** There is no `run_all_gates.sh` and no CI workflow at the repository root invoking
`scripts/gates/`. What exists:

- `covenant_propagation_suite.sh gates` — the whole 110-member propagation family plus three
  self-entries, in one run.
- `covenant_propagation_suite.sh mutations` — every family mutation test.
- Everything else: run individually, or from whatever harness your project has.

If you want an aggregate, you write it. Do not report a number you did not assemble.

### The propagation suite exits 1 with one non-zero entry. Which one?

Filter the output rather than reading 113 lines:

```bash
CONSUMER_ROOT=$PWD bash scripts/gates/covenant_propagation_suite.sh gates --root "$PWD" \
  | grep -E '^CM-[A-Z0-9-]+ +[1-9]'
```

Measured on this tree 2026-12-04, the answer was
`CM-COVENANT-114-176-PROPAGATION 1 … 3 DIVERGENT`.

### The suite says "only 6 carrier(s) audited". Is that a failure?

No — it is the honest scope of the claim. On a non-recursive clone most governance carriers live
inside uninitialised submodules and are not audited. A green suite over six carriers is not a green
suite over a fully populated checkout, and the suite says so itself (§11.4.6: the count is part of
the claim). Initialise the submodules if you need the wider surface.

### How do I see a gate's flags?

```bash
bash scripts/gates/cm_docs_composite_sync.sh --help
```

It prints a slice of the file's own header and exits `0`. Be aware of one wart: on the **generated
propagation wrappers**, `--help` prints `sed -n '1,60p'` of the whole file, and the doc block is
shorter than 60 lines, so about thirteen lines of executable source follow the documentation,
starting with `!/usr/bin/env bash`. The parser is the authority in every case.

### Can I run a gate from anywhere?

Some gates take `--root DIR`, some resolve the root from their own location, some resolve it from
`$PWD`. `cm_gate_ledger_ratchet.sh` defaults to two directories above itself. When a gate misreads
your tree, pass `--root` explicitly; when it has no `--root`, `cd` to the repository root first.

## Exit codes and SKIP

### What does exit 2 mean?

Three different things, and you must read the message: `SKIP` / `UNVERIFIED` / `BLIND`, or a usage
error. **245 of 249** gates contain `exit 2`; **43** contain `exit 64` (2026-12-06T19:27Z snapshot —
re-derive, the fleet grows). See
[manual §4](../manuals/gate_system_manual.md#4-the-exit-code-contract).

### Is SKIP a pass?

**No.** Not ever. `SKIP` means the instrument could not decide, and the gate is required to say so
in those words (`SKIPPED (exit 2, UNVERIFIED — NOT a PASS)`). A consumer that folds `2` into green
has converted a gate into decoration.

### A gate exited 2 but printed nothing alarming. Was it green?

Check the wording. `BLIND` is a defect in the instrument and must be fixed before any result from
that gate is trusted. `SKIPPED … NOT a PASS` is an honest non-answer. `unknown argument` is you
calling it wrong. None of the three is green.

### Why do some gates exit 64 and others 2 for the same usage error?

History. `64` is `EX_USAGE` and 19 gates adopted it; the rest use `2`. This manual states the split
rather than pretending there is one convention. Match your neighbours when you add a gate.

### The ledger exits 1 but the gate exits 1 for a different reason. Confusing?

They are different tools. `gate_ledger.sh` uses `0` ok / `1` ratchet-or-vanished-name failure / `2`
BLIND-or-usage. A gate uses `0` / `1` / `2`. Never infer one from the other.

## The ledger and the ratchet

### What is the ledger actually measuring?

The **seam**, not the prose: does an executable `.sh` gate site naming this token exist, or is the
debt registered against a tracked item. §11.4.227(A): an anchor's done state is its seam landing,
not its text landing.

### `gate_ledger_baseline.txt` contains `0`. Is that unset?

No — `0` is the strongest possible value. The unimplemented count is zero, so it cannot legally
grow at all: the next named gate without an implementation or a deferral fails the build.

### Why was a file I wrote ignored as "untracked"?

Because it is not in the git index. An untracked working-tree file is not an implementation site: a
fresh clone does not contain it, so counting it is a *phantom ratchet advance*. Measured defect
behind the rule: two never-committed files minted one IMPLEMENTED row and moved the count from 419
to 418 while a clone measured 419.

`git add` the file. Note "tracked" means **index**-tracked: a tracked-but-modified file still
counts (dropping it would be a false-positive refusal).

### My file is tracked and has the token. Why still UNIMPLEMENTED?

Four ways, in order of likelihood:

1. The token is in a comment or a `.md`, not in executable text.
2. The file is not `*.sh`.
3. The file is a `*_mutation_test.sh` — excluded by design; it is the harness, not the gate.
4. The token is a strict prefix of a longer token and the boundary anchor rejects the match (e.g.
   `CM-COVENANT-114-176` will not match inside `CM-COVENANT-114-176-PROPAGATION`).

### What happens if I delete a gate name from the corpus to lower the count?

The build fails: `LEDGER-FAIL: gate … vanished from the corpus with no removal citation`. To repeal
a gate legitimately, add a row to `gate_ledger_removals.tsv` with the citation.

### Can I raise the baseline?

Technically yes, with an explicit reviewable commit — and that is exactly why the rule says
"monotone-decreasing". Raising it is a decision someone signs their name to, never a silent bump to
make room for new debt.

### What are the four non-gate entries?

`gates/lib/covenant_propagation_engine.sh`, `gates/lib/covenant_propagation_mutation_engine.sh`,
`gates/lib/pointer_carrier.sh`, `gates/covenant_propagation_wrappers_generate.sh`. They mention
tokens; they do not implement gates. They are *registered, not retired* — still live, still
reviewed.

### How do I see that list myself?

```bash
bash scripts/gates/gate_ledger.sh nongate-entries
```

To use your own registry, point `GATE_LEDGER_NONGATE_FILE` at a file of path-suffixes. An override
that cannot be read is a refusal, never a silently empty registry.

## Mutation tests

### What makes a mutation pair valid?

Five things: baseline PASS, the same named assertion flips to FAIL, the named stable assertions do
not move, restoring returns it to PASS, and the tracked file is byte-identical before and after.
A one-way flip is not a pair.

### What does "the mutation must change behaviour" mean?

A mutation that only deletes the literal strings the gate greps for is a refused tautology: it
proves the gate can read its own source, not that it catches the defect. The harness runs a parse
check so a "flip" can never be a syntax error.

### Do mutation tests edit the real tree?

No. They copy out, mutate the copy, run, restore, and checksum both sides. The tracked file is
never edited (§11.4.84).

### Can I see the mutation harness's interface?

```bash
sed -n '1,40p' scripts/gates/lib/gate_mutation_harness.sh
```

It is a POSIX `sh` library. Read the header: it states the five requirements, the behavioural rule
and the tautology refusal.

### What is the canonical mutation for a landed fix?

The fix commit's **revert** (§11.4.115(F)). An author-invented mutation set is necessary but never
sufficient — a reviewer-authored mutation that survives means the guard is unvalidated
instrumentation.

## The propagation family

### Why are there 115 near-identical scripts?

Because each must exist as a real `.sh` file for the ledger's structural instrument to see a gate
site. The logic is not duplicated: one engine, one mutation engine, one data pack. Only the name
differs, and the files are **generated**.

### Can I edit `cm_covenant_114_162_propagation.sh` directly?

No. It is generated by `covenant_propagation_wrappers_generate.sh` from
`covenant_propagation_anchors.tsv`. Edit the engine or the data pack; `--check` will tell you
whether the set is consistent.

### What does POINTER-INHERITANCE-SKIP mean?

That carrier inherits by a §11.4.35 pointer (engine rules live in the submodule) and therefore
legitimately carries zero blocks for this anchor. It is an honest zero, reported as a SKIP, and is
never `MISSING` — a check that refuses a correct consumer is itself the defect (§11.4.201(1)).

### DIVERGENT appeared on three files. What is compared to what?

`AGENTS.md` is the reference; every other carrier holding that block must be **byte identical** to
it (§11.4.157 lockstep). DIVERGENT means the block exists in both but differs. Reproduce it with:

```bash
CONSUMER_ROOT=$PWD bash scripts/gates/cm_covenant_114_176_propagation.sh --root "$PWD" | grep -i divergent
```

### The same anchor appears twice in one file. Is that DUPLICATED?

Yes. `cm_covenant_114_<N>_propagation.sh` counts **block starts** — line-anchored structural
headings — never bare literals. Two block starts is DUPLICATED; a mid-body mention of the anchor
number is a carrier and is invisible to the count by design.

## Adding and changing gates

### Do I need to register my gate anywhere besides the file?

Only if the corpus names it. A gate whose `CM-…` token appears in the governance corpus will be
looked up by the ledger, and a token with neither an implementation site nor a deferral is
`UNIMPLEMENTED`. If you have the `.sh` file with the `GATE=` assignment, tracked, you are done.

### Must my gate read environment variables in a special way?

The verdict must not be flippable by an ambient variable. Either use
`cm_gate_env_set` from `scripts/lib/gate_env_override.sh` (honoured only under
`HELIX_TEST_MODE=1`, a temp-root path, or a trusted production path), or allowlist the variable in
`config/gate_env_allowlist.tsv` with a kind from the closed set and a justification. Enforced by
`cm_gate_env_reads_allowlisted.sh`, which needles its own census first (a blind needle is exit 2,
never PASS).

### Every gate has a `docs/scripts/cm_*.md`? I only see four.

Correct, and it is a real gap: **4** companion docs for **224** gates at this revision
(`cm_covenant_12_9_propagation.md`, `cm_docs_composite_sync.md`, `cm_gitlink_on_remote.md`,
`cm_storage_floor_and_scratch_budget.md`). §11.4.18 asks for one per script. Most gates are
documented only by their own header — which is why the header is the authority.

### Should my gate also print a `VERDICT:` line?

Not required, but the better gates do (`cm_gate_env_reads_allowlisted.sh` prints
`VERDICT: PASS …`, the codegraph tools print `VERDICT PASS|FAIL`). A machine-readable verdict line
means a consumer parses the verdict instead of guessing from the exit code, which matters wherever
`2` is ambiguous.

## What the system does *not* do

### Does a green gate mean the artifact is correct?

No. Each gate proves exactly one property. `CM-DOCS-COMPOSITE-SYNC` passing means the siblings are
no older than the source — not that the documents are right. `CM-GATE-LEDGER-RATCHET` passing means
every named gate has an implementation or a deferral — not that those gates work. Each header states
its own boundary.

### Does the system enforce that every gate has a mutation test?

Not mechanically. There is no gate that counts gates-without-pairs. It is a review obligation and a
§1.1 requirement, and the measured state is 224 gates / 212 mutation tests.

### Does a first-run STALE verdict on a fresh checkout prove the docs are stale?

Not necessarily. `cm_docs_composite_sync.sh` compares with bash `-ot`, which is
**nanosecond**-precision. A fresh `git checkout` or worktree writes a `.md` and its `.html`
milliseconds apart in checkout order. Measured 2026-12-04 on this worktree: `docs/Issues.html` was
6,000,019 ns older than `docs/Issues.md`, and the gate reported four `STALE` violations on content
nobody had edited. If the delta is sub-second and the tree is quiescent, regenerate the exports and
re-run before concluding anything.

### Does the ledger tell me whether a gate's *check* is any good?

No. It tells you a **site exists**. Whether the check catches its defect is the question the paired
mutation test answers, and whether the mutation was worth writing is a review question
(§11.4.194(6)(d)).

### Does the ledger follow a child process?

No. It is a static, text-level census over `*.sh` under the implementation tree, plus a git
tracked-ness filter. A gate reached only through a wrapper that the census never sees, or a gate
generated at build time into a gitignored path, will read `UNIMPLEMENTED` — the second case is an
explicit §11.4.66 operator decision (commit the generated wrappers, or register their deferral),
never a silent loosening of the filter.

### Will the ledger notice a gate that exists but never runs?

No. Nothing here proves execution. A gate that no harness invokes is registered-and-never-executed,
which is the failure mode the freshness/standing-pressure anchors describe elsewhere — not
something this directory detects.

### Is the mutation-score threshold enforced?

Not yet, by design. `mutation_score_threshold.txt` reads `OPERATOR_DECISION_PENDING`, so
`CM-MUTATION-SCORE-ON-DIFF` reports SKIP with reason `operator_decision_pending` and exits `0`.
Inventing a percentage would be the unvalidated gating metric §11.4.201(8) forbids; refusing
against an un-chosen threshold would be a false-positive refusal (§11.4.201(1)). It reports and
waits for the operator decision recorded in
`docs/requests/OPERATOR_DECISION_mutation_score_on_diff.md`.
