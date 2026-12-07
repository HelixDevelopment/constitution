# v74 / P4 — the 19 silent-debt anchors

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:54:34Z |
| Status | active |

## Table of contents

- [Verdicts in one line](#verdicts-in-one-line)
- [Why the audit was right, and what it could not say](#why-the-audit-was-right-and-what-it-could-not-say)
- [Per-anchor verdicts](#per-anchor-verdicts)
  - [(a) Already covered under another name — 8](#a-already-covered-under-another-name-8)
  - [(b) Implemented by this change — 1](#b-implemented-by-this-change-1)
  - [(c) Genuine deferrals — 10](#c-genuine-deferrals-10)
- [What was deliberately NOT done](#what-was-deliberately-not-done)
- [Findings this pass spotted (§11.4.302 — every spotted issue becomes a tracked item)](#findings-this-pass-spotted-114302-every-spotted-issue-becomes-a-tracked-item)
- [Regenerate rather than trust (§11.4.6, §11.4.274)](#regenerate-rather-than-trust-1146-114274)
- [Verification (captured 2026-12-05)](#verification-captured-2026-12-05)

> Scope: the v74 P2 audit (`P2_anchor_enforcement_gap.md`, class `SILENT-DEBT`)
> measured 19 anchors that declare a rule with **no gate token named, no
> deferral, and no implemented gate citing them**: §11.4.1, .2, .4, .7, .8, .9,
> .11, .13, .14, .15, .25, .29, .32, .38, .39, .72, .79, .80, .83. This document
> decides each one honestly under §11.4.227(A): already covered under another
> name (a), implementable now (b), or a genuine deferral (c). The decisions are
> recorded as DATA in `scripts/gates/anchor_seam_coverage.tsv` and enforced by
> `scripts/gates/cm_anchor_seam_coverage.sh`, so they are machine-checked rather
> than prose (§11.4.274: the mechanical work belongs in a script).

## Verdicts in one line

| verdict | count | anchors |
| --- | --- | --- |
| **a — already covered under another name (mapped, nothing minted)** | **8** | §11.4.1, §11.4.7, §11.4.9, §11.4.15, §11.4.29, §11.4.32, §11.4.79, §11.4.80 |
| **b — implemented by this change** | **1** | §11.4.83 |
| **c — genuine deferral (new, specific reason, own tracked id)** | **10** | §11.4.2, §11.4.4, §11.4.8, §11.4.11, §11.4.13, §11.4.14, §11.4.25, §11.4.38, §11.4.39, §11.4.72 |

Plus **two cross-cutting instruments** landed by the same pass (they are not
per-anchor verdicts but they are what makes the 19 verifiable):

* `scripts/gates/cm_anchor_seam_coverage.sh` + `anchor_seam_coverage.tsv` +
  `cm_anchor_seam_coverage_mutation_test.sh` — the ANCHOR-layer custody gate
  (§11.4.227(A) binds named TOKENS; an anchor naming no token was invisible to it).
* `scripts/gates/cm_qa_evidence_present_nonempty.sh` +
  `cm_qa_evidence_present_nonempty_mutation_test.sh` — the §11.4.83 seam.

## Why the audit was right, and what it could not say

The §11.4.227(A) ledger is a **token** ledger: it joins every `CM-*` token named
in the corpus against an executable gate site and the deferral registry. An anchor
that names **no** token contributes nothing to that join, so a rule with no seam
produces the same ledger output as a rule with one — a §11.4.201(6) false-null at
the custody layer. That is the defect this pass closes: the map is keyed on the
**anchor**, so the join starts from the rule rather than from a name somebody
remembered to type.

A second, related reading matters for honesty: P2's `SILENT-DEBT` class collapses
*"no CM- gate is named"* with *"no enforcement exists"*. Measured here, **8 of the
19 do have enforcement** — just under a non-`CM-` name (a `CONST-NNN` audit, a
Python scope guard, a propagation/swebp sweep) or under another anchor's gate
token. Recording those as (a) mappings is the outcome §11.4.227(A) wants; minting
19 gate names would have been the "words present" bluff the anchor names.

## Per-anchor verdicts

Legend: **(a)** already covered — the seam is cited and resolved, nothing new is
minted; **(b)** implemented by this change; **(c)** deferred — an `OWED-GATE-NNN`
registered in `gate_ledger_deferrals.tsv` **and** documented in
`docs/owed_gate_implementations.md`.

### (a) Already covered under another name — 8

| anchor | cited seam | why it is the same rule |
| --- | --- | --- |
| §11.4.1 | `CM-CONTROL-NEEDLE-REQUIRED` (implemented, `scripts/gates/cm_control_needle_required.sh`) | the anchor forbids a failure produced by the *instrument* rather than the product; the gate refuses a zero read by an instrument that cannot see. The guard-shaped half is `CM-GUARD-ASSERTS-REAL-CONDITION` (§11.4.201(1) forbids a false-positive refusal), already registered as `OWED-GATE-192` |
| §11.4.7 | `CM-GUARD-VERDICT-MACHINE-WRITTEN` (§11.4.115(F), registered `OWED-GATE-192`) | GREEN requires a prior RED on the **pre-fix** artifact with a **different** fingerprint, on the same target read at run time, with the same iterations — exactly this anchor's four same-conditions (target / build / cycle position / load) |
| §11.4.9 | `CM-AF-LIVE-ADB-FIRST-COMMIT-MARKER` (§11.4.51, registered `OWED-GATE-192`) | the footer that gate enforces (`REQUIRES_REBUILD:` / `LIVE_ADB_VALIDATED:`) is precisely the record this anchor requires be written when a fix cannot wait for the batch |
| §11.4.15 | `CM-DOCS-COMPOSITE-SYNC` (implemented, `scripts/gates/cm_docs_composite_sync.sh`) + the workable-items engine | the engine's `ParseItem` requires a `**Status:**` line and `normalizeStatus` maps onto the closed set (it refuses an out-of-set value at the write seam); the three-format sync clause is the implemented composite gate |
| §11.4.29 | `scripts/lib/constitution_rule_audits.sh` (`CONST-052`, run by `scripts/verify-all-constitution-rules.sh`) | `CONST-052` is this anchor's directory/submodule naming rule, applied recursively; its stated boundary is directories only, and the file-name face is review-checked because **2693 of 12889 tracked basenames** are non-snake for language-mandated or conventional reasons — a naive file gate would be a false-positive machine (§11.4.201(1)) |
| §11.4.32 | `scripts/verify-all-constitution-rules.sh` (+ `tests/constitution/test_verify_all_constitution_rules.sh` and `…_mutation.sh`) | the sweep **is** the anchor's contract, including its own anti-bluff meta-test, exactly as the anchor demands |
| §11.4.79 | `scripts/codegraph/codegraph_scope_guard.py` | the guard implements the operative invariant (`own_org_empty`: own-org roots must be non-empty; `third_party_files`: third-party roots must enumerate zero files) plus stale-render detection and a control needle |
| §11.4.80 | `CM-CODEGRAPH-SINGLE-WRITER` (implemented) + `CM-CODEGRAPH-MCP-HEALTH` (implemented) + the three shipped deliverables | clauses 4–8 are the two implemented gates; deliverables 1–3 exist as `scripts/codegraph_update.sh`, `scripts/codegraph_update_and_resync.sh` and `docs/codegraph/Status.md` + `Status_Summary.md` with `.html`/`.pdf` siblings |

**One residual face inside an (a) row, stated rather than hidden.** §11.4.80's
weekly-cadence assertion is **not** gated, and measured 2026-12-05 the last
recorded codegraph event in `docs/codegraph/Status.md` is **2026-11-20** — 15 days
before this measurement, past the anchor's own ">2 weeks" release-blocker line. A
cadence gate would therefore land **RED**, which is not a landable gate; the
staleness itself is reported as a finding below rather than converted into a
deferral that would hide it.

### (b) Implemented by this change — 1

| anchor | what landed |
| --- | --- |
| §11.4.83 | `scripts/gates/cm_qa_evidence_present_nonempty.sh` (+ `_mutation_test.sh`, 10 cases): the tree exists; every run directory is non-empty; no run directory is **hollow** (all files zero bytes); run-ids are whitespace-free; enumerator control-needled; BLIND on a zero scan; `--allow-absent` is SKIP (exit 3), never PASS. Live verdict: `run_dirs=102 files=7085 bytes=52531374 zero_byte_companions=38 fail=0 verdict=PASS` |

The naive form of QE-4 ("every evidence file non-zero") was **rejected after
measurement**: it produced 38 hits on the live tree and every one was a
*meaningful* zero (an empty `excluded.jsonl`, an empty `*.findings.txt`, an empty
diff). Landing it would have been the §11.4.201(1) false-positive refusal — a
FAIL-bluff of the same severity as the pass it guards. The rule was narrowed to
"no run directory is hollow", and the narrowing is itself a mutation case (Q4) so
the choice cannot silently regress.

### (c) Genuine deferrals — 10

Each row: the instrument owed, the measured reason it cannot land today, and its
own new tracked id (deliberately **not** piled onto `OWED-GATE-191`/`OWED-GATE-192`,
which already carry 402 of the 584 registry rows).

| anchor | instrument owed | tracked id | why it cannot land today (measured 2026-12-05) |
| --- | --- | --- | --- |
| §11.4.2 | `CM-RECORDED-EVIDENCE-INFRA-PRESENT` | `OWED-GATE-199` | no timeline emitter and no recording wrapper exist in this tree; the analyzer-trust half **is** implemented (`CM-EVIDENCE-ANALYZER-SELF-VALIDATED`) but cannot assert that a recording exists |
| §11.4.4 | `CM-TEST-CYCLE-INTERRUPT-DISCIPLINE` | `OWED-GATE-200` | no device test-cycle runner: `scripts/fastcycle` is a replay/efficiency bench with no cycle-abort record, so there is no cycle artefact to assert an interruption against |
| §11.4.8 | `CM-FIX-CITES-RESEARCH-SOURCE` | `OWED-GATE-201` | the check is meaningful only at a commit-range/PR seam; the tracked corpus contains **zero** occurrences of the mandated literal, so a history-wide gate lands RED; the seam is owed with the §11.4.293 trailer family (`OWED-GATE-175`) |
| §11.4.11 | `CM-FILE-LAYOUT-CANONICAL` | `OWED-GATE-202` | would land RED: a tracked **20,338,618-byte** ImageMagick PostScript file named `re` sits at the repository root (commit `d602abed`); `CONST-053`'s pattern audit misses it (no forbidden extension). Relocating/removing it is a separate removal decision (§11.4.122) |
| §11.4.13 | `CM-SINK-SIDE-EVIDENCE-CONSUMED` | `OWED-GATE-203` | needs a real downstream consumer with a reachable introspection API; this repo declares no such topology and ships no sink probe |
| §11.4.14 | `CM-TEST-CLEANUP-TRAP-EXIT` | `OWED-GATE-204` | would land RED: of the first 400 tracked test scripts, **320** launch a background process and **115 of those** carry no `trap … EXIT`. The honest shape is a monotone ratchet over that baseline |
| §11.4.25 | `CM-FEATURE-COVERAGE-LEDGER-PRESENT` | `OWED-GATE-205` | the ledger is feature × platform × invariant × status over the consumer's own inventory (DATA, §11.4.35). The **claim-keyed** complement is implemented (`CM-CLAIM-REALITY-LEDGER-COMPLETE`, `CM-UNCHALLENGED-CAPABILITY-BLOCKS-RELEASE`) but keys on *advertised* capabilities, not shipped features — it cannot substitute |
| §11.4.38 | `CM-ARTIFACT-ASSET-OPENED-AND-VERIFIED` | `OWED-GATE-206` | needs a produced installable artifact plus declared asset tiers; this repo produces none. `CM-DOCS-COMPOSITE-SYNC` proves an export was regenerated, never that a packaged icon resolves |
| §11.4.39 | `CM-FEATURE-ON-DEVICE-SCENARIO-PRESENT` | `OWED-GATE-207` | banks, coverage matrix and device topology are a HelixQA consuming project's DATA; this repo ships no banks directory and no device target |
| §11.4.72 | `CM-AUDIO-FIX-PRIORITY-DISPATCH` | `OWED-GATE-208` | orders a serial dispatch queue this tree does not own — no queue artefact exists, and a gate over a plan rather than a product is a proxy-signal guard (§11.4.201) |

## What was deliberately NOT done

* **No 19-row deferral dump.** 8 of 19 resolve to real enforcement and are mapped;
  10 are deferred, each with its own new tracked id and a measured blocker. Piling
  onto `OWED-GATE-191`/`OWED-GATE-192` (402 of 584 rows) would have moved the
  count without creating one instrument.
* **No gate that lands RED.** Three candidate gates (§11.4.11, §11.4.14, and
  §11.4.80's cadence) were reclassified from (b) to (c) *because measurement
  showed they would fail on arrival*; the measurements are in the reasons above.
* **No gate over a plan.** §11.4.72 is a process-ordering rule; inventing a queue
  to assert against it would be a proxy-signal guard.
* **No weakening of §11.4.227(A).** No existing gate, deferral row or governance
  text was edited; the ledger's unimplemented set is unchanged by this pass.

## Findings this pass spotted (§11.4.302 — every spotted issue becomes a tracked item)

1. **A 20,338,618-byte tracked PostScript artifact `re` sits at the repository
   root** (`git log -1 -- re` → `d602abed`, "pi-agent: Audit all agents decision
   wiring"). It is a §11.4.11 file-layout violation and a §11.4.30 build-artifact
   violation that `CONST-053` cannot see (no forbidden extension). Removal or
   relocation is a separate decision; it blocks `OWED-GATE-202`.
2. **The `docs/codegraph/Status.md` ledger is stale**: last recorded event
   `2026-11-20`, 15 days before this measurement, past §11.4.80's ">2 weeks =
   release blocker" line. The anchor's cadence assertion is therefore also owed.
3. **The §11.4.227(A) ledger cannot see anchor-level debt** — the gap this pass
   closes. The P2 audit remains the reporter; `cm_anchor_seam_coverage.sh` is the
   new gate, and it should be wired into the pre-build sweep alongside
   `cm_gate_ledger_ratchet.sh` (wiring is a follow-up, not claimed here).
4. **`P2_anchor_enforcement_gap.md`'s `SILENT-DEBT` label over-states absence** for
   8 of the 19 anchors, because its `cited` channel reads only gate scripts and
   not `CONST-NNN` audits or Python tools. The map is the corrected record; P2's
   text is left as measured.
5. **`docs/mission/README.md` carries `Revision: 3` without the bold `**Revision:**`
   markers**, so `scripts/doc_revision_bump.sh` refuses it
   (`no §11.4.44 Revision header within the first 40 lines`). Spotted while adding
   this document's index row; the header shape is owned by another stream and is
   reported rather than rewritten here.
6. **`docs/scripts/README.md` carried a duplicated `**Last modified:**` line**
   (`2026-12-05T09:19:53Z` and `2026-12-05T08:15:10Z`), which made the §11.4.44
   revision bumper refuse it as ambiguous. Repaired in this change — the stale
   line was removed and the revision bumped to 12 — because the duplicate blocked
   recording this change's index edit, not because the file was the target of
   the pass.
7. **`CM-DOC-REACHABILITY` still reports 6 orphans**, all from a concurrent
   work-stream (`docs/scripts/apply_custody_schema.md`, `docs/scripts/custody_schema.md`,
   `docs/scripts/custody_sweep_mutation_test.md`, `docs/scripts/cm_status_custody_sweep.md`,
   `docs/mission/v74/P4_doc_obligations.md`, `docs/mission/v74/P4_guard_custody.md`).
   None of this pass's five documents is an orphan after the index rows added here
   (11 orphans before, 6 after; the 5 that disappeared are this pass's).
8. **`CM-SCRIPT-DOCS-RATCHET` fails in the shared working tree** (`current=21
   baseline=19`) on two UNTRACKED scripts from that same stream
   (`scripts/custody/custody_sweep_mutation_test.sh`,
   `scripts/gates/cm_status_custody_sweep.sh`), which carry no guide. With only
   this pass applied the ratchet reports `current=19 baseline=19 delta=0
   failures=0` — this change adds NO §11.4.18 debt (each of its four scripts
   ships a guide and an in-source block).

## Regenerate rather than trust (§11.4.6, §11.4.274)

```bash
bash scripts/gates/cm_anchor_seam_coverage.sh          # the verdicts
bash scripts/gates/cm_qa_evidence_present_nonempty.sh  # the (b) gate, live
bash scripts/gates/cm_anchor_seam_coverage_mutation_test.sh
bash scripts/gates/cm_qa_evidence_present_nonempty_mutation_test.sh
```

Counts in this document were derived from those commands, not recalled.

## Verification (captured 2026-12-05)

| command | result |
| --- | --- |
| `cm_anchor_seam_coverage.sh` | `rows=19 a=8 b=1 c=10 fail=0 blind=0 tracking=enforced pairing_waived=0 verdict=PASS` |
| `cm_anchor_seam_coverage_mutation_test.sh` | `cases=15 mismatched=0 verdict=PASS` |
| `cm_qa_evidence_present_nonempty.sh` | `run_dirs=102 files=7085 bytes=52531374 zero_byte_companions=38 fail=0 blind=0 verdict=PASS` |
| `cm_qa_evidence_present_nonempty_mutation_test.sh` | `cases=10 mismatched=0 verdict=PASS` |
