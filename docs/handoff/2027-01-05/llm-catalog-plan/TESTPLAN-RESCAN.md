# TESTPLAN-RESCAN — LLM Catalog: existence re-check + move detection

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Documentation only. Nothing here is implemented or run. Derived from REQ-RESCAN.md and RESEARCH3-SMB-IDENTITY.md (read 2026-12-31). Ids are placeholders `CON-PENDING-LC-RESCAN-n` (n = 1..13, from REQ-RESCAN §2); test-case ids `T-<TYPE>-nn` are plan-local. Author cannot read its own effort level.

## 0. Common rules (apply to every section)

- LIVE only (§11.4.289): real scanner binary, real catalog DB (a copy), real SMB hosts. Doubles only in Unit. Unavailable host/share = SKIP-with-reason (closed code `hardware_not_present` / `topology_unsupported` / `credentials_absent` naming the variable only), never a stand-in.
- Real-system setup, two classes:
  - **RO-REAL**: operator's real SMB hosts, strictly read-only (account has no write rights; scanner issues no write opcodes). Covers: present, reachability/inconclusive, idempotency, partial scope, existence re-check, naturally occurring drift. Credentials by env variable NAME only (Q9 pending).
  - **TJ-SHARE (PENDING OPERATOR DECISION, REQ-RESCAN §5.1)**: a throwaway real SMB share the test controls (create/move/delete there only, never on catalog hosts), ideally two shares on one host on different volumes plus a second host. Needed for every case marked `[TJ]`. **Without it every `[TJ]` case is SKIP-with-reason `topology_unsupported` + tracked item; none may be replaced by a mock.**
- N>=3 rule (§11.4.50): each case runs 3 times (cycle suites 10) against the same artifact fingerprint, same DB-copy snapshot, same share state; canonical result (verdict JSON with timestamps/run ids stripped) must be byte-identical; any divergence = FAIL.
- Control needles (§11.4.273), per share before judging: positive = sentinel file (known size, sha256, FileId) must be found with expected values; negative = fabricated path/hash must not be found and must not match a candidate. Needle missing => share BLIND => that share's items must come out `inconclusive`, never `missing`. Every "zero missing/zero moved" result cites its needle result.
- Paired mutation (§1.1) per case: a named defect injected into the scanner copy; the case MUST turn FAIL under it. Restore verified by sha256.
- Dangerous-path rule (§11.4.287): scratch deletes only via `safe_rm_rf`/`${VAR:?}` under an explicit `mktemp -d` root.
- Evidence artefact (all types), file `evidence/<type>/<case>/<run_id>.json`, machine-written by the harness, not the tester:
```
{ "schema":"lc-rescan-evidence/1", "run_id":"", "iteration":1, "case_id":"", "requirement_ids":["CON-PENDING-LC-RESCAN-n"],
  "artifact_fingerprint":{"binary_sha256":"","git_commit":"","db_schema_version":""},
  "polarity":"RED|GREEN", "exit_code":0, "verdict":"PASS|FAIL|SKIP|BLIND|ERROR", "skip_reason_code":null,
  "share_identity":[{"host":"","share":"","resolved_server_id":"","volume_id":"","reachable":true,"sentinel":{"found":true,"size":0,"sha256":"","file_id":""}}],
  "scan":{"scan_id":"","scope":"","started_at":"","finished_at":"","report_path":"","report_sha256":""},
  "items":[{"item_id":"","prior_state":"","state":"present|missing|moved|inconclusive","state_since":"","last_seen_at":"","last_checked_at":"",
            "old_location":"","new_location":"","evidence":{"method":"","host":"","share":"","path":"","result_code":""},
            "identity":{"size":0,"file_id":"","volume_id":"","sampled_hash":"","full_sha256":""},"candidates":[]}],
  "links":[{"link_id":"","target_item":"","resolves_to":"","resolves_ok":true}],
  "db_before_sha256":"","db_after_sha256":"","row_count_before":0,"row_count_after":0,
  "control_needles":{"positive":"found","negative":"absent"}, "mutation":{"id":"","expected":"FAIL","observed":""},
  "canonical_sha256":"", "evidence_files":[{"path":"","sha256":""}] }
```
Test-bank verdicts cite `canonical_sha256` across the 3 iterations; "all equal" is itself recorded as `{"identical_runs":3,"match":true}`.
- Contract for what counts as a wrongly-missing item: any item on a share whose sentinel was unreadable, or any item flagged `missing` while its file exists (checked by independent listing/sha256 outside the scanner).

## 1. Unit (doubles allowed here only; proves logic, not behaviour — never cited as live proof)

| Case | Given / When / Then | Mutation (must FAIL) |
|---|---|---|
| T-UNIT-01 state machine closed set (-2) | Given any transition input / When applied / Then result ∈ {present,missing,moved,inconclusive}; any other value rejected with error | allow a 5th value `unknown` |
| T-UNIT-02 transitions table (-2,-4) | Given prior states × outcomes / When transition fn runs / Then expected table incl. missing→present gives history event | skip history event on reappearance |
| T-UNIT-03 unreachable≠missing (-5) | Given check outcome {timeout, auth fail, partial listing, sentinel unreadable} / Then state inconclusive or prior kept with `check_failed`, never missing | map timeout→missing |
| T-UNIT-04 grace count (-5, Q5) | Given N=configured misses / When N-1 misses / Then not missing; Nth → missing | off-by-one on N |
| T-UNIT-05 id sentinels (RESEARCH3 §1) | Given FileId 0 or 0xFFFFFFFFFFFFFFFF / Then stored as null, never an identity | store 0 as id |
| T-UNIT-06 candidate matcher order | Given candidate set / Then order id→size+sampled→full sha256; move only after full-hash match | move on sampled hash alone |
| T-UNIT-07 ambiguity (-12) | Given 2 equal full-hash matches / Then missing + `move_candidates` of 2, no link rewrite | pick first candidate |
| T-UNIT-08 id reuse | Given same id, different size/hash / Then not a move | trust id alone |
| T-UNIT-09 volume change | Given VolumeId changed, FileIds same / Then content re-match path, not mass `moved` | ignore VolumeId |
| T-UNIT-10 link rewrite txn (-7,-8) | Given batch with injected failure on item k / Then all link rows unchanged, previous values recorded | commit partial batch |
| T-UNIT-11 no-delete (-3) | Given any state path / Then no DELETE statement issued on catalog rows (SQL-trace assertion) | add delete on missing |
| T-UNIT-12 scope filter (-9) | Given scope S / Then items outside S untouched, not counted as checked | check everything |
| T-UNIT-13 idempotency (-11) | Given scan applied twice on same input / Then second yields zero events | always append event |
| T-UNIT-14 report schema (-13) | Given results / Then report validates JSON schema, counts sum to item total | counts off by one |

Evidence: test-report JSON + per-test list + sha256; coverage via `go test -coverprofile`, floor 85% with RED-capable-test rule (§11.4.224).

## 2. Integration (real scanner + real DB copy + real SMB, RO-REAL)

| Case | Given / When / Then | Mutation |
|---|---|---|
| T-INT-01 recheck-all (-1) | Given DB copy with items on RO-REAL shares / When one scan / Then every item has `last_checked_at` ≥ scan start (also items not changed) | skip items whose mtime unchanged |
| T-INT-02 reachability gate (-5) | Given a share whose sentinel path is made unreadable by pointing config at a real share the account lacks rights on / When scan / Then its items `inconclusive`, rows unchanged, other shares judged | judge items without sentinel |
| T-INT-03 present evidence (-2) | Given present item / Then evidence record holds method, host, share, path, result code | drop evidence field |
| T-INT-04 read-only (security overlap) | When scan / Then packet audit shows zero write-class opcodes | scanner opens with write access |
| T-INT-05 idempotent (-11) | Given unchanged tree / When 2 scans / Then identical states, 0 new history events, 0 link changes | timestamp-driven state churn |
| T-INT-06 scope (-9) | When scan limited to share A / Then share B items' `last_checked_at` and states unchanged | scope ignored |
| T-INT-07 missing on reachable share `[TJ]` (-2,-3) | Given item whose file is deleted on TJ-SHARE / When scan x grace count / Then `missing`, row kept, history kept, `row_count_after ≥ before` | hard-delete row |
| T-INT-08 reappear `[TJ]` (-4) | Given missing item, file restored / Then `present`, history event | stays missing |
| T-INT-09 move within share `[TJ]` (-6) | Given file renamed to another folder (same volume) / Then `moved`, old+new location, id-based candidate confirmed by full sha256 | accept id without hash |
| T-INT-10 move across shares/hosts `[TJ]` (-6) | Given file copied to other share/host and removed / Then `moved` only via full sha256, location updated | match name only |
| T-INT-11 ambiguity `[TJ]` (-12) | Given two identical copies exist / Then no auto-move, `move_candidates` | guess |
| T-INT-12 id-reuse trap `[TJ]` | Given original deleted, different file created later reusing id / Then not `moved` | id equality = move |
| T-INT-13 link currency `[TJ]` (-7) | After move, resolve every link / Then all resolve to current location; link to missing item flagged | skip link update |
| T-INT-14 rollback `[TJ]` (-8) | Kill scanner mid-link-update / Then DB links equal pre-scan; `revert --scan-id` restores previous values | non-transactional write |
| T-INT-15 lock (-10) | Two scans same scope started together / Then second refused or waits; never both write | no lock |

Without TJ-SHARE: T-INT-07..14 = SKIP `topology_unsupported`; only natural drift on RO-REAL can be observed and is recorded as such (state stated, not hidden).

## 3. End-to-end

| Case | Given / When / Then | Mutation |
|---|---|---|
| T-E2E-01 full cycle RO-REAL | Given catalog populated from real shares / When full scan via public entry (CLI/API) / Then report counts + per-item states + link table; independent re-listing + sha256 outside scanner agrees for every item | scanner reports from stale cache |
| T-E2E-02 life cycle `[TJ]` | Script on TJ-SHARE: baseline scan → rename in folder → scan → move to other share → scan → delete → scan → restore → scan / Then states sequence present→moved→moved→missing→present, links resolve after each step, history ordered | drop one step's link update |
| T-E2E-03 offline share mid-life | Take TJ host offline (or RO-REAL share blocked by operator) / Then inconclusive, never missing; online again → prior truth restored without events | missing on offline |
| T-E2E-04 revert by scan id `[TJ]` (-8) | After T-E2E-02 step, revert / Then links equal pre-scan | revert no-op |

## 4. Full automation (unattended)

| Case | Given / When / Then | Mutation |
|---|---|---|
| T-AUTO-01 scheduled cycle (-13) | Given declared schedule (Q8) / When timer fires with no human step / Then scan runs, report written with sha256, run record with timestamps | schedule not wired |
| T-AUTO-02 alert on newly missing `[TJ]` | Given item newly missing / Then alert emitted on declared channel exactly once (idempotent across next scan) | alert every scan |
| T-AUTO-03 failed scan recorded | Kill scan / Then run record `FAILED`, no partial link state, next run recovers | silent success |
| T-AUTO-04 no overlap | Timer fires while previous scan running / Then refused and logged | overlap allowed |

## 5. Security

| Case | Given / When / Then | Mutation |
|---|---|---|
| T-SEC-01 read-only | Capture SMB opcodes during scan / Then zero CREATE-with-write, WRITE, SET_INFO, rename/delete | add a write open |
| T-SEC-02 secrets | Scan outputs/logs/reports/evidence with control-needled scanner (positive: planted canary string in a throwaway env value; negative: fabricated needle) / Then no credential value anywhere | log connection string |
| T-SEC-03 traversal | Share/path names containing `..`, `\`, absolute paths, UNC injection, over-long names (in catalog data and listings on TJ) / Then rejected/normalised, no access outside share root | skip normalisation |
| T-SEC-04 least privilege | Run with the minimal read account / Then scan succeeds; with an over-privileged account configured, startup warns/refuses per policy | accept any account |
| T-SEC-05 auth failure | Wrong password via env name / Then inconclusive + error class, no lockout loops (bounded retries) | retry unbounded |
| T-SEC-06 report integrity | Tamper report byte / Then sha256 check fails | no checksum |

## 6. Stress (real hosts, bounded by §12 limits)

| Case | Given / When / Then | Mutation |
|---|---|---|
| T-STR-01 large catalog | Given catalog of declared size S (RO-REAL listing scale, plus synthetic rows only as DB rows pointing at real files is NOT allowed; scale via real tree or TJ-generated files) / Then every item checked, counts equal expected, no rows lost | limit scan to first K items |
| T-STR-02 deep/wide tree `[TJ]` | Create deep and wide folders / Then all enumerated, correct states | depth cap |
| T-STR-03 many shares | Scan across all declared shares concurrently within thread budget / Then deterministic result | race loses a share |
| T-STR-04 bulk moves `[TJ]` | Move 1000 files across shares / Then all `moved`, none missing, links updated, ambiguous ones as candidates only | O(n²) timeout drops items |

Evidence adds resource figures (RAM, threads, SMB ops count); must stay inside §12.6/§12.12.

## 7. Chaos (faults on real systems; operator-arranged where it touches RO-REAL)

| Case | Fault / Then | Mutation |
|---|---|---|
| T-CHA-01 disconnect mid-scan | Drop network to host (firewall rule on scanner side) / Then affected items inconclusive, no `missing`, scan completes others, resume safe | treat error as absent |
| T-CHA-02 timeout storm | Add latency/loss on scanner side / Then inconclusive within bound, no hang | no timeout |
| T-CHA-03 auth revoked mid-scan `[TJ]` | Change TJ account password during scan / Then inconclusive | missing |
| T-CHA-04 DNS/host change | Point name at another host / Then resolved server id differs → volume/server change handled (content re-match), no mass `moved` | trust name |
| T-CHA-05 scanner killed during link txn `[TJ]` | SIGKILL (own pid only) / Then DB consistent, links unchanged or fully applied | partial apply |
| T-CHA-06 file moved during scan `[TJ]` (-10) | Race rename with scan, 10 attempts / Then each item old or new state, never half; result deterministic per attempt outcome | non-atomic update |
| T-CHA-07 partial listing | Directory listing truncated/errored / Then inconclusive for that dir's items | judge on partial |
| T-CHA-08 DB busy/locked | Hold a lock on DB copy / Then bounded wait then clean failure | corrupt on timeout |

## 8. Performance (declared budgets are operator DATA; none invented here)

| Case | Measures | Mutation |
|---|---|---|
| T-PERF-01 unchanged-scan cost | scan time + SMB ops/bytes per item when nothing changed; expect listing-only, zero content reads (RESEARCH3 §5.1 step 2) | hash every file every scan → budget breach FAIL |
| T-PERF-02 candidate path cost | bytes read per move confirmation (sampled + full hash, lazy/cached) | recompute full hash each scan |
| T-PERF-03 scaling curve | time vs item count at 3 sizes, N>=3 | quadratic step |
Evidence: timing table (median, p95), ops count, bytes read; budget file checked in; variance threshold recorded.

## 9. Benchmark (strategy comparison, fixed corpus)

T-BENCH-01: on a fixed real corpus (RO-REAL files, plus TJ copies/renames/edits/duplicates `[TJ]`), compare strategies file-id, size+mtime, size+sampled hash (offsets variants incl. middle samples), full sha256: accuracy (false positive/negative vs ground truth from full sha256 of the corpus), bytes read, time. Corpus manifest + golden ground truth written before the run. Result decides operator question 2 (REQ-RESCAN §5.2); sampled-hash collision rate is UNKNOWN until measured here. Mutation: swap ground-truth labels → comparator FAILs (comparator self-validated golden-good/bad/negative-control). N>=3 identical.

## 10. UI/UX (only if a catalog UI exists; Q3 pending → else SKIP `topology_unsupported`)

| Case | Given / When / Then | Mutation |
|---|---|---|
| T-UI-01 state display | Given items in each of 4 states / Then each screen row shows state, last checked, evidence reason; screenshots read via validated Vision (§11.4.277/.278) + accessibility tree, per-frame record | state shown wrong colour/label |
| T-UI-02 moved history | Item detail shows old→new location and scan id | omit old location |
| T-UI-03 flagged links | Link to missing item visibly flagged and not clickable-as-valid | shown as healthy |
| T-UI-04 inconclusive reason | Reason text for inconclusive (offline/auth/timeout) | generic "error" |
| T-UI-05 light+dark, no overlap/clip | screenshots both themes | overlap injected |
Expected-content spec written before the run; UI values compared with DB values by a mechanical comparator (consistency with backend).

## 11. Challenges (scripted scenario bank, each scored pass/fail with machine verdict)

CH-01 move in folder; CH-02 move across shares; CH-03 move across hosts; CH-04 rename; CH-05 delete; CH-06 delete+restore; CH-07 duplicate present (ambiguity); CH-08 share offline; CH-09 id reuse; CH-10 partial scan scope; CH-11 concurrent scan attempt; CH-12 abort+revert. Each: setup script (TJ only for mutating ones `[TJ]`, else SKIP), scan, assertion over DB+links+report, result JSON with the common schema, 3 identical runs, paired mutation = disable the feature the challenge targets.

## 12. HelixQA

Bank `lc-rescan-bank` (drivable surfaces only: API/CLI always; UI per Q3). Flows: trigger scan → read report → inspect item states → follow moved link → see flagged link → trigger revert. Vision reads (if UI) are valid only with fresh `llmctl require-validated <profile>` PASS under `LLMCTL_VALIDATE_STRICT=1`; otherwise those checks are `not_validated`. Expected-content spec precedes the run; oracle order: DB/API values > deterministic OCR > validated Vision. No skip flags; non-PASS outcomes limited to FAIL / not_validated / topology_unsupported / operator_attended / structurally_impossible / waived. Mutation: change a stored state in a DB copy → bank must FAIL.

## 13. Without a throwaway share — what still runs and what does not

- Runs on RO-REAL: all Unit; T-INT-01..06, 15; T-E2E-01, 03 (if operator arranges offline); T-AUTO-01, 03, 04; all Security except TJ-dependent traversal data; T-STR-01 (real scale), 03; T-CHA-01, 02, 04, 07, 08; T-PERF-01..03; T-BENCH-01 (real corpus, partial: no controlled moves); UI/HelixQA read-only flows.
- SKIP-with-reason `topology_unsupported` + tracked item (CON-PENDING-LC-RESCAN-*): every `[TJ]` case (T-INT-07..14, T-E2E-02/04, T-AUTO-02, T-STR-02/04, T-CHA-03/05/06, CH mutating bank entries, benchmark move/duplicate part).
- Consequence stated honestly: requirements -4, -6, -7, -8, -12 and the moved/missing halves of -2, -3, -10 have NO live proof without TJ-SHARE; only unit-level logic proof exists, and that never counts as verification (§11.4.289). They stay PROVISIONAL / not verified until the operator decides (REQ-RESCAN §5.1).

## 14. Requirement → case coverage

-1: T-INT-01, T-E2E-01 · -2: T-UNIT-01/02, T-INT-03 · -3: T-UNIT-11, T-INT-07 · -4: T-UNIT-02, T-INT-08 · -5: T-UNIT-03/04, T-INT-02, T-CHA-01 · -6: T-UNIT-06, T-INT-09/10, T-BENCH-01 · -7: T-INT-13 · -8: T-UNIT-10, T-INT-14, T-E2E-04, T-CHA-05 · -9: T-UNIT-12, T-INT-06 · -10: T-INT-15, T-CHA-06 · -11: T-UNIT-13, T-INT-05 · -12: T-UNIT-07, T-INT-11 · -13: T-UNIT-14, T-AUTO-01, T-SEC-06.

## 15. Open items for the operator (from REQ-RESCAN §5, restated for this plan)

TJ-SHARE yes/no and host (blocks all `[TJ]` live proof); identity strategy and thresholds (benchmark informs); auto-link on cross-host move; `moved-ambiguous` state; grace count; scan scope default; retention; schedule/alert channel; performance budgets; whether a UI exists (Q3).
