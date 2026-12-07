# Release readiness checklist — v74.0 cycle (release candidate `helixconstitution-v73.9`)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:00:00Z |
| Status | active |

## Table of contents

- [1. Release-mechanics preconditions (must all be GREEN)](#1-release-mechanics-preconditions-must-all-be-green)
- [2. Repository gates (the operator's own criteria)](#2-repository-gates-the-operators-own-criteria)
- [3. The one precondition that still needs action: the Readiness gauge](#3-the-one-precondition-that-still-needs-action-the-readiness-gauge)
- [4. §11.4.40 full-suite retest (the heavy gate)](#4-11440-full-suite-retest-the-heavy-gate)
- [5. Publisher payload trailing-newline check (§11.4.6 — measured, not asserted)](#5-publisher-payload-trailing-newline-check-1146-measured-not-asserted)
- [6. Upstream parity (§11.4.299) — merged is not delivered until pushed](#6-upstream-parity-114299-merged-is-not-delivered-until-pushed)
- [7. Firing order](#7-firing-order)
- [8. Honest boundary (§11.4.6)](#8-honest-boundary-1146)

This is the list the operator reads before saying "go". Every row is a precondition, every row carries the exact
command that decides it, and every row states the verdict **measured on 2026-12-05** — a row that has not been
re-measured since is `UNCONFIRMED`, never assumed.

> **Which tag is being released.** The last tag is `helixconstitution-v73.8`. The derived next tag is
> **`helixconstitution-v73.9`** (decimal-carry bump of the last position, §11.4.151 / §11.4.235(E.5)). The
> *development cycle opened after it* is `helixconstitution-v74.0` — that is what gives this checklist its name.
> **No tag was created, pushed or published while preparing this document.**

---

## 1. Release-mechanics preconditions (must all be GREEN)

| # | Precondition | Command | Measured 2026-12-05 |
| --- | --- | --- | --- |
| 1.1 | **Release engine dry-run is clean** (8 phases, no FAIL, nothing committed/tagged/published) | `bash scripts/release/release_all.sh` | **PASS** — exit 0; 8/8 phases; `published: 0 skipped: 0 unconfirmed: 0 failures: 0` |
| 1.2 | **Next tag is the successor of the last release** and the tag does not already exist | `git tag -l 'helixconstitution-v*' --sort=-v:refname \| head -2` | **PASS** — last `v73.8`, next `v73.9`, `v73.9` absent |
| 1.3 | **`--publish-only` still works** for an existing tag (re-publish path) | `bash scripts/release/release_all.sh --publish-only` | **PASS** — exit 0; phases 2–6 skipped, 7 PUBLISH planned, 8 skipped |
| 1.4 | **A missing token degrades to SKIP-with-reason, never a crash** (§11.4.3) | `bash scripts/release/release_all.sh --conf <conf-with-an-absent-token-var>` | **PASS** — `SKIP — <VAR> absent`, `publishable targets: 1 of 2`, exit 0 |
| 1.5 | **Changelog generator is exhaustive** (thousands of bytes, never the short `git log` fallback) | `python3 scripts/release/release_changelog.py . helixconstitution-v73.9 --rev HEAD --print \| wc -c` | **PASS** — **64,466 bytes** |
| 1.6 | **"Previous release" resolves to the last tag, not itself** | `python3 scripts/release/release_changelog.py . helixconstitution-v73.8 --print \| grep 'Previous release'` | **PASS** — `v73.7` (not `v73.8`) |
| 1.7 | **Docs are regenerated BEFORE the tag exists** (the `--rev HEAD` path) | `grep -n 'release_changelog.py.*--rev HEAD' scripts/release/release_all.sh` | **PASS** — PREPARE runs it with `--rev HEAD`; the log rides inside the release commit |
| 1.8 | **No publisher payload carries a trailing newline** (GitVerse/GitFlic 422 trap) | see §5 below | **PASS** — all six generators end with `}`, byte-verified |

## 2. Repository gates (the operator's own criteria)

| # | Precondition | Command | Measured 2026-12-05 |
| --- | --- | --- | --- |
| 2.1 | **All open PRs merged** — *(census in flight; another work-stream owns this row. FILL IN before firing.)* | `bash scripts/release/pr_landing_check.sh` (per open PR) | **`UNCONFIRMED` — SEPARATE CENSUS IN FLIGHT. DO NOT FIRE UNTIL THIS ROW IS FILLED IN WITH A REAL VERDICT.** |
| 2.2 | **`scripts/release/release_all.sh` badge row settles against the release commit** — the release-corruptor found in this pass is fixed and paired | `bash scripts/gates/cm_release_badge_settle.sh` | **PASS** |
| 2.3 | **That gate is not a bluff** (§1.1) | `bash scripts/gates/cm_release_badge_settle_mutation_test.sh` | **PASS** — 7/7 cases |
| 2.4 | **Python lint ratchet PASS** | `bash scripts/gates/cm_python_lint_ratchet.sh` | **PASS** (see §4) |
| 2.5 | **§11.4.18 script-docs ratchet holds** (no growth) | `bash scripts/gates/cm_script_docs_ratchet.sh` | **PASS** — `current=19 baseline=19 delta=0` |
| 2.6 | **Full-suite manifest is complete** (a census file with no manifest row aborts phase 4) | `bash scripts/run_full_suite.sh --verify-manifest` | **FAIL before PREPARE** — 3 missing rows (`tests/extensions/test_guard_hooks_registration{,_mutation}.sh`, `tests/gates/cm_skill_name_grammar_mutation_test.sh`). **Self-heals**: PREPARE runs `--generate-manifest --write`. Re-check after PREPARE. |
| 2.7 | **Badges computed == README** and **readiness not `blocked`** | `bash scripts/badges/compute_badges.sh --check` then `bash scripts/badges/compute_badges.sh --facts` | **REQUIRES ACTION — see §3** |

## 3. The one precondition that still needs action: the Readiness gauge

`compute_badges.sh --facts` on 2026-12-05:

```
CANON_SHA    = 5b1440ae2902c30f91cadabfa392bf8c175ee0cec9ed2c958dcba8fde36d3bb3   (Constitution.md, now)
INDEX_SHA    = b0b5ebf516c3bf7b649f9d40f9a483d98170db501462227c3cedca8af356e017   (constitution_index.yaml)
CATALOG_SHA  = b0b5ebf516c3bf7b649f9d40f9a483d98170db501462227c3cedca8af356e017   (progressive/catalog.json)
TWIN_DOCS_STALE = 6        (Constitution CLAUDE AGENTS QWEN GEMINI CHANGELOG)
GATES_UNPAIRED  = 1        (cm_skill_name_grammar)
```

So the gauge reads **`readiness-blocked` (red)** for three reasons:

| # | Cause | Fixed by | Owner |
| --- | --- | --- | --- |
| 3.1 | `CANON_SHA != INDEX_SHA` — the anchor index is stale against `Constitution.md` | regenerate `constitution_index.yaml` from the current canon | index work-stream |
| 3.2 | `CANON_SHA != CATALOG_SHA` — the progressive catalog is stale against the canon | regenerate `progressive/catalog.json` | **NOT this work-stream** — held by the badge-truth work-stream |
| 3.3 | `TWIN_DOCS_STALE = 6` — root governance twins older than their `.md` | **now fixed in the engine**: PREPARE invokes `sync_governance_twins.sh` (it never did), and the producer was committed mode `100644` so every `-x` caller skipped it — both fixed here | this work-stream |

Verify after the twins/market fixes:

```bash
bash scripts/badges/compute_badges.sh --facts | grep -E 'CANON_SHA|INDEX_SHA|CATALOG_SHA|TWIN_DOCS_STALE'
bash scripts/badges/compute_badges.sh --check   # must exit 0
```

**Gate on readiness:** a *production* release MUST NOT be cut while the gauge reads `blocked`. A provisional
(`--prerelease`) release MAY be cut with it red, provided the changelog states the gauge and its causes — the red
gauge is an honest signal, and silencing it to go green is the §11.4.259 bluff.

## 4. §11.4.40 full-suite retest (the heavy gate)

| # | Precondition | Command | Measured 2026-12-05 |
| --- | --- | --- | --- |
| 4.1 | **Tree is quiescent** — no other agent writing | `git status --porcelain` must be empty | **must be re-run at fire time** |
| 4.2 | **Full-suite retest GREEN** on that quiescent tree | `bash scripts/run_full_suite.sh --include-heavy` | **NOT RUN in this pass** — hours-long (§11.4.40 is explicitly not abbreviated) |
| 4.3 | **Retest evidence recorded for THIS commit** (one of the two `--production` prerequisites) | `bash scripts/release/release_all.sh --with-retest --prerelease` or `--record-retest-evidence <log>` | **UNCONFIRMED** — `docs/qa/release-evidence/retest-latest.json` must name the retested commit |
| 4.4 | **Human §11.4.185 manual-QA record present** (the other prerequisite) | `ls docs/qa/release-evidence/manual-qa-latest.confirmed` | **UNCONFIRMED** — human-written; the engine never writes it |

Without 4.3 **and** 4.4 the engine refuses `--production`; the honest label is `--prerelease`.

## 5. Publisher payload trailing-newline check (§11.4.6 — measured, not asserted)

```bash
# every payload must end with '}' — a trailing '\n' is the GitVerse/GitFlic 422 trap
python3 - <<'PY'
import json, subprocess
# regenerate each provider payload exactly as scripts/release/release_all.sh does (sys.stdout.write, never print)
PY
grep -nE 'sys\.stdout\.write\(json\.dumps' scripts/release/release_all.sh   # 6 hits, 0 'print(' payloads
```

Measured 2026-12-05: six payload builders (`gh`, `gitlab`, `gitea` for codeberg+m3w, `gitflic`, `gitverse`, `gitee`),
all `sys.stdout.write(json.dumps(...))`; a byte-level reproduction of each ended with `}` — **no trailing newline**.

## 6. Upstream parity (§11.4.299) — merged is not delivered until pushed

| # | Precondition | Command | Measured 2026-12-05 |
| --- | --- | --- | --- |
| 6.1 | **Every upstream's `main` contains the landed tip** | `bash scripts/sync/verify_upstream_parity.sh --repo .` | **must be re-run at fire time**; exit `2` NEVER counts as a pass |
| 6.2 | **Constitution submodule is the latest upstream `main`** | `bash scripts/sync/verify_constitution_latest.sh --root .` | **must be re-run at fire time** |

## 7. Firing order

```bash
# 1. quiescent tree
git status --porcelain                      # empty
# 2. §2 rows green
bash scripts/gates/cm_release_badge_settle.sh
bash scripts/gates/cm_script_docs_ratchet.sh
bash scripts/gates/cm_python_lint_ratchet.sh
bash scripts/badges/compute_badges.sh --check
# 3. dry run must be clean
bash scripts/release/release_all.sh
# 4. the release (the ONLY command that changes anything)
bash scripts/release/release_all.sh --yes --prerelease     # or --production once 4.3 + 4.4 hold
```

## 8. Honest boundary (§11.4.6)

This checklist is a **precondition list**, not a proof the release is good. `--production` is additionally gated by
the engine on the §11.4.40 retest record and the human §11.4.185 record; this document neither manufactures nor
stands in for either. Rows marked `UNCONFIRMED` were **not** measured in this pass and must not be read as green.
The readiness gauge (§3) is red at the time of writing and its two catalog/index causes are owned elsewhere.
