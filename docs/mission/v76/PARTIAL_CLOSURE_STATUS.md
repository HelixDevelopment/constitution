# PARTIAL closure status — full-automation and HelixQA (§11.4.27)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T18:27:18Z |
| Status | active |

Scope: the two §11.4.27 test types that do not read COVERED. Everything below was measured on this tree
on 2026-12-07, not copied forward (§11.4.6). Matrices and audits this doc does not restate:
`docs/notes/test-type-coverage.md` (the recorded disposition table the gate binds),
`docs/mission/v76/TEST_TYPE_AUDIT.md` §6 (per-type audit), `docs/mission/v74/P4_helixqa_gap.md` (the
HelixQA gap doc), `docs/mission/v74/P4_test_type_final.md` (the earlier 12-of-15 record).

## The coverage line (verbatim)

```text
TOTALS: rows=1423 runall=14  COVERED=13 (unproven=0) PARTIAL=2 SKIPPED=0 types=15
```

`bash tests/test_type_coverage.sh` → exit 0. `PARTIAL` is a RECORDED disposition, not a gate assertion:
the verifier proves a COVERED claim (rows exist + a mutation/observed-RED proof opens) and fails the
build on drift. Nothing in it promotes a PARTIAL to COVERED, so a type leaves PARTIAL only when the
evidence below exists and the matrix row is then re-recorded — never by editing the matrix alone.

## full-automation — PARTIAL

**What still fails: 5 assertions, and all 5 come from ONE test-instrument defect.**

`bash tests/test_run_full_suite.sh` → exit 1, `passed=1259 failed=5`. The five FAIL lines:

1. `SNAPSHOT: a concurrent writer that only STAGES a file does not refuse the freeze (want '0' got '2')`
2. `SNAPSHOT: the staged file is not in the freeze (the freeze is the COMMIT, not the index) (want 'commit-only' got 'index-frozen')`
3. `SNAPSHOT: a commit landing mid-freeze does not change the run's outcome (want '0' got '2')`
4. `SNAPSHOT: the run labels the freeze with the head it CAPTURED … (no /SNAPSHOT source_head=… snapshot_head=/ …)`
5. `SNAPSHOT: the freeze holds the CAPTURED commit, not the one that landed mid-run (want 'captured' got 'moved-head')`

**Root cause (measured, §11.4.102, not a hypothesis).** The §12.9 floor case at
`tests/test_run_full_suite.sh:2513` sets `export FULL_SUITE_SNAPSHOT_MIN_FREE_MB=999999999` to prove the
floor refusal, and never restores the block's own documented precondition of `1` (set at line 2461). The
two CONCURRENT WRITERS cases at lines 2527 and 2549 therefore inherit an impossible floor, are refused
with exit 2, and 1+3 are direct/consequential failures of that one leak — assertions 2, 4 and 5 fail only
because no freeze root exists to inspect. **Control that isolates it to the test, not the product:** the
same `s2` fixture built standalone in a scratch tree (same `mkroot`/`snapfix`/`gen`, same staged file)
exits **0** with `SNAPSHOT … files=12` and a correct commit-only freeze. No product defect; no assertion
weakened. Filed as **CON-678** (Bug, high).

**What ELSE keeps it PARTIAL — a second, independent blocker (re-measured now, not quoted).** Even with
the baseline green, the paired §1.1 sweep cannot conclude: of the **198** mutant rows in
`tests/test_run_full_suite_mutations.sh`, **137 anchor uniquely** on the current engine, **60 occur 0
times**, and **M32 now occurs twice** (the harness demands exactly 1). The driver records each as
`BAD <id>: mutation not applicable` and exits non-zero on `bad != 0`, so the sweep reports
`not_applicable=61` and concludes nothing. The recorded matrix said 139/59 on 2026-12-07; the engine has
drifted 2 further since. Re-anchoring is per-mutant work, and each survivor must be proven killed by its
own suite run (the header already retires M5 M8 M9b M23 M36 M13 that way) — retiring rows without that
proof would be the bluff the row exists to prevent.

**What closes it.** (a) CON-678: restore the 1 MiB precondition after the floor case, RED→GREEN, 3-run
determinism → baseline `passed=1264 failed=0`. (b) Re-anchor or retire-with-reason all 61 non-applicable
mutant rows until `SUMMARY … not_applicable=0` and every selected mutant is killed. Then re-record the
matrix row COVERED; the gate's own proof lookup accepts it.

## HelixQA — PARTIAL

**What is already real.** `tests/helixqa/test_helixqa.sh` → `PASS=6 FAIL=0 SKIP=1`, exit 0, determinism
IDENTICAL: the pin assertion, HelixQA's own anti-bluff scanner self-test (7 fixtures, and a §1.1 mutation
that neuters a copy and proves the self-test then exits 1), its CONST-033 host-power guard, two-run
determinism. The **framework** is exercised. The **product** — an autonomous QA session over test banks —
is not run by anything (see v76/TEST_TYPE_AUDIT.md §6.3: no manifest row names a bank).

**A real bank run requires exactly two things, and they are independent of each other.**

1. **The `helixqa` binary.** `cd submodules/helixqa && go build ./...` fails: `go.mod` declares **8**
   `replace ../<name>` targets and **only 2 resolve** (`challenges`, `containers`). The **6 missing** are
   `doc_processor`, `llm_orchestrator`, `llm_provider`, `llms_verifier/llm-verifier`, `security`,
   `vision_engine` — each reported as `replacement directory ../<name> does not exist`. The observed entry
   point is `./cmd/helixqa` (`cmd/` also carries `helixqa-bank-session` and ~30 siblings); today the leg
   `helixqa.go_build` is an honest `SKIP topology_unsupported`, never a PASS and never a FAIL.
2. **Something that runs a bank.** `banks/` holds **66** top-level `.json` bank files (plus bank
   directories) and no manifest row names any of them. Even a green `go build` would not prove a bank was
   executed unless an entry point runs one and captures machine evidence.

**What closes it.** (a) Incorporate the 6 missing sibling modules flat at `submodules/<name>` with
`helix-deps.yaml` entries and `install_upstreams` (§11.4.28(C), §11.4.31, §11.4.36) — an operator-scoped
decision, recorded in `docs/mission/v74/P4_helixqa_gap.md` — after which `helixqa.go_build` becomes a real
PASS/FAIL. (b) *Independently*, add a bank-running entry (e.g. `tests/helixqa/test_helixqa_bank.sh`) that
drives one of the 66 banks through the framework and captures the session's machine evidence. Only then is
the type COVERED.

**Filed as tracked work — confirmed, not assumed.** **CON-668** (Task, high, Status `Queued`) is the
tracking item for both PARTIALs. It now carries the re-measured figures above (5 assertions from one env
leak; 6 of 8 replace targets), replacing its stale "3 unrelated failures" text. Per §11.4.214 the
re-measurement was LINKED to the existing item rather than minting a second, and the one genuinely new
defect it owed its own row for was minted as **CON-678** (CON-668 clause (a) says "give each its own
tracker item").

## Counts this doc asserts (re-measured 2026-12-07)

| Fact | Value | Instrument |
| --- | --- | --- |
| `types` / `COVERED` / `PARTIAL` | 15 / 13 / 2 | `tests/test_type_coverage.sh` |
| full-suite self-test | `passed=1259 failed=5`, exit 1 | `tests/test_run_full_suite.sh` |
| assertion failures from the env leak | 5 of 5 | failure lines quoted above |
| mutant rows / uniquely anchored / stale / ambiguous | 198 / 137 / 60 / 1 (M32 ×2) | per-row substitution census |
| HelixQA `go.mod` replace targets resolved | 2 of 8 (6 missing) | `for` probe + `go build ./...` |
| HelixQA top-level JSON banks | 66 | `ls banks/*.json` |

Provenance of the two stale figures this doc supersedes: `docs/notes/test-type-coverage.md` row 15 says
"seven are undeclared" (measured: six — `containers` is present) and `docs/mission/v75/PHASE2_FINDINGS.md`
§3 says "8 sibling modules are absent" (measured: 6). Correcting those two source docs is filed work, not
done here.
