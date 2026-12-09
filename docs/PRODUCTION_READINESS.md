# Production readiness — component × invariant × evidence source

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-09T13:10:52Z |
| Status | active |
| Anchor | §11.4.260 (cutting-edge enterprise quality + production-deployment readiness: a per-component tracker for a closed invariant set) |
| Measured on | commit `2cf6ae35776c`, fresh worktree, `2026-12-05` |
| Measured by | `CON-670`, from the code, the gates, the tests and the tracker; every cell names its evidence pointer |
| Tracked items | `CON-642` (no retest evidence), `CON-641` (SLSA), `CON-643`, `CON-644`, `CON-646` (observability), `CON-647` (this tracker has no machine gate), `CON-648`, `CON-649`, `CON-650` |

## Table of contents

- [1. What this document is, and what it is not](#1-what-this-document-is-and-what-it-is-not)
- [2. Legend, and the evidence rule](#2-legend-and-the-evidence-rule)
- [3. The closed invariant set (§11.4.260)](#3-the-closed-invariant-set-114260)
- [4. The matrix](#4-the-matrix)
- [5. Why each non-green cell is non-green (evidence, or the absence of it)](#5-why-each-non-green-cell-is-non-green-evidence-or-the-absence-of-it)
- [6. Aggregate verdict, and what blocks a production label](#6-aggregate-verdict-and-what-blocks-a-production-label)
- [7. Maintenance contract](#7-maintenance-contract)


## 1. What this document is, and what it is not

This is the **source of truth for the production-readiness badge** (§11.4.260, §11.4.259(B)): a
component × invariant × evidence table in which no cell may be green without a pointer to evidence that
exists in this repository.

It is **not** the README `Readiness` badge. That badge is a composite of the other badges — its own
provenance line in `docs/BADGES.md` says *"green only when every other badge is green"* — and it
currently reads green while `docs/qa/release-evidence/` does not exist, i.e. while no §11.4.40 retest
record and no §11.4.185 manual-QA record exist for this tree. Both statements are true and they mean
different things; `CON-647` tracks the gap between them. `[VERIFIED]`
(`scripts/badges/compute_badges.sh --print`, `docs/BADGES.md`, `ls docs/qa/release-evidence` → absent)

## 2. Legend, and the evidence rule

| Symbol | Meaning |
| --- | --- |
| **G** | Green — the invariant is met and the cell names evidence in this tree **and** that evidence was produced for a defect layer at or above the invariant's floor |
| **A** | Amber — partially met, or met but with a named, tracked hole |
| **R** | Red — not met |
| **N/A** | The invariant has no subject for this component; the reason is given (never a silent blank) |
| **UNK** | Not established. The cell says what would establish it, per §11.4.6: an unproven fact is never written as a fact |

Evidence-class rule (§11.4.226): a green cell for a *user-visible* property may not cite a source scan;
a green cell for a *gate's own logic* may cite a golden-fixture suite (§11.4.289(C)(2) gate-logic
class). Where the only evidence available is the gate-logic class, the cell says so.

**The floor under every "G" in the testability column:** no full-suite verdict exists for this commit
(`CON-642`), so no cell in this document claims the suite passes. A component whose own tests exist and
whose gate is paired is **amber**, not green, until a retest record names this tree.

## 3. The closed invariant set (§11.4.260)

**F** functional completeness · **O** observability · **R** resilience · **S** security ·
**P** performance · **M** maintainability · **D** deployability · **Doc** documentability ·
**T** testability · **U** operational runbook

## 4. The matrix

| Component | F | O | R | S | P | M | D | Doc | T | U |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| workable-items engine | G | N/A | A | G | A | G | A | G | A | G |
| doc_integrity | A | N/A | UNK | A | UNK | A | A | G | A | G |
| scheduled-work engine | A | A | A | A | A | A | R | G | A | A |
| label-sync | G | A | A | G | A | G | A | G | A | G |
| llm-alias-health | A | A | UNK | G | UNK | A | A | A | UNK | UNK |
| jev decision layer | R | A | A | A | A | A | R | G | A | A |
| codegraph integration | A | A | A | G | A | A | A | G | A | A |
| lumen integration | A | A | UNK | G | A | A | A | G | A | A |
| gate suite (222 gates) | A | A | A | A | A | A | G | G | A | G |
| full-suite runner | G | A | A | G | A | G | A | G | R | G |
| multitrack ruler | A | A | A | A | A | A | A | G | A | A |
| hook set | A | A | A | A | N/A | A | R | G | A | A |
| issue-sync | A | A | G | G | A | A | A | G | A | A |
| reporting engine | G | N/A | A | G | N/A | G | A | G | A | G |
| release engine | G | A | A | A | A | A | A | G | R | G |
| document export | A | N/A | A | A | A | A | A | G | A | G |
| badge computer | G | N/A | A | G | N/A | G | A | G | G | G |
| translation pipeline | A | N/A | A | A | UNK | A | A | A | A | A |
| installers / updater | A | A | A | R | A | A | A | G | A | A |
| security scanners | R | N/A | N/A | R | N/A | A | A | A | UNK | A |
| upstream sync | G | A | A | G | A | A | A | G | A | G |

**No cell is green that lacks the pointer given in §5.** Twelve cells are Red and four are UNK; every one
of them is named below with the item that owns it or the fact that would establish it.

## 5. Why each non-green cell is non-green (evidence, or the absence of it)

**Universal amber drivers.** Two facts push many `T` cells from green to amber and are not repeated per
row: (a) `CON-642` — no §11.4.40 retest record exists for this commit, so no aggregate verdict is
claimed; (b) `CON-644` — 0 of 27 submodules are initialised, so every test that needs an own-org engine
cannot run here. Where a row is amber *only* for these two, it is stated once here.

| Cell(s) | State | Why | What would make it green |
| --- | --- | --- | --- |
| workable-items **O** | N/A | It is a CLI acting on a local SQLite file; it serves no port and emits no metrics by design. The *observable* surface is the DB plus the exported documents, which the export path covers | nothing — genuinely not applicable |
| workable-items **A**(resilience), **P**, **D**, **T** | Amber | Mutation suites exist (`scripts/workable-items/mutation/`, `tests/workable_items/*`), the binary is prebuilt with a `.source.sha256` source digest, and reporting drives it. But no measured throughput/latency budget exists, and the deploy path is "the tracked binary is replaced on build" with no gate asserting the digest matches the current source in a fresh clone | a paired gate on the `.source.sha256`↔source identity, and a recorded benchmark |
| doc_integrity **O** | N/A | Produces verdicts, serves nothing | nothing |
| doc_integrity **R**, **P**, **T** | UNK / Amber | No chaos or performance evidence found for this module; its own gate wire builds with `GOFLAGS=-mod=mod` and can reach the network (`scripts/doc_integrity/wire/doc_integrity_gate.sh:83`), so its behaviour on a cold host is unestablished | a cold-cache run recording PASS or a distinct BLIND, plus a chaos case |
| doc_integrity **S** | Amber | Inputs are repository text only, but the network-capable build leg is an unowned supply-chain input (`CON-650` is the same class at the install seam) | `GOPROXY=off` on that leg |
| scheduled-work **D** | **Red** | The MCP registration points at `scripts/scheduled-work-engine/bin/scheduled-work`, which does not exist on a fresh clone and which no tracked launcher builds; the build instruction lives only in a skill document. label-sync, codegraph and lumen all ship a build-on-demand launcher; this one does not | `CON-643` (a launcher in the label-sync pattern, and a gate over `mcp/*.json`) |
| scheduled-work **O** | Amber | Has `/healthz` and REST/MCP/ACP surfaces; has no correlation id, no metrics, no traces (`CON-646`) | correlation id + a minimal metrics surface |
| scheduled-work **S**, **P**, **T** | Amber | Hardening tests exist (`internal/server/hardening_test.go` covers bearer auth, body caps, oversized 413) and `test/live_smoke.sh` exists; no performance budget and no chaos suite for this engine specifically | a chaos + latency budget case |
| label-sync **O** | Amber | `labelctl` reports live state and the hook suite asserts relabelling; no metrics/traces (`CON-646`) | as above |
| label-sync **R**, **P**, **T** | Amber | `prove_mutations.sh`, `prove_hook_mutations.sh`, `test_label_sync_hooks.sh` and the two `cm_label_sync_*` gates exist and are paired; concurrency is covered by `flock`-serialised builds. No load evidence | a concurrency/load case with recorded numbers |
| llm-alias-health **F**, **T**, **U** | Amber / UNK | Code exists (`cmd/llm-alias-health`, 15 Go files) with `STUB_MODE`; no tracked test directory of its own was found under `tests/`, and no runbook names it | a test suite + a runbook entry |
| jev **F**, **D** | **Red** | The whole layer requires `submodules/llmctl` and `submodules/claude_toolkit`; both are absent on this tree, and `claude_toolkit`'s `jev-gate.sh` is the gate hook the layer's failover lives in (the CHANGELOG's own 2026-12-05 entry records that it "is not checked out in this worktree"). The layer is *declared available* by its wiring and *unavailable* in fact | `CON-644` plus a live acceptance window |
| jev **S**, **P**, **T** | Amber | Gate-logic and host-only evidence class throughout (§11.4.289(C)(2)); token-proof and live matrices exist (`tests/jev_live/run_matrix.sh`) but were not run here; hosted calls are cost-bounded by design | a live matrix run with captured provider usage |
| jev **O**, **U** | Amber | `jev-status.sh` (36 KB) reports placement/detection/threshold state honestly, and `docs/jev/` documents the contracts; no metrics/traces | `CON-646` |
| codegraph **A**(F), **M**, **D**, **T**, **U** | Amber | The single-writer entry, disk tripwire, progress-proven watchdog, scope guard and version-keyed runner patches are real and tested; the index itself is not built on this worktree, so "functional" is established at the mechanism layer only | an index build + the §11.4.78 scope proof on this tree |
| codegraph **S**, **P** | G / Amber | The writer refuses while a live writer exists (real `/proc/<pid>/cmdline`), the MCP server is read-only `--no-watch` (a measured incident is replayed as a test, `tests/test_codegraph_mcp_serve.sh` T04), the heap budget is derived from `MemAvailable` and capped at 60 % of `MemTotal` (§12.6) | G for safety; P stays amber until a recorded index benchmark |
| lumen **T** | Amber | `lumen_verify.sh` runs the §11.4.275(D) benchmark with N=3 byte-identical runs and reported recall 9/11 with two honestly-listed unsupported query classes (`docs/research/lumen_benchmark_20260925/`) | a re-run on this tree |
| lumen **R**, **U** | UNK / Amber | No chaos evidence; runbook coverage is the tool manual only | as stated |
| gate suite **F** | Amber | 222 gates, 222 paired, 229 mutation tests — pairing is complete and machine-checked (the one gate whose §1.1 mutation lives under `tests/gates/` rather than beside it is counted since CON-707; it was reported unpaired only because the counter never looked there). But 578 deferral rows in `gate_ledger_deferrals.tsv` mean a large share of named gates is registered-owed rather than implemented, and §11.4.227(A)'s ratchet is the mechanism, not a zero | the ratchet reaching zero |
| gate suite **S** | Amber | Several gates require host tools that are absent (scanners), so their verdict is BLIND/SKIP rather than a measured PASS | install the tools or record the gap where a reader sees it |
| gate suite **P** | Amber | No per-gate runtime budget is recorded; the full-suite runner has wall-clock expectations but no enforcement of one | a recorded gate-time distribution |
| full-suite runner **T** | **Red** | The runner, its 931-row census manifest and its `--verify-manifest` are real and were exercised (a `RESULT: MANIFEST-OK` run is cited in `docs/qa/sync_upstreams_2026_11_15_r7/README.md`), but **no verdict exists for this commit** and the last recorded run at the default tier was `FAIL (40 unexplained FAIL/TIMEOUT/ERROR/NONDETERMINISTIC …)` on an older base (`docs/operator_decisions/2026-11-18_waiver_v73.4.md`). `CON-642` | `CON-642`: a retest on this tree recorded through `--record-retest-evidence` |
| full-suite runner **S** | G | Runs every unit with `GOPROXY=off`, has a closed "needs network" grammar, refuses a stale/dangling/empty census (exit 3, nothing runs), and never renders a missing manifest row as a pass | — |
| multitrack **all** | Amber | The engine is present and tested (54 files including RB-02 host-budget regression tests), but **no `config/multitrack/<host>.yaml` exists in this repository**, so no track is configured here; the mechanism is consumer-agnostic by design (`docs/services/CAPABILITY_MATRIX.md` §5.3) | a configuration, or an explicit "engine only, no tracks in this repo" statement where a reader looks |
| hook set **D** | **Red** | Every hook is shipped and **unregistered**: this repository has no `.claude/` directory, so the destructive-path guard, the credential scanner and the action-directive expander protect nothing on a fresh clone until an operator registers them. The guard's own documentation states this honestly (§11.4.287(E)) | `CON-645` (same absence, request-capture hook) and registration guidance at the install seam |
| hook set **S** | Amber | The destructive-path guard is a best-effort tripwire with seven documented unmodelled classes (§11.4.287(E)); the credential scanner is comprehensive and self-tested (`test_credential_scan_lib.sh`), but the scanners behind it are absent on this host | owner decision on the structural guard replacement (five OWED gates) |
| issue-sync **R**, **S** | G | `tests/test_transport_chaos.py` runs 19 cases against a **real** loopback TLS stub with a paired mutation suite (6/6 mutants killed, unmutated control passes) — genuine chaos + security evidence (TLS, redirect refusal, ambiguous-write handling) | — |
| issue-sync **F**, **T** | Amber | `prove_pipeline.py` / `prove_failure.py` exist and a live probe is implemented; writing to a real tracker requires credentials and a recorded write-back mode | a live run with a token |
| release engine **T** | **Red** | `--production` is refused without `docs/qa/release-evidence/retest-latest.json` and `manual-qa-latest.confirmed`; neither exists, so the engine's own production gate cannot pass on this tree. Four consecutive PROVISIONAL pre-releases (v73.3, v73.4, v73.5 "retest not green", v73.6) document the shape | `CON-642` |
| release engine **S**, **P**, **M** | Amber | Tokens are read by name only and never printed; eight remotes and eight platform targets were read-back verified when measured on `2cf6ae35776c` (since 2026-12-09 `config/release.conf` declares seven of each: Codeberg was removed from the own set, [forges and mirrors](forges_and_mirrors.md); the seven-target read-back is not re-measured here); but the publish leg needs network and forge tokens whose presence is unverified here, and no runtime budget is recorded | a recorded dry run with token presence reported |
| release engine **O** | Amber | Rich per-run records (`RUN_TMP`, per-slot `rec`, read-back logs) but no correlation id or metrics (`CON-646`) | as above |
| document export **F**, **S**, **P**, **T** | Amber | Exports work and the switch is explicit (`docs/context/doc_export.policy`, `formats_export=false` default, fail-closed on a missing/unparsable value); renderer versions are unpinned (`CON-649`) and remote badge images are a non-hermetic input | `CON-649` |
| badge computer **T** | G | `--selftest` is the §11.4.107(10) golden-good/golden-bad/negative-control validation; `--check` asserts the README row equals the computed row; a missing source yields exit 2 BLIND and **no row**, never a green badge | — |
| translation **F**, **D**, **T** | Amber | Pipeline + independent per-language review exist and are mandated; nothing asserts that the HelixTranslate binary or the provider keys are present, so the capability's real state on this host is UNKNOWN (`CON-648`) | a presence gate + one executed review with captured verdicts |
| installers **S** | **Red** | `install.sh` fetches `setup.sh` from a raw URL and runs it with no digest pin; the truncation sentinel detects a mangled download, not a malicious one (`CON-650`) | `CON-650` |
| installers **F**, **O**, **R**, **D**, **T** | Amber | Install/update/chaos/stress/perf suites exist (`tests/install/test_e2e.sh`, `test_chaos.sh`, `test_stress_perf.sh`, `test_determinism.sh`, `mutants_setup_script.sh`); the post-update hook isolates every step so one failure cannot abort the rest and records ERRORs; no correlation id | `CON-646` |
| security scanners **F**, **S** | **Red** | `gitleaks`, `trivy`, `zap`, `sonar-scanner` are all absent on this host; the wrappers record that rather than failing, but the *capability* (secret/dependency/DAST scanning) is not available, and nothing surfaces that as a coverage gap where a release decision is made | install the tools in the release environment and gate on their verdicts |
| security scanners **T** | UNK | The install-check wrappers' own behaviour is unverified on a host that has the tool | a run on a host with the scanners |
| upstream sync **F**, **S** | G | Per-upstream `ls-remote` read-back with a closed verdict set (`CURRENT`/`AHEAD`/`BEHIND`/`DIVERGED`/`DIFFERS`/`NO-BRANCH`/`UNREACHABLE`/`EXEMPT`), a push tool whose exit status is explicitly **not** parity, and a constitution-latest verifier; exit 2 = cannot determine, never a pass | — |
| every **M** | Amber | Maintainability evidence is the review discipline (Opus-xhigh, iterate-to-GO) and the changelog trail; it is not a measured complexity/coverage figure, and `CON-647` shows the readiness gauge does not measure it | a recorded complexity/coverage measurement with a ratchet |
| every **Doc** = G | G | 1 228 script companion guides, 51 guides, 37 FAQs, 16 manual files, 16 diagram documents covering the four §11.4.258 classes, the `docs/README.md` map, and **measured 0 orphans across 1 870 documents** by `scripts/testing/doc_reachability_report.py` | — |

**Cells deliberately marked N/A.** A governance repository has no user population, so this document
records **no crash-free-users metric and no §11.4.260(B)(2) crash-derived release gate for the repository
as a whole**; that requirement binds the three long-running services (scheduled-work, codegraph MCP,
lumen MCP) and is tracked, not waved away, in `CON-646`. `[VERIFIED]` for the absence; `N/A` for the
repository-level metric, with this reason recorded rather than a blank.

## 6. Aggregate verdict, and what blocks a production label

**What the README `readiness` badge does and does not measure (CON-707).** The README badge is derived by
`scripts/badges/compute_badges.sh` from the eight *artifact-consistency* inputs only — version state,
the `Constitution.md`→index→catalog source digest, anchor/group counts, gate pairing, mutation-test
count, submodule linkage and twin freshness. A green `readiness` badge therefore means **every derived
artifact is internally consistent**, NOT that this tracker is green: this document measures ten
§11.4.260 invariants per component, and the badge does not consume it. Measured 2026-12-05 (CON-707):
the badge said `blocked` only because two source digests were stale and the twins uncommitted;
regenerating them turned it green while this tracker's verdict is unchanged. The gap where an
artifact-consistency gauge reads as a production verdict is exactly what `CON-647` tracks, and the badge
is **not** claimed to be evidence of production readiness until that gate lands.

**The tree is not production-ready.** Not because the components are bad — a large amount of the
engineering here is genuinely strong, and the strongest cells above (full-suite hermeticity, badge
self-validation, upstream parity read-back, issue-sync chaos suite, workable-items SSoT) are green on
real evidence — but because four of the ten invariants are red somewhere that matters, and the release
engine itself refuses the label:

1. **Testability — no retest for this commit** (`CON-642`, `CON-642`-blocking). Four consecutive
   PROVISIONAL pre-releases with the last recorded default-tier run at `FAIL (40 unexplained …)` on an
   older base; a waiver (`W-v73.4-01`) covering v73.4 expires **2026-12-18** end of day UTC.
2. **Deployability — two boot paths that cannot boot on a fresh clone**: the scheduled-work MCP binary
   (`CON-643`) and every hook being unregistered (`CON-645`), plus 0 of 27 submodules initialised with
   no capability-level report (`CON-644`).
3. **Security — the installer executes a network-fetched script with no digest pin** (`CON-650`), and
   the scanner capability is absent (`§5`).
4. **Functional completeness of the decision layer** — declared wired, in fact unavailable because its
   two required submodules are absent (`CON-644`, `CON-646`).

A `--production` label additionally requires the §11.4.40 retest record **and** the §11.4.185 manual-QA
record; neither exists (`ls docs/qa/release-evidence` → no such directory). `[VERIFIED]`

## 7. Maintenance contract

- Every row is reviewed whenever the component's own gate or test set changes.
- A cell may move to **G** only with the evidence pointer written into §5 in the same commit.
- A green cell whose evidence later disappears moves back; a stale tracker is a §11.4.261 finding.
- `CON-647` tracks the missing machine gate that would make this document load-bearing rather than
  advisory: without it, this file is honesty that nothing enforces — which is the failure mode §11.4.205
  names.
