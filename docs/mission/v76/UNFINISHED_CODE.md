# v76 — Unfinished-code inventory

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T11:23:03Z |
| Status | active |
| Status summary | Inventory only, nothing fixed. 19 class-(a) genuine unfinished implementations (2 of them release-blocking: the doc-integrity validator fails its own selfcheck, and §11.4.294(I) is unimplemented), 16 class-(b) legitimate test doubles, 5 class-(c) documentation mentions, 15 class-(d) deliberate/correct. 451 named gates remain registered deferrals. |

## Table of contents

- [1. Scope and method](#1-scope-and-method)
- [2. Counts](#2-counts)
- [3. Class (a) — genuine unfinished code](#3-class-a--genuine-unfinished-code)
- [4. Class (b) — legitimate test fixtures and doubles](#4-class-b--legitimate-test-fixtures-and-doubles)
- [5. Class (c) — documentation / detector mention only](#5-class-c--documentation--detector-mention-only)
- [6. Class (d) — already-correct deliberate](#6-class-d--already-correct-deliberate)
- [7. What this inventory does NOT cover](#7-what-this-inventory-does-not-cover)
- [8. §11.4.27 / §11.4.289 classification note](#8-11427--114289-classification-note)

## 1. Scope and method

Scope: `scripts/`, `plugins/`, `tests/` — 4,737 files. Excluded: `submodules/`, any
`node_modules/`, `.pi/`, `__pycache__/`, and the third-party trees (`scripts/lumen`'s
upstream Lumen is invoked, not vendored-in-scope; `submodules/` holds the third-party pins).

Patterns searched: `TODO`, `FIXME`, `XXX`, `HACK`, `not implemented`, `coming soon`,
`for now`, `placeholder`, `stub`, `dummy`, `unimplemented`, `panic("not`,
`raise NotImplementedError`, empty function bodies, dead code, and functions returning a
hardcoded value where real logic is implied.

Method, stated so the numbers are re-measurable:

1. Word-bounded marker grep over the three roots, then three filters removing (i) fixture
   and `testdata` trees, (ii) `test_`-prefixed and `_test`-suffixed files, (iii) non-code
   extensions (`md`, `txt`, `diff`, `json`, `yaml`, `tsv`, `csv`, `html`).
2. Line-level executable-position filter: a hit whose line begins `#`, `//` or `*` is a
   comment and was inspected separately from a hit in code position.
3. Empty bodies found by AST, not by regex: a Python pass that parses every `.py` under the
   three roots and reports `FunctionDef`/`AsyncFunctionDef` whose body is only a docstring,
   only `pass`, only `...`, or a single constant `return`. A bash scanner for `name() { }`
   bodies containing no executable statement (comments and `:` do not count).
4. Every hit was then opened and read in context before it was classified. Classification
   is the four-class scheme the task defines; the fifth thing the task asks for (an
   aggregate of "named but unimplemented" gates) is reported separately in
   [§3.2](#32-aggregate--451-named-gates-with-no-implementation-tracked-not-silent)
   because per-gate duplication would restate a registry that already exists.

Control needles (§11.4.273), because a census whose instrument is unproven reports nothing:

- Positive control: the token `cc_summarize_old_thinking`, known present in
  `scripts/token_efficiency/context_compactor.sh`, was found at 2 lines. The instrument
  sees.
- Negative control: the fabricated token `zzz-no-such-token-zzz` returned 0 files across
  the three roots. The instrument does not invent hits.

The machine-readable companion is [`unfinished_code.tsv`](unfinished_code.tsv)
(`path<TAB>line<TAB>pattern<TAB>class<TAB>what_is_missing`), 55 rows.

## 2. Counts

### 2.1 Raw hit counts by pattern (lines, after the word-boundary fix)

`XXX` was the one pattern needing a word boundary: unbounded, it matched 553 files of
hex ids, hashes and `xxxx` padding. Word-bounded, it is 41 lines of real hits.

| Pattern | Lines | Notes |
| --- | --- | --- |
| `TODO` (word-bounded) | 170 | 43 of them in one frozen Constitution snapshot fixture |
| `FIXME` | 45 | |
| `XXX` | 41 | 1 is a redacted ticket id (`BOB-XXX`), not a marker |
| `HACK` | 7 | all detector vocabulary or a planted fixture |
| `not implemented` / `unimplemented` / `NotImplementedError` / `panic("not` | 201 | the substantive vein — see §3 |
| `stub` / `dummy` | 392 code lines (193 in executable position) | 94 of the 193 are in `*_mutation_test.sh` harnesses |
| `placeholder` | 207 executable lines outside fixtures | 52 are detector vocabulary; the rest spot-checked as domain terms |
| `for now` | 36 | 34 in fixtures, 2 detector vocabulary; 0 real |
| `coming soon` | 0 | none in the tree |
| empty Python bodies | 17 | 5 `pass`-only, 4 `...`, 8 constant-return |
| empty shell function bodies | 3 | 1 is an awk brace false positive |
| Go files with `TODO`/`panic("not implemented")` | 0 of 203 `.go` files | |
| plugins JS/TS markers | 0 | all matches are the pruner's own "stub" replacement text (a feature) |

### 2.2 Hits per class

| Class | Meaning | Rows in TSV |
| --- | --- | --- |
| (a) | Genuine unfinished code — blocks a feature | **19** |
| (b) | Legitimate test fixture / intentional stub in a TEST ONLY | **16** |
| (c) | Documentation mention only | **5** |
| (d) | Already-correct deliberate | **15** |
| | **Total** | **55** |

Plus, not in the TSV as individual rows: **451** named `CM-*` gates registered as
`DEFERRED` ([§3.2](#32-aggregate--451-named-gates-with-no-implementation-tracked-not-silent)).

## 3. Class (a) — genuine unfinished code

### 3.1 The nineteen class-(a) findings, worst first

**A1 — the doc-integrity validator fails its own selfcheck. Release-blocking.**
`scripts/doc_integrity/wire/CM-DOC-INTEGRITY-VALIDATION.gate.sh:53`. Executed live:

```console
$ GOFLAGS=-mod=mod go run ./cmd/doc_integrity selfcheck   # in scripts/doc_integrity
rc=1
  [FAIL] golden-good                expected PASS got FAIL (8 findings)
  [FAIL] golden-bad/bad_dedup       expected rule DEDUP-02 not among findings
  [FAIL] golden-bad/bad_timeline    expected rule TIME-02 not among findings
  [FAIL] golden-bad/bad_crossdoc    expected rule XDOC-01 not among findings
  [OK  ] golden-bad/bad_integrity   ...
  [FAIL] golden-bad/bad_structural  expected rule STRUCT-02 not among findings
  [FAIL] golden-bad-negative-control expected PASS got FAIL (6 findings)
  ... 8 further FAILs ...
selfcheck FAIL — the validator itself is bluffing; release-blocker.
```

15 of 16 golden fixtures fail: the four golden-good fixtures produce findings they must not,
and four golden-bad fixtures do not produce the rule they were built to trigger. By
§11.4.107(10) an analyzer that fails its own golden set is itself the defect. This is the
single most serious item in the inventory because the module's whole purpose is to be the
oracle for document integrity.

**A2 — §11.4.294(I) is unimplemented, and the ratchet is holding the debt at 4.**
`scripts/gates/cm_state_tracker_mirror_baseline.txt:10` records it in the project's own
words: "the mirror engine `scripts/issue_sync/` exists and reports offline honestly, but it
emits NEITHER state description header, NEITHER state tag, and its content fingerprint does
not cover the two states at all — clause (I) is unimplemented. Therefore the state fields
never reach a mirrored issue." Invariants `X2`–`X5` are accepted-unmet. The mechanism is
tracked, but the capability is absent.

**A3–A6 — `context_compactor.sh` is four stubs and no compaction.**
`scripts/token_efficiency/context_compactor.sh` claims (§11.4.141 M7) to prune stale tool
results and old thinking. Measured:

| Line | Function | What it actually does |
| --- | --- | --- |
| 29 | `cc_should_compact` | reads `CC_CURRENT_TURN` (default `0`) and compares to a threshold; nothing measures context |
| 42 | `cc_prune_stale_results` | `echo "Prune results before turn $prune_before"` — prunes nothing |
| 55 | `cc_summarize_old_thinking` | `echo "Old thinking blocks summarized to key decisions only"` — a hardcoded claim of work instead of the work |
| 62 | `cc_preserve_governance` | `:` with a comment that it is a "documented invariant"; called from nowhere |

Zero tests reference any `cc_*` function (`grep` over `*.sh` and `*.py` finds only the
defining file), and nothing sources the library.

**A7 — the compactor's own guide asserts a capability the code does not contain.**
`docs/scripts/context_compactor.md:20` states "§11.4.141 M7 implementation. Prunes stale
tool-results and old thinking from long sessions", and its functions table says "Compress
old thinking blocks". This is the doc-vs-code half of A3–A6 and the exact "returns a
hardcoded value where real logic is implied" shape the task asked for: the doc is the
claim, `cc_summarize_old_thinking` is the hardcoded value.

**A8–A9 — the doc-integrity seams were never wired.**
`scripts/doc_integrity/wire/CM-DOC-INTEGRITY-VALIDATION.gate.sh:60` (invariant iii) reports
`PENDING: export seam does not yet invoke doc_integrity_gate.sh`, and `:74` (iv+v) reports
`PENDING: consumer checkset not provided/found`. Measured independently: `grep -rn
doc_integrity_gate` over the whole tree finds **zero** invocations outside
`scripts/doc_integrity/` and `docs/`; `scripts/testing/sync_all_markdown_exports.sh`,
`scripts/commit_all.sh` and `.docs_chain/contexts/` contain no reference at all.
`scripts/doc_integrity/NOTES_FOR_CONDUCTOR.md:76` names the same three seams as an open
TODO. A gate that is never invoked is the §11.4.205 "worse than nothing" state.

**A10–A14 — Speckit/fastcycle checkers with disclosed-unimplemented invariants.**

| Item | Location | Missing |
| --- | --- | --- |
| A10 | `scripts/fastcycle/verify/plan_struct_check.py:46, :128-131, :146, :316, :465, :476, :2654` | six separate invariants honestly disclosed as NOT implemented: the `research_passes` criterion, the CT-5 golden-good/bad/negative-control triple (self-described as "wholly unimplemented across all three review rounds"), heading-reformat and line-move detection, and the `EvidencePath ≥1 that exists` requirement for every cause |
| A11 | `scripts/fastcycle/gates/verdict_cache.py:87` | VC-003's admission rule ("only after ≥2 consecutive identical verdicts with identical canonical evidence hash") is a documented contract stub — the cache can admit on one verdict |
| A12 | `scripts/fastcycle/gates/flake_ledger.py:158` | the fast-lane-vs-blocking consumption of the flake verdict is not implemented and has no consumer in the tree: a verdict is produced that nothing reads at a seam |
| A13 | `scripts/fastcycle/cycle/cycle_report.py:147` | flag `BULK_WRITE` is not implemented; bulk-import rows are diverted to `excluded`/`exclusion_reason` |
| A14 | `scripts/fastcycle/context/anchor_citations.py:137` | R3-05 joint-ownership attribution: a commit scoped `fix(ATM-544/ATM-514/…)` credits neither item. The file records the measured loss — ATM-514 zero citations, **73 anchors dropped** |

**A15 — GHOST detection absent from the md↔DB sync gate.**
`scripts/gates/cm_workable_items_md_db_in_sync.sh:207` states "GHOST detection is
deliberately NOT implemented". The reason given is real (legacy `ATM-` ids beside `CON-`
ids, and the alias mapping belongs to §11.4.146(D3)), but the consequence is that a heading
in `Issues.md`/`Fixed.md` with no SSoT row is invisible to the gate that exists to detect
exactly that drift.

**A16 — the capability-challenge gate cannot resolve a node-id cell.**
`scripts/gates/cm_unchallenged_capability_blocks_release.sh:78`: node-id parsing
(`tests/x.py::TestA`) is not implemented, so such a cell FAILs `CHALLENGE_NOT_FOUND`
instead of resolving the file. A genuinely-challenged capability can therefore be reported
as unchallenged — a false positive that would block a release for the wrong reason.

**A17 — the dependency-adoption gate does not exist.**
`scripts/gates/lib/wiring_sweep_precondition.sh:18` delivered only the FR-021 ordering
precondition; the gate that consumes it (FR-013/FR-014/FR-020) is "a DIFFERENT stream's
deliverable and is deliberately NOT implemented here". Measured: nothing in the tree
sources this predicate, so the precondition currently guards nothing.

**A18 — release-asset upload does not exist.**
`scripts/forge/forge.sh:92`: `--asset` is refused with "--asset is not implemented yet
(release assets are a later phase)" and exit 2, and `tests/forge/test_forge_gitea.sh:174`
asserts that refusal (G13). This is the honest form of a class-(a) gap: the capability is
missing, the refusal is correct and tested, and nothing bluffs.

**A19 — the aggregate: 451 named gates with no implementation.**
Counted in the next section rather than as a per-gate row, because the registry already
enumerates them.

### 3.2 Aggregate — 451 named gates with no implementation (tracked, not silent)

`scripts/gates/gate_ledger_deferrals.tsv` carries **451** non-comment rows, each a named
`CM-*` gate with no executable implementation, registered as `DEFERRED` against a tracked
item. `scripts/gates/gate_ledger_baseline.txt` records the UNIMPLEMENTED count as **0**,
i.e. no gate name in the corpus is both unimplemented and undeferred (§11.4.227(A)
ratchet satisfied).

These are genuine unfinished implementations — 451 of them — but they are the *legal*
tracked state, and the TSV already enumerates them per gate. Duplicating them into a second
inventory would create exactly the divergent-registry problem §11.4.227 exists to prevent,
so this report cites the registry rather than restating it. `cm_workable_items_md_db_in_sync.sh`
(A15), `cm_unchallenged_capability_blocks_release.sh` (A16) and `wiring_sweep_precondition.sh`
(A17) are the three cases where the gate *file* exists but an invariant inside it does not —
the shape the deferral ledger cannot express, which is why they are class (a) rows here.

## 4. Class (b) — legitimate test fixtures and doubles

16 rows. Grouped:

| Group | Rows | Why it is (b) |
| --- | --- | --- |
| `log_message(self, *a): pass` sinks | `scripts/lumen/tests/fake_ollama.py:29`, `scripts/label-sync/adapters/tests/fake_openai.py:18`, `scripts/issue_sync/tests/test_transport_chaos.py:96`, `scripts/deepwiki/test_deepwiki.py:102`, `scripts/sync/robustness_checks.py:851` | deliberate silent logging in a loopback HTTP double. §11.4.27 legal: they are test doubles, and §11.4.289(C) legal for gate-logic/unit scope |
| fake response objects | `scripts/issue_sync/tests/test_adapters.py:226,228`, `test_review_fixes.py:341`, `tests_pipeline/test_pipeline.py:289` | constants returned by a double standing in for an HTTP reply in a unit test |
| stub gate sites and stub binaries | `scripts/gates/cm_rule_binds_to_seam.sh:363` (CM-STUB-ALPHA/BETA), `scripts/fastcycle/lib/fc_common.py:215` (sandbox honest-refusal binaries), 94 executable lines across `scripts/gates/*_mutation_test.sh` | mutation harnesses and sandbox PATH builders; they must contain stubs to prove a gate FAILs |
| planted markers | `scripts/gates/cm_unreferenced_gate_bound_or_retired.sh:471`, `scripts/audit/zero_findings_sweep.sh:1353`, `tests/audit/test_zero_findings_sweep.sh:495` | a `# TODO` / `HACK` written into a scratch fixture to prove the detector fires |
| frozen governance snapshot | `scripts/fastcycle/tests/fixtures/core_ondemand/baseline_lines_sorted.txt` (43 marker lines) | a sorted snapshot of real `Constitution.md` lines; every hit is governance prose captured verbatim (e.g. the §11.4.27 prohibition on "for now"), not code |

Two of these deserve a standing note rather than a clean (b):

- `scripts/sync/robustness_checks.py:851` — `_Auth401` and `with_401()` are a test double
  living in a **non-`tests/`** module. It is legal today only because no production path
  reaches it (invoked exclusively from this module's own in-file self-test at `:903` and
  `:935`). §11.4.27's spirit says it belongs in a test module; moving it is a cheap cleanup,
  not a defect.
- `scripts/lumen/tests/fake_ollama.py` and `scripts/label-sync/adapters/tests/fake_openai.py`
  serve the *external provider* leg while the real CLI/agent runs. Under §11.4.289(D) those
  legs are not live evidence: a PASS from either test proves the CLI/agent integration, never
  that real embeddings or a real model work. Both tests already carry control needles and
  honest SKIPs, so this is a labelling boundary, not a bluff.

## 5. Class (c) — documentation / detector mention only

5 rows, none of them code:

- `scripts/doc_integrity/NOTES_FOR_CONDUCTOR.md:15,76` — the conductor's own seam-wiring TODO
  list. Documentation *of* the class-(a) gap A7–A9.
- `scripts/constitution_ext/README.md:180` — states that materialising extension config into
  an agent configuration "belongs to E2/E4 and is not implemented here". Names a real gap (no
  E2/E4 materialiser exists in the tree) in prose only.
- `scripts/mechanical/README.md:213` — lists the mutation markers the residue scanner treats
  as residue.
- `scripts/audit/zero_findings_sweep.sh:1395` — a fixture whose body literally says "TODO:
  this is documentation prose, not code".
- `scripts/codegraph/codegraph_safe.sh:437` — `BOB-XXX` is a redacted ticket id in a
  provenance comment, not a marker. Reported so the count is honest, not because it is a
  finding.

## 6. Class (d) — already-correct deliberate

15 rows, all deliberate and correct, in three recognisable kinds:

**(i) Detector vocabulary — the code's job is to match the words.** A grep for `TODO` in a
scanner that looks for `TODO` is not unfinished work; it is the pattern. Files:
`scripts/audit/zero_findings_sweep.sh` (`:794`, `:829-840`),
`scripts/gates/cm_procedures_docs_present.sh:142`,
`scripts/gates/cm_architecture_diagram_present_accurate.sh:127`,
`scripts/gates/cm_summary_clarity_descriptions.sh:9`,
`scripts/gates/cm_release_toggle_tracked_expiry.sh:97,106`,
`scripts/hooks/credential_scan_lib.sh:170,194`,
`scripts/release/render_release_entry.py:87`,
`scripts/testing/generate_status_summary.py:211`,
`scripts/deps_manifest/helix_deps_manifest.py:61`, `scripts/pr/lib/preflight.sh:85`,
`scripts/action_prefix_lib.sh:370`, `scripts/full_suite/run_full_suite.py:3907`
(a TAP `# TODO` directive is not a failure).

**(ii) Honest, reasoned refusals.** `scripts/constitution_cmd/constitution_cmd.sh:275`
(`extensions update` is refused with the remedy named) and
`scripts/pr/lib/provider.sh:155,313-318` (`provider_unimplemented:<provider>`, exit 3 — the
closed-vocabulary refusal the provider dispatch surface is designed around).

**(iii) Correct intentional no-ops and protocol bodies.**
`scripts/issue_sync/adapters/base.py:113,115,117,125` (`Protocol` members — `...` is the
correct body), `:131` (`redirect_request` returns `None` to refuse following a redirect so the
auth header cannot travel to another origin), `:334,337` (`ensure_labels`/`list_comments`
returning `None` is the documented "this adapter cannot do this verb" signal in the
proven-capabilities design), and `scripts/post_update_hook.sh:258` (`cleanup() { :; }` — an
intentional no-op EXIT trap).

## 7. What this inventory does NOT cover

- **It does not fix anything.** Every finding is untouched; no file outside
  `docs/mission/v76/` was modified.
- **`submodules/` (24 third-party/own pins) was excluded** by scope. Own-org submodules are
  in-scope codebase per §11.4.28 and deserve their own pass.
- **"Function returning a hardcoded value where real logic is implied" was only partially
  mechanised.** The AST scan catches single-constant-return and empty bodies. It does not
  catch a multi-statement function whose return value ignores its inputs, and it does not
  catch a *gate* that always PASSes. The 451-row deferral ledger covers the
  named-but-absent half; a gate that is present but hollow is a different instrument
  (`CM-GATE-RECONCILED-NOT-FAKE-PASSED`, plus the 353 paired mutation tests, are that
  instrument) and was not re-audited here.
- **Dead code was not swept systematically.** Only the one dead item surfaced by the
  empty-body pass (`cc_preserve_governance`, A6) is reported.
- **HTML/PDF exports of this document were not regenerated.** The v74 and v75 mission
  directories carry no exports either; the doc-sync wave owns that.
- **Two suspected-unfinished areas were checked and cleared**, recorded so a later pass does
  not re-open them: `plugins/pi-context-pruner`'s "stub" is the textual replacement the
  pruner writes (a feature, not a placeholder), and `scripts/custody/guards/con513_*.sh`
  "placeholder" refers to the renderer defect it guards, not to placeholder code.

## 8. §11.4.27 / §11.4.289 classification note

§11.4.27 permits mocks, stubs, fakes and placeholders **only in unit tests**, and §11.4.289
requires every result labelled live to be served by the real thing. Applied to this
inventory:

- **No stub was found in production code acting as an implementation.** The near misses are
  listed honestly: `scripts/sync/robustness_checks.py:851` (a double in a non-test module,
  unreachable from production) and `context_compactor.sh` (not a stub *in* production, but a
  stub *as* the whole library — the more serious shape, A3–A6).
- **No non-unit test was found relying on a stub for its PASS** in a way that is mislabelled.
  The two provider doubles are unit/gate-logic scope and the tests around them carry control
  needles and honest SKIPs; the labelling caveat is recorded in §4 so a future reader does not
  cite them as live evidence.
- The three real §11.4.27-class defects are therefore A3–A6 (stubs passed off as an
  implementation, with documentation asserting the capability) and A1 (an oracle that fails
  its own golden set, which is the "faulty analyser" half of the same covenant).
