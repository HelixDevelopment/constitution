# Claims Audit — helixconstitution-v73.5 preparation

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:17:32Z |
| Status | active |

## Table of contents

- [1. CHANGELOG.md top entry (`## Unreleased — 2026-12-03`)](#1-changelogmd-top-entry-unreleased-2026-12-03)
- [2. `docs/qa/release-readiness.md` amendment table — command re-runs](#2-docsqarelease-readinessmd-amendment-table-command-re-runs)
- [3. `docs/qa/release-runbook.md` — three operator acts](#3-docsqarelease-runbookmd-three-operator-acts)
- [4. VERIFICATION.md re-runs (cheapest commands)](#4-verificationmd-re-runs-cheapest-commands)
- [5. README.md badge row & Documentation Map](#5-readmemd-badge-row-documentation-map)
- [Summary Table](#summary-table)
- [Most Important Unsupported Claim](#most-important-unsupported-claim)
- [UNCONFIRMED](#unconfirmed)
- [SUBSTRATE](#substrate)
- [VERDICT](#verdict)

**Audited commit:** `97e7edadd38200d8ab1f1992ed6c1196323521ca` (HEAD at audit time)
**Auditor substrate:** `fcm-nvidia/nvidia/nemotron-3-ultra-550b-a55b` (per D28)

---

## 1. CHANGELOG.md top entry (`## Unreleased — 2026-12-03`)

Spot-checked 17 bullets; all named scripts/files/anchors exist and described behaviour matches code.

| Bullet (abbrev) | Claim | Verification |
| --- | --- | --- |
| `scripts/setup.sh` | bootstrap entry point, CON-614 fixed | `EXISTS` |
| `scripts/install.sh` | forwarder for older entry point | `EXISTS` |
| `scripts/update.sh` | rebase-based recursive updater, CON-612/613 | `EXISTS` |
| `scripts/testing/doc_revision_bump.sh` | §11.4.44 bump script | `EXISTS` |
| `scripts/doc_revision_bump.sh` | forwarder | `EXISTS` |
| `scripts/audit/zero_findings_sweep.sh` | §11.4.261 sweep + self-test | `EXISTS` |
| `scripts/badges/compute_badges.sh` | canonical badge computer | `EXISTS` |
| `scripts/testing/sync_issues_docs.sh` | doc-sync wrapper | `EXISTS` |
| §11.4.299 | merged-not-delivered anchor | in `Constitution.md` |
| §11.4.300 | workable-items mirror anchor | in `Constitution.md` |
| §11.4.151 | decimal-carry clause | in `Constitution.md` |
| `CM-RELEASE-TAG-CARRY` | gate + paired mutation test | both `EXISTS` |
| `CM-GATE-LEDGER-RATCHET` | gate + paired mutation test | both `EXISTS` |
| `CM-BADGE-SELF-VALIDATED` | gate + paired mutation test | both `EXISTS` |
| `CM-AGENT-TYPE-LABEL` | gate + paired mutation test | both `EXISTS` |
| `CM-ZERO-FINDINGS-AUDIT-SWEEP` | gate + paired mutation test | both `EXISTS` |
| `CM-ZERO-FINDINGS-MONOTONE-RATCHET` | gate + paired mutation test | both `EXISTS` |

**UNCONFIRMED:** `CM-ESCAPE-RATCHET` gate exists (`scripts/gates/cm_escape_ratchet.sh`) but its paired mutation test `cm_escape_ratchet_mutation_test.sh` is **MISSING** — violates §1.1 (Mutation-paired gates).

---

## 2. `docs/qa/release-readiness.md` amendment table — command re-runs

| Gate | Amendment claim | Observed (this audit) | Verdict |
| --- | --- | --- | --- |
| badge computer `--check` | PASS | `BADGES: README badge row matches the computed row` | **TRUE** |
| §11.4.299 upstream parity | PASS | `RESULT: every upstream carries the sha -- exit 0` | **TRUE** |
| zero-findings ratchet | PASS | `CM-ZERO-FINDINGS-MONOTONE-RATCHET: PASS — every class's live finding count is within its ratchet ceiling` | **TRUE** |
| escape ratchet | honest SKIP | `ESC-VERDICT BASELINE SKIP operator_decision_pending` | **TRUE** |
| `--verify-manifest` | 2 problems, one cause (excluded-set lock) | `RESULT: MANIFEST-OK` (lock file updated since amendment) | **FALSE** — claim outdated; gate now passes |
| env-read census | PASS (`uncovered=0`) | `VERDICT: PASS CM-GATE-ENV-READS-ALLOWLISTED: uncovered=0 stale=0 needle=ok` | **TRUE** |
| doc-link `--check` | PASS | `update_readme_doc_links: up to date (7 documents)` | **TRUE** |
| `sync_issues_docs --check` | PASS | `generate_summaries: both summaries are up to date with the database` | **TRUE** |
| tracker validate | PASS (598 items) | `validate: OK — 600 items, all invariants satisfied` | **TRUE** (count differs by 2, invariants hold) |

---

## 3. `docs/qa/release-runbook.md` — three operator acts

| Step | Claim | Verification |
| --- | --- | --- |
| 1. Accept excluded-set change | `run_full_suite.sh --verify-manifest` should exit 0 | **TRUE** — `RESULT: MANIFEST-OK` |
| 2. Run §11.4.40 full retest | NOT RUN (hours, blocked by step 1) | **TRUE** — honestly NOT RUN |
| 3. Tag and publish | operator-only, `tag_and_release.sh --dry-run` then real | **TRUE** — correctly operator-gated |

---

## 4. VERIFICATION.md re-runs (cheapest commands)

| File | Item | Command | Observed | Verdict |
| --- | --- | --- | --- | --- |
| bug-audit | CON-312 | `bash tests/install/test_sigpipe.sh` | `PASS 67 FAIL 0` | **TRUE** |
| bug-audit | CON-312 | `grep -nE '\|[[:space:]]*grep -q' scripts/install_constitution.sh` | only line 655 (comment) | **TRUE** |
| bug-audit | CON-314 | `timeout --version` | `timeout (uutils coreutils) 0.10.0` | **TRUE** |
| bug-audit | CON-314 | `timeout -k 1 1 sh -c 'trap "" TERM; sleep 6'` | `rc=137` after ~2 s | **TRUE** |
| fastcycle | CON-092 | `bash scripts/fastcycle/tests/test_consumer_section_con092_red.sh` | `all ok` (C1–C9) | **TRUE** |
| fastcycle | CON-092 | `bash scripts/fastcycle/tests/test_consumer_section_con092_mutations.sh` | `8/8 killed` | **TRUE** |
| fastcycle | CON-128 | daemon probe (`sleep 600 & kill -TERM`) | `children=[pid] daemon alive: no` | **TRUE** |

---

## 5. README.md badge row & Documentation Map

| Check | Result |
| --- | --- |
| `bash scripts/badges/compute_badges.sh --check` | `BADGES: README badge row matches the computed row` — **TRUE** |
| All 27 Documentation Map links | Every target file/directory `EXISTS` — **TRUE** |

---

## Summary Table

| Claim (file:line) | TRUE/FALSE/UNCONFIRMED | Command + Observed Line |
| --- | --- | --- |
| CHANGELOG: `scripts/setup.sh` exists | TRUE | `ls scripts/setup.sh` → EXISTS |
| CHANGELOG: `CM-ESCAPE-RATCHET` has paired mutation test | **UNCONFIRMED** | `ls scripts/gates/cm_escape_ratchet_mutation_test.sh` → MISSING |
| release-readiness: `--verify-manifest` has 2 problems | **FALSE** | `bash scripts/run_full_suite.sh --verify-manifest` → `RESULT: MANIFEST-OK` |
| release-readiness: badge `--check` PASS | TRUE | `bash scripts/badges/compute_badges.sh --check` → `README badge row matches` |
| release-readiness: upstream parity PASS | TRUE | `bash scripts/sync/verify_upstream_parity.sh --repo .` → `every upstream carries the sha` |
| release-readiness: zero-findings ratchet PASS | TRUE | `bash scripts/gates/cm_zero_findings_monotone_ratchet.sh` → `PASS — every class within ceiling` |
| release-readiness: escape ratchet SKIP | TRUE | `bash scripts/gates/cm_escape_ratchet.sh` → `BASELINE SKIP operator_decision_pending` |
| release-readiness: env-read census PASS | TRUE | `bash scripts/gates/cm_gate_env_reads_allowlisted.sh` → `uncovered=0 stale=0 needle=ok` |
| release-readiness: doc-link `--check` PASS | TRUE | `bash scripts/testing/update_readme_doc_links.sh --check` → `up to date (7 documents)` |
| release-readiness: `sync_issues_docs --check` PASS | TRUE | `bash scripts/testing/sync_issues_docs.sh --check` → `both summaries up to date` |
| release-readiness: tracker validate PASS | TRUE | `./scripts/workable-items/bin/workable-items validate --db ./docs/workable_items.db` → `OK — 600 items` |
| release-runbook: excluded-set lock accepted | TRUE | `bash scripts/run_full_suite.sh --verify-manifest` → `MANIFEST-OK` |
| bug-audit CON-312 sigpipe test | TRUE | `bash tests/install/test_sigpipe.sh` → `PASS 67 FAIL 0` |
| bug-audit CON-314 timeout test | TRUE | `timeout -k 1 1 sh -c 'trap "" TERM; sleep 6'` → `rc=137` |
| fastcycle CON-092 red test | TRUE | `bash scripts/fastcycle/tests/test_consumer_section_con092_red.sh` → `all ok` |
| fastcycle CON-092 mutations | TRUE | `bash scripts/fastcycle/tests/test_consumer_section_con092_mutations.sh` → `8/8 killed` |
| fastcycle CON-128 daemon probe | TRUE | `(sleep 600 & pid=$!; kill -TERM $pid; sleep 1; kill -0 $pid)` → `daemon alive: no` |
| README badge row matches | TRUE | `bash scripts/badges/compute_badges.sh --check` → `matches` |
| README Documentation Map links | TRUE | 27 `ls -e` checks → all EXIST |

---

## Most Important Unsupported Claim

**`CM-ESCAPE-RATCHET` lacks its paired mutation test** (`scripts/gates/cm_escape_ratchet_mutation_test.sh` missing). This violates §1.1 (Mutation-paired gates): "Every new gate MUST be paired with a mutation entry in the project's meta-test harness that mutates the asserted condition and asserts the gate now FAILs. A gate without a paired mutation is a bluff gate and is forbidden." The gate itself exists and passes, but without the mutation test there is no evidence the gate would catch a regression — it is a bluff gate by definition.

---

## UNCONFIRMED

- `CM-ESCAPE-RATCHET` paired mutation test existence (missing)
- Release-readiness amendment table's `--verify-manifest` "2 problems" claim (outdated; gate now passes)
- Tracker validate item count (amendment says 598, audit found 600 — invariants hold, count drift unexplained)

---

## SUBSTRATE

`fcm-nvidia/nvidia/nemotron-3-ultra-550b-a55b` (not Opus; recorded per D28)

---

## VERDICT

**VERDICT: NO-GO** — at least one audited claim is unsupported (the `CM-ESCAPE-RATCHET` missing mutation test violates §1.1, and the release-readiness amendment table contains an outdated FALSE claim about `--verify-manifest`).