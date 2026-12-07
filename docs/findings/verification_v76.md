# Verification of four agent-reported findings — v76

**Revision:** 1
**Last modified:** 2026-12-07T12:31:41Z

| Field | Value |
| --- | --- |
| Verified at | 2026-12-07 (session-local) |
| Repo | `/home/milosvasic/Projects/constitution` |
| HEAD | `42b06fa4` |
| Working tree | 3 modified files, unrelated to these claims (`docs/mission/v76/TEST_TYPE_AUDIT.md`, `scripts/full_suite/_apply_rotation_patch.py`, `scripts/full_suite/run_full_suite.py`) |
| Scope | Verification only. No source was fixed or edited. This file is the only write. |

## Result table

| # | Claim | Verdict | Exact command run | Key output line |
| --- | --- | --- | --- | --- |
| 1 | §11.4.294(I) unimplemented; baseline records neither state header nor tag; X2–X5 accepted-unmet | **VERIFIED** (with a minor citation imprecision, below) | `bash scripts/gates/cm_state_tracker_mirror.sh` | `CM-STATE-TRACKER-MIRROR: PASS — 4 violation(s), at the accepted baseline 4 (§11.4.294; ratchet is monotone-decreasing)` |
| 2 | `context_compactor.sh` is stubs and no compaction; zero tests; zero callers; doc claims §11.4.141 M7 implementation | **VERIFIED** (count is 5 functions, not 4 — see note) | `grep -rn "cc_should_compact\|cc_prune_stale\|cc_summarize\|cc_preserve_governance\|cc_get_context_stats\|context_compactor" tests/ scripts/ --include='*.sh' --include='*.py' \| grep -v 'scripts/token_efficiency/'` | `(no output)` — zero test/caller references outside the defining file |
| 3 | Benchmarking is RED: `FAIL benchmarking.determinism`, `PASS=5 FAIL=1`, exit 1 | **VERIFIED** (exactly, including the 5/1 split and exit code) | `timeout 900 bash tests/bench/test_retrieval_benchmark.sh` | `FAIL benchmarking.determinism the 3 repeat(s) DIVERGED (or never ran) — a non-deterministic measurement is not evidence` … `benchmarking: PASS=5 FAIL=1`, `EXIT=1` |
| 4 | HelixQA: only the scanner self-test runs; Go leg SKIP `topology_unsupported`; 8 `replace ../` targets, 2 present, 6 missing | **VERIFIED** (exactly: 8 derived, 2 present, 6 missing) | `bash tests/helixqa/test_helixqa.sh` | `SKIP helixqa.go_build the Go QA framework is NOT buildable in this hub: 6 of 8 go.mod replace target(s) unsatisfied: … (reason topology_unsupported …)` and `helixqa: PASS=6 FAIL=0 SKIP=1 determinism=IDENTICAL` |

---

## Claim 1 — §11.4.294(I) genuinely unimplemented, accepted at a ratchet baseline

### What the baseline file says

`scripts/gates/cm_state_tracker_mirror_baseline.txt` (615 B, 14 lines) verbatim:

```text
# CM-STATE-TRACKER-MIRROR (§11.4.294(I)) ratchet baseline.
#
# First non-comment line: the accepted count of unmet invariants. Following lines:
# the invariant IDs already accepted as unmet (an unmet ID outside this set is a
# REGRESSION even when the count did not grow).
#
# Measured 2026-12-07: the mirror engine scripts/issue_sync/ exists and reports
# offline honestly, but it emits NEITHER state description header, NEITHER state
# tag, and its content fingerprint does not cover the two states at all — clause
# (I) is unimplemented. Therefore the state fields never reach a mirrored issue.
4
X2
X3
X4
X5
```

The claim's substance is exactly this file.

### The gate's own runtime measurement

Command: `bash scripts/gates/cm_state_tracker_mirror.sh` → **exit 0**

```text
MIRROR-UNMET	X2	the engine never emits the 'Reproduction:' description header line §11.4.294(I) requires
MIRROR-UNMET	X3	the engine never emits the 'Investigation:' description header line §11.4.294(I) requires
MIRROR-UNMET	X4	the engine declares no state tag(s): reproduction-state investigation-state (§11.4.294(I) requires two tags)
MIRROR-UNMET	X5	the fingerprint function does NOT carry BOTH 'reproduction_state' and 'investigation_state' in its own body, so a state change cannot re-arm §11.4.86 freshness
MIRROR-NOTE	sink-readback	X7 not evaluated: the mirror is OFF in this project (§11.4.300(A) default), so no sink exists to read back
CM-STATE-TRACKER-MIRROR: PASS — 4 violation(s), at the accepted baseline 4 (§11.4.294; ratchet is monotone-decreasing)
MIRROR-VERDICT	PASS	4/6	4
```

### Independent, control-needled confirmation that the engine body lacks the fields

```text
grep -rn "reproduction_state"   scripts/issue_sync/ --include='*.py' | wc -l   →  0
grep -rn "investigation_state"  scripts/issue_sync/ --include='*.py' | wc -l   →  0
grep -rn "def .*fingerprint"    scripts/issue_sync/ --include='*.py' | wc -l   →  9   (positive control)
```

The two negative needles are 0 while the positive control returns 9, so the instrument can see into
that tree and the zero is a real absence, not a blind instrument (§11.4.201(7)(b) / §11.4.273).

### Unimplemented, or implemented-and-deferred?

**Genuinely unimplemented, with the GATE implemented and the MECHANISM acknowledged-unmet.** The two
things being "deferred" and "implemented" here are different objects:

- The **gate** `CM-STATE-TRACKER-MIRROR` **is implemented** — `scripts/gates/gate_ledger_deferrals.tsv:9`
  records `CM-STATE-TRACKER-MIRROR -> scripts/gates/cm_state_tracker_mirror.sh (was OWED-GATE-179)`, and
  it runs and emits a verdict.
- The **capability** clause (I) requires — the mirror emitting both state description headers, both state
  tags, and a fingerprint covering both states so a state change re-arms §11.4.86 freshness — **is absent
  from the engine source**.

So "implemented-and-deferred" would be the wrong reading: nothing about the state propagation works. It is
**unimplemented, honestly measured, and ratcheted** — the baseline is the §11.4.135-style monotone-decreasing
acknowledgement that makes the absence visible and counted instead of silent. `docs/mission/v76/UNFINISHED_CODE.md`
states the same conclusion: *"Invariants `X2`–`X5` are accepted-unmet. The mechanism is tracked, but the
capability is absent."*

**Verdict: VERIFIED.**

**Minor imprecision (does not affect the verdict):** `docs/mission/v76/unfinished_code.tsv:10` column 2 is the
line number `10`, and line 10 of the baseline file is the bare count `4` — the prose sentence the claim quotes
("emits NEITHER state description header, NEITHER state tag") sits at lines 7–9, and the invariant IDs at lines
11–14. The citation is off by a few lines but points at the right file and the right recorded fact.

---

## Claim 2 — `context_compactor.sh`: stubs, no compaction, zero tests, zero callers, doc claims §11.4.141 M7

### Every function body, read

`scripts/token_efficiency/context_compactor.sh` declares **five** functions (the claim says four):

| Line | Function | Actual body | Does the work? |
| --- | --- | --- | --- |
| 29 | `cc_should_compact` | `local threshold="${1:-50}"; local current_turn="${CC_CURRENT_TURN:-0}"` then `if [ "$current_turn" -gt "$threshold" ]; then return 0; fi; return 1` | **No** — compares an env var to a number; measures no context |
| 42 | `cc_prune_stale_results` | `echo "Prune results before turn $prune_before"` | **No** — prints an intention, prunes nothing |
| 55 | `cc_summarize_old_thinking` | `echo "Old thinking blocks summarized to key decisions only"` | **No** — a hardcoded sentence asserting the work instead of doing it |
| 62 | `cc_preserve_governance` | `:` (+ comment: documented invariant, does NOT modify anything) | Intentional no-op invariant; documented as such in the companion guide |
| 69 | `cc_get_context_stats` | `echo "Turn: $current_turn, Tool results: $tool_results"` | **No** — echoes two env vars defaulting to 0 |

No pruning, no summarisation, no context measurement exists anywhere in the file. There is no compaction.

### Zero tests

```text
grep -rn "cc_should_compact\|cc_prune_stale\|cc_summarize\|cc_preserve_governance\|cc_get_context_stats\|context_compactor" tests/ scripts/ --include='*.sh' --include='*.py' | grep -v 'scripts/token_efficiency/'
→ (no output)
```

No test file named `*context_compactor*` exists anywhere in the repo. `config/full_suite_manifest.tsv` lists
three `tests/token_efficiency/*` units (lines 1388–1390) but none of them references any `cc_*` function —
confirmed by the same grep, which covers `tests/` and returns nothing.

### Zero callers

```text
grep -rn "context_compactor" . --exclude-dir=.git | sed 's/:[0-9]*:.*//' | sort | uniq -c | sort -rn
```

Every hit is documentation, a changelog, a mission ledger, a sibling submodule's evidence filelist, or the
defining script itself. The only two hits inside the script are its own header comment (`# Usage: source …`)
and title. Nothing in `scripts/` sources it; `scripts/token_efficiency/token_efficiency_lib.sh` and
`scripts/token_efficiency/scoped_read.sh` do not reference it.

### The doc does claim implementation

`docs/scripts/context_compactor.md` line 20, verbatim:

```text
§11.4.141 M7 implementation. Prunes stale tool-results and old thinking from
```

The same doc's function table accurately labels `cc_preserve_governance` as *"Documented invariant (no-op)"*,
but the Overview line and the other four rows carry no stub caveat. Given that nothing prunes and nothing
summarises, describing the file as a "§11.4.141 M7 implementation" that "prunes" is an overclaim of exactly
the kind §11.4.141 token-efficiency discipline exists to prevent.

**Verdict: VERIFIED** on all three substantive parts (stubs, zero tests, zero callers, doc claims M7
implementation). **Note:** the count is five functions, not four; the four the claim and
`UNFINISHED_CODE.md` enumerate are the four action-bearing ones, and `cc_get_context_stats` is a fifth
echo-only function they omit. `cc_preserve_governance` is deliberately a no-op invariant, so "four stubs"
is a fair description of the action-bearing surface even though the file has five functions.

---

## Claim 3 — Benchmarking is RED today

Command: `timeout 900 bash tests/bench/test_retrieval_benchmark.sh` → **EXIT=1**, wall clock ≈ 453 s.

```text
PASS benchmarking.bench_exit the harness reached a verdict (rc=1, 3 repeat(s), 453s)
FAIL benchmarking.determinism the 3 repeat(s) DIVERGED (or never ran) — a non-deterministic measurement is not evidence
PASS benchmarking.table_complete the results table holds 21 row(s) = 7 question(s) x 3 route(s) (control needle)
PASS benchmarking.grep_ground_truth grep+read found the gold answer on all 7 question(s)
PASS benchmarking.codegraph_floor CodeGraph answered 4 question(s) (floor 3)
PASS benchmarking.lumen_reported the Lumen route reported a verdict for all 7 question(s) (blocked=7 — BLOCKED is a reported non-measurement, never a miss)
# aggregates (from /home/milosvasic/Projects/constitution/docs/qa/codegraph_lumen_2026-12-05/golden_questions.json, n=3, lumen budget 20s):
#   grep       questions=7 calls=14 bytes=5963745 est_tokens=1490936 hit=7 miss=0 empty=0 error=0 blocked=0
#   codegraph  questions=7 calls=7 bytes=28550 est_tokens=7137 hit=4 miss=2 empty=1 error=0 blocked=0
#   lumen      questions=7 calls=7 bytes=0 est_tokens=0 hit=0 miss=0 empty=0 error=0 blocked=7
benchmarking: PASS=5 FAIL=1
```

The claim reproduces **exactly**: the failing assertion name and text, the `PASS=5 FAIL=1` aggregate, and
exit 1. The suite is the §11.4.27 benchmarking-type unit at `config/full_suite_manifest.tsv:956`.

Context on the failure itself (not part of the claim, recorded because it sharpens it): the divergence is
not the grep or CodeGraph route producing different answers — both report stable aggregates — it is that the
three repeats do not produce identical signatures, and the Lumen route reports `blocked=7` (zero bytes, zero
tokens) on every question. A route that is blocked on all seven questions is a plausible source of repeat
divergence, but that is an inference from the printed aggregates, not something the assertions prove; the
suite's own verdict is only "the 3 repeats DIVERGED".

**Verdict: VERIFIED.**

---

## Claim 4 — HelixQA: scanner self-test only, Go leg skipped, 8 replace targets / 2 present / 6 missing

### The 8 `replace ../` targets, derived from the single source of truth

`submodules/helixqa/go.mod` lines 125–133:

```text
125:replace (
126:	digital.vasic.challenges => ../challenges
127:	digital.vasic.containers => ../containers
128:	digital.vasic.docprocessor => ../doc_processor
129:	digital.vasic.llmorchestrator => ../llm_orchestrator
130:	digital.vasic.llmprovider => ../llm_provider
131:	digital.vasic.llmsverifier => ../llms_verifier/llm-verifier
132:	digital.vasic.security => ../security
133:	digital.vasic.visionengine => ../vision_engine
```

Eight targets. Resolved relative to the module root `submodules/helixqa`, as the helper
`tests/replace_targets/lib/replace_targets.sh` documents:

```text
      1 MISSING ../doc_processor
      1 MISSING ../llm_orchestrator
      1 MISSING ../llm_provider
      1 MISSING ../llms_verifier/llm-verifier
      1 MISSING ../security
      1 MISSING ../vision_engine
      1 PRESENT ../challenges
      1 PRESENT ../containers
```

**8 targets, 2 present (`challenges`, `containers`), 6 missing** — exactly as claimed.

### Whether a real HelixQA bank run happens

Command: `bash tests/helixqa/test_helixqa.sh` → **exit 0**

```text
PASS helixqa.pin the checkout is at the recorded gitlink 618b8b4dc1f4
PASS helixqa.scanner_selftest the real anti-bluff scanner self-test exited 0 on both runs
PASS helixqa.control_needle the self-test really reported all 7 fixture verdicts and 'Scanner self-test PASSED'
PASS helixqa.determinism two runs produced identical fixture verdict signatures (7 fixture(s))
PASS helixqa.mutation the neutered scanner copy exited 1 with 'Scanner self-test FAILED' — the self-test genuinely catches a silent scanner (§1.1)
PASS helixqa.host_power_guard CONST-033 found no host-level power-state call site in the checkout (exit 0)
SKIP helixqa.go_build the Go QA framework is NOT buildable in this hub: 6 of 8 go.mod replace target(s) unsatisfied: [../doc_processor — declared-not-incorporated, exists upstream at git@github.com:HelixDevelopment/DocProcessor.git] … (reason topology_unsupported: the required sibling-module topology is not present in this checkout, §11.4.3/§11.4.69; never a PASS and never a FAIL — the code is healthy, §11.4.1)
helixqa: PASS=6 FAIL=0 SKIP=1 determinism=IDENTICAL
```

So: **no real HelixQA bank run happens.** What runs is HelixQA's own anti-bluff scanner self-test
(`scripts/anti-bluff/tests/run-fixtures.sh`, 7 fixtures), its determinism repeat, a §1.1 mutation proving
the self-test catches a neutered scanner, a gitlink pin check, and a host-power guard. The Go QA framework
leg is `SKIP` with the closed reason `topology_unsupported`, because 6 of the 8 sibling modules its `go.mod`
composes are not incorporated into this hub.

Confirmed repo-wide that nothing else invokes a HelixQA bank:

```text
grep -rn "helixqa run\|helixqa-run\|--bank" --include='*.sh' --include='*.py' --include='*.tsv' . --exclude-dir=.git --exclude-dir=submodules
→ ./scripts/gates/cm_unchallenged_capability_blocks_release.sh:63 (a comment only)
→ ./tests/challenges/test_challenges.sh:222 (the Challenges harness's own --bank, not HelixQA)
```

**Verdict: VERIFIED.** One refinement to the claim's phrasing: the run is not *only* the scanner self-test —
six legs PASS (pin, scanner self-test, control needle, determinism, mutation, host-power guard) and one is
SKIP. The substantive assertion — that the real HelixQA framework/bank never runs here because the leg is
`topology_unsupported` — is correct, and the SKIP carries an honest remedy (add the six siblings at the hub
root flat, per §11.4.28(C)/§11.4.31/§11.4.36) rather than a FAIL that would send someone to fix healthy code.

---

## Summary

All four claims are **VERIFIED**. No claim was falsified and none was unverifiable.

Two imprecisions worth carrying forward, neither of which changes a verdict:

1. Claim 1's citation `cm_state_tracker_mirror_baseline.txt:10` points at the count line; the prose it quotes
   is at lines 7–9 and the invariant IDs at lines 11–14.
2. Claim 2's "four stubs" undercounts the file's five functions — `cc_get_context_stats` (line 69) is a fifth
   echo-only function that `UNFINISHED_CODE.md` omits. `cc_preserve_governance` is a deliberate no-op
   invariant, so "four stubs" remains a fair description of the action-bearing surface.

Nothing was fixed and no source file was edited; this document is the only write.
