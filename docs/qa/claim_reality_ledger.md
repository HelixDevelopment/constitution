# Claim-vs-reality ledger (§11.4.266)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T12:45:05Z |
| Status | active |

## Table of contents

- [1. Why this ledger exists, and why it is keyed on CLAIMS](#1-why-this-ledger-exists-and-why-it-is-keyed-on-claims)
- [2. Advertised surfaces declared (§11.4.266(A), consumer DATA per §11.4.35)](#2-advertised-surfaces-declared-114266a-consumer-data-per-11435)
- [3. Schema](#3-schema)
  - [3.1 Status vocabulary](#31-status-vocabulary)
  - [3.2 The routing rule (§11.4.266(C)) — why typing is mandatory](#32-the-routing-rule-114266c-why-typing-is-mandatory)
- [4. The ledger](#4-the-ledger)
  - [4.1 Badge row (surface S1)](#41-badge-row-surface-s1)
  - [4.2 "Facts at a glance" table (surface S2)](#42-facts-at-a-glance-table-surface-s2)
  - [4.3 Install / update (surface S3)](#43-install-update-surface-s3)
  - [4.4 Progressive-disclosure layer (surface S4)](#44-progressive-disclosure-layer-surface-s4)
  - [4.5 Decision layer (surface S5)](#45-decision-layer-surface-s5)
  - [4.6 Tooling map and machinery (surface S6)](#46-tooling-map-and-machinery-surface-s6)
  - [4.7 Documentation, reachability and evidence (surface S9)](#47-documentation-reachability-and-evidence-surface-s9)
  - [4.8 Anchor-level mandates advertised on the README (surfaces S5, S7)](#48-anchor-level-mandates-advertised-on-the-readme-surfaces-s5-s7)
- [5. Findings, counted](#5-findings-counted)
  - [5.1 The release blockers (§11.4.266(D) — no passing challenge)](#51-the-release-blockers-114266d-no-passing-challenge)
  - [5.2 The single most valuable finding, stated plainly](#52-the-single-most-valuable-finding-stated-plainly)
  - [5.3 What is genuinely in good shape](#53-what-is-genuinely-in-good-shape)
- [6. Honest boundary (§11.4.6)](#6-honest-boundary-1146)
- [7. How to re-run every challenge](#7-how-to-re-run-every-challenge)
- [8. Open items and how they are tracked](#8-open-items-and-how-they-are-tracked)

**Measured at:** commit `7b259dd38c04` (`main`), in a clean isolated worktree of that commit.
**Mandate:** `Constitution.md` §11.4.266 — *"every advertised capability is a row with a Bluff type and a severity, and a capability with no passing challenge is a release blocker."*
**Challenge runner:** the exact command quoted in each row's **Challenge** column, run at the commit above. Every observed string below is copied from a real run, not reconstructed.

---

## 1. Why this ledger exists, and why it is keyed on CLAIMS

§11.4.25 (coverage ledger), §11.4.52 (autonomous-path column) and §11.4.169 (test-type column) all
enumerate from the **implementation** side: they list features the project already knows it has. A claim
with no implementing feature is therefore **invisible** to every one of them by construction.

This ledger enumerates from the opposite direction — from what this repository **advertises to a reader**.
A README row that names a script which does not exist, or a number that no longer matches the tree, is a
defect that only a claim-keyed instrument can see. §11.4.266 calls that the whole point of the keying.

The two keyings are complements (honest boundary, §11.4.6): this ledger proves that every **advertised**
capability has a passing challenge. It does **not** prove the challenge is strong (oracle strength stays
§11.4.245 / §11.4.107(10) / §1.1), does **not** prove a capability is bug-free (§11.4.118 remains), and
does **not** enumerate capabilities nobody advertised.

## 2. Advertised surfaces declared (§11.4.266(A), consumer DATA per §11.4.35)

| # | Surface | Path | In scope because |
| --- | --- | --- | --- |
| S1 | README badge row | `README.md` line 3 | §11.4.259 badge assertions, at the reader's first visual position |
| S2 | README "Facts at a glance" table | `README.md` §"Facts at a glance" | countable claims in prose, presented as machine-derived |
| S3 | README install/update section | `README.md` §"Install / update with one command" | user-facing entry point; names scripts, flags and exit codes |
| S4 | README progressive-disclosure section | `README.md` §"Progressive-disclosure layer" | claims measured token numbers and a verifier set |
| S5 | README decision-layer section | `README.md` §"Decision layer (Jev)" | names scripts and gates |
| S6 | README tooling map | `README.md` §"Tooling map" | a path map the reader is told to navigate by |
| S7 | README verification section | `README.md` §"Verification" | presents commands as the proof of the above |
| S8 | README multi-upstream / versioning | `README.md` §"Multi-upstream topology", §"Versioning and releases" | release identity and push topology |
| S9 | README Documentation Map + component trios | `README.md` §"Documentation Map" | §11.4.212 entry point, §11.4.257 manual/guide/FAQ trios |

Not in scope for this revision, stated rather than silently omitted (§11.4.6): `CHANGELOG.md` release
bullets (audited separately in `docs/qa/reviews-2026-12-04/C-claims-audit.md`), the §11.4.254 capability
matrix (this repository ships no such matrix file — see CRL-060), and marketing copy (none in tree).

## 3. Schema

| Column | Meaning |
| --- | --- |
| **ID** | `CRL-NNN`, stable, never renumbered (§11.4.54 discipline applied to ledger rows) |
| **Claim** | the capaability as the reader reads it, quoted from the advertising surface |
| **Surface** | which declared surface above carries it |
| **Implemented?** | the implementing artefact path, or `—` when there is none |
| **Challenge** | the check that proves it, quoted verbatim and re-runnable |
| **Status** | `PROVEN` · `STALE` · `FALSE` · `UNVERIFIED` · `DISCLOSED` · `OPEN-DEBT` |
| **Bluff type** | one member of §11.4.266(B)'s closed seven-member set, or `none` |
| **Severity** | `BLOCKER` · `HIGH` · `MEDIUM` · `LOW` (consumer DATA; §11.4.266 states no scale) |
| **Notes** | the honest qualification — what the challenge does and does not prove |

### 3.1 Status vocabulary

| Status | Definition |
| --- | --- |
| `PROVEN` | The challenge was **run at this commit** and passed, or the claim is a path/entity claim and the artefact is present and matches. |
| `STALE` | The claim is a countable number in prose that **no longer equals** the measured value. |
| `FALSE` | The claim names an artefact that **does not exist**, or asserts a check passes that **fails**. |
| `UNVERIFIED` | The challenge could not be executed in this environment. The reason is named. Never a pass (§11.4.3 / §11.4.6). |
| `DISCLOSED` | The README itself already states the limitation or failure. Not a bluff — an honest boundary the anchor permits. |
| `OPEN-DEBT` | The mandate exists, the enforcement does not, and the absence is tracked rather than hidden (§11.4.197 / §11.4.227). |

**Why `none` appears in the Bluff-type column.** A row that is `PROVEN`, or that is an honestly-recorded
environment gap, is **not a bluff** — typing it with one of the seven members would be a lie, and
§11.4.266(B) forbids an invented type. So those rows carry `none`. This is deliberate and it has a
consequence: the shipped `CM-LEDGER-ROW-TYPED-FROM-CLOSED-VOCABULARY` gate rejects both `none` and a
blank type (measured, CRL-074), so this full ledger cannot pass that gate as it stands today. Both facts
are recorded rather than reconciled by editing this column into something untrue.

### 3.2 The routing rule (§11.4.266(C)) — why typing is mandatory

The type is not a label, it is a **routing key** to the anchor that already owns the counter-gate. A
finding reaches its counter mechanically instead of by recall. This ledger **cites** those counters; it
does not restate them.

| Bluff type (closed set) | Counter owned by | Remediation shape, every time |
| --- | --- | --- |
| `green-but-broken` | §11.4.108 (four-layer, RUNTIME-ON-CLEAN-TARGET) + §11.4.262 | re-run the failing layer at the candidate fingerprint; a green badge over a red check is the finding |
| `coverage-theater` | §1.1 paired mutation + §11.4.224(C) | land the failing gate, or the metric is prose |
| `rubber-stamp-verified` | §11.4.146(D3) status custody + §11.4.240 + §11.4.249 | verdict must be written by a verifier that is not the producer |
| `stubbed-core` | §11.4.27 (no-fakes-beyond-unit) + §11.4.254 | add the challenge that fails against a no-op stub |
| `doc-vs-code-drift` | §11.4.106 + §11.4.186 + §11.4.227 | derive the number from the tree, or gate it |
| `config-present-but-unwired` | §11.4.124 + §11.4.196(F) | prove the flagship path is reached, not merely configured |
| `byte-identical-fork` | §11.4.251 | name the axis where it differs, or collapse to one copy + data pack |
| `none` | — | nothing to route; the row is either proven or an honestly-recorded environment gap |

**(D) the release-blocking rule, verbatim and unqualified.** *"a capability with no passing challenge is
a release blocker."* A row whose challenge is absent, never executed, or executed only against a stale
artifact fingerprint blocks exactly as a **failing** challenge does (§11.4.135 / §11.4.236
absence-blocks-as-FAIL, applied to the claim side). That is why §3.3 lists the blockers as a separate,
unsoftened set.

---

## 4. The ledger

### 4.1 Badge row (surface S1)

| ID | Claim | Surface | Implemented? | Challenge | Status | Bluff type | Severity | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| CRL-001 | `version-v73.8` | S1 | `CHANGELOG.md` head heading | `bash scripts/badges/compute_badges.sh --facts` → `VERSION=helixconstitution-v73.8 VERSION_STATE=released`; `git tag --list 'helixconstitution-v73.8'` → present | PROVEN | none | — | Badge is recomputed by `--check`, not hand-edited |
| CRL-002 | `anchors-312` | S1 | `constitution_index.yaml`, `groups/` | `compute_badges.sh --facts` → `INDEX_ANCHORS=312` | PROVEN | none | — | Machine-derived from the generated index |
| CRL-003 | `groups-12` | S1 | `constitution_index.yaml`, `groups/*.md` | `compute_badges.sh --facts` → `INDEX_GROUPS=12` | PROVEN | none | — | |
| CRL-004 | `gates-208/208_paired` | S1 | `scripts/gates/cm_*.sh` | `compute_badges.sh --facts` → `GATES=208 GATES_PAIRED=208 GATES_UNPAIRED=0` | PROVEN | none | — | **Strength limit:** "paired" is proven by the existence of a `*_mutation_test.sh` or `*_selftest.sh` sibling. No documented single runner executes all 214 mutation tests; the README's Verification block does not name one. Pairing proven, full-suite execution unproven. |
| CRL-005 | `mutation_tests-214` | S1 | `scripts/gates/*_mutation_test.sh` | `compute_badges.sh --facts` → `MUTATION_TESTS=214` | PROVEN | none | — | Count only; see CRL-004 |
| CRL-006 | `progressive-312_rules` green | S1 | `progressive/rules/`, `progressive/catalog.json` | `compute_badges.sh --facts` → `CATALOG_ANCHORS=312`; `ls progressive/rules/*.md \| wc -l` → 312 | PROVEN | none | — | **BUT** the green badge coexists with a failing structural validator — see CRL-044. The badge measures count, not integrity |
| CRL-007 | `submodules-27/27_linked` | S1 | `.gitmodules`, recorded gitlinks | `compute_badges.sh --facts` → `SUBMODULES_DECLARED=27 SUBMODULES_LINKED=27` | PROVEN | none | — | Linked ≠ initialised; see CRL-055 |
| CRL-008 | `twins-7/7_current` | S1 | `.html`/`.pdf` siblings; `docs/context/doc_export.policy` | `compute_badges.sh --facts` → `FORMATS_EXPORT=1 TWIN_DOCS=7 TWIN_DOCS_STALE=0` | PROVEN | none | — | Repository policy `enabled=1` turns the switch on; `config/formats_export.conf` still ships `false`. Both true, different scopes. **Two of this repository's own instruments disagree at this commit, and the ledger records both:** the badge says current on a GIT-COMMIT-TIME basis (`git log -1 --format=%ct` is identical for `README.md` and `README.html`), while `cm_docs_composite_sync.sh` FAILs `5 composite-sync violation(s)` on an MTIME basis. Measured deltas, md minus html: `docs/Issues` +9 ms, `docs/Fixed` +4 ms, `docs/CONTINUATION` +1 ms, `README` +1 ms, `docs/codegraph/Status` +2 ms. Single-digit-millisecond ordering inside one write operation, gate-tripping via `[ a -ot b ]` — a §11.4.201(1) false-positive shape, tracked in §8 |
| CRL-009 | `readiness-ready` | S1 | derived gauge in `compute_badges.sh` | `compute_badges.sh --selftest` → `SELFTEST PASS: ... golden-bad red, negative-control BLIND ...` | PROVEN | none | — | **Blind spot, stated:** the gauge summarises the *other badges*. It does not read the facts table (§4.2) or the progressive validators (§4.4), so it is green while eleven advertised numbers are wrong |

### 4.2 "Facts at a glance" table (surface S2)

No gate reads this table. Measured: `grep -rl "Facts at a glance" scripts/gates/` → **0 files**. Every
countable row below is therefore **challenge-absent**, which §11.4.266(D) makes release-blocking; the
status column records whether the number is additionally *wrong*.

| ID | Claim | Surface | Implemented? | Challenge | Status | Bluff type | Severity | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| CRL-010 | Latest release tag `helixconstitution-v72.2` | S2 | `CHANGELOG.md`, git tags | `git tag --list 'helixconstitution-v*' \| sort -V \| tail -1` → `helixconstitution-v73.8` | STALE | doc-vs-code-drift | HIGH | Eight releases behind the tree |
| CRL-011 | Canon `revision 96` | S2 | `Constitution.md` header | `grep -m1 Revision Constitution.md` → the `Revision` row prints `98` | STALE | doc-vs-code-drift | HIGH | §11.4.44 says the revision literal is the authority for document state — here the advertised literal is two revisions behind |
| CRL-012 | Canon `13,092 lines` | S2 | `Constitution.md` | `wc -l Constitution.md` → `13324` | STALE | doc-vs-code-drift | MEDIUM | 232 lines undeclared |
| CRL-013 | Canon `2,243,968 bytes` | S2 | `Constitution.md` | `wc -c Constitution.md` → `2294652` | STALE | doc-vs-code-drift | MEDIUM | 50,684 bytes undeclared |
| CRL-014 | Indexed anchors **311** | S2 | `constitution_index.yaml` | `compute_badges.sh --facts` → `INDEX_ANCHORS=312` | STALE | doc-vs-code-drift | MEDIUM | The README states 311 in two places (facts table, progressive row) and 312 in the badge. Same document, two answers |
| CRL-015 | Highest anchor `§11.4.300` | S2 | `constitution_index.yaml`, `Constitution.md` | highest `11.4.N` in the index → `300` | PROVEN | none | — | Last row in this table that holds |
| CRL-016 | Progressive rules **311** | S2 | `progressive/rules/` | `ls progressive/rules/*.md \| wc -l` → `312` | STALE | doc-vs-code-drift | LOW | |
| CRL-017 | Mirrors: CLAUDE rev 98, AGENTS 95, QWEN 92, GEMINI 66 | S2 | the four governance mirrors | `for f in CLAUDE.md AGENTS.md QWEN.md GEMINI.md; do grep -m1 Revision "$f"; done` → `CLAUDE 99, AGENTS 96, QWEN 93, GEMINI 67` | STALE | doc-vs-code-drift | HIGH | §11.4.157 lockstep claim rests on these literals; all four are off by exactly one |
| CRL-018 | Mechanism gates **195**, 195 paired, **199** mutation tests | S2 | `scripts/gates/` | `compute_badges.sh --facts` → `GATES=208, GATES_PAIRED=208, MUTATION_TESTS=214` | STALE | doc-vs-code-drift | HIGH | Third and fourth contradictory gate counts in one file — see CRL-049 |
| CRL-019 | Propagation gates **109** | S2 | `scripts/gates/cm_covenant_114_*_propagation.sh` | `ls scripts/gates/cm_covenant_114_*_propagation.sh \| wc -l` → `111` | STALE | doc-vs-code-drift | MEDIUM | |
| CRL-020 | Shell scripts **1,033** under `scripts/` | S2 | `scripts/**/*.sh` | `find scripts -name '*.sh' \| wc -l` → `1135` | STALE | doc-vs-code-drift | LOW | |
| CRL-021 | Submodules 27 declared / 27 gitlinks, 10 own-org + 17 third-party | S2 | `.gitmodules`, `helix-deps.yaml` | `git ls-files -s \| grep -c '^160000 '` → 27; `python3 -c` on `helix-deps.yaml` → 27 deps = 10 own-org + 17 `third_party: true` | PROVEN | none | — | |
| CRL-022 | Remotes **6 upstreams** (GitHub ×2, GitLab ×2, GitFlic, GitVerse) | S2 | `upstreams/*.sh`, git remotes | `git remote` → 11 names; `git remote -v \| grep -c push` → 19; `git remote get-url --all --push origin` → 9; `ls upstreams/*.sh` → 8; installer's candidate list → `first reachable of 6 URL(s)` | STALE | doc-vs-code-drift | MEDIUM | "6" is true only of the installer's candidate list. The repository now carries codeberg and m3w remotes too, and origin fans out to 9 push URLs |
| CRL-023 | Index freshness: index and catalog carry the canon SHA-256 `83db7436…` | S2 | `constitution_index.yaml`, `progressive/catalog.json` | `compute_badges.sh --facts` → `CANON_SHA=INDEX_SHA=CATALOG_SHA=b0b5ebf5…`; `bash scripts/gates/cm_constitution_index_fresh.sh --root .` → `PASS -- the index and groups match a fresh generation` | STALE | doc-vs-code-drift | HIGH | The *property* (three digests equal) is gated and green; the *quoted digest* is stale. A reader verifying freshness by eye would compare against the wrong hash |

### 4.3 Install / update (surface S3)

| ID | Claim | Surface | Implemented? | Challenge | Status | Bluff type | Severity | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| CRL-024 | `curl … setup.sh \| bash` installs; preview with `bash -s -- --dry-run`; "a second run changes nothing" | S3 | `scripts/setup.sh` | In a scratch `git init` repo: `cat scripts/setup.sh \| bash -s -- --dry-run` → rc 0, `[1/8] Preflight` … `Dry run complete … Nothing was changed.`; `git status --porcelain` afterwards shows only files I created | PROVEN | none | — | Idempotence of a *second real* run not exercised here (it would have written a submodule); only the dry-run path is proven |
| CRL-025 | `setup.sh` accepts `--dry-run` as a bare script argument | S3 | `scripts/setup.sh` | `bash scripts/setup.sh --dry-run` → rc 2, `unknown argument: --dry-run` | DISCLOSED | none | — | Not a bluff: the README scopes the flag to the piped `bash -s --` form, and the script's own `--help` says so. Recorded so a future reader does not "fix" a non-defect |
| CRL-026 | `install_constitution.sh` prints one snippet per upstream | S3 | `scripts/install_constitution.sh` | `--print-snippets \| grep -c '^curl'` → `5` | PROVEN | none | — | |
| CRL-027 | `install_constitution.sh --dry-run` works and refuses inside the constitution repo (exit 3) | S3 | `scripts/install_constitution.sh` | `--dry-run` in this checkout → rc 3, `ERROR: … is the constitution repository itself … refusing … Nothing was changed.` | PROVEN | none | — | The refusal is the *designed* behaviour, documented in the guide |
| CRL-028 | `update_constitution.sh --check` / fast-forward-only update, exit codes 0/1/2/3 | S3 | `scripts/update_constitution.sh` | `--help` shows the flags; not executed | UNVERIFIED | none | LOW | Reason: it fetches remotes and would mutate a checkout; not exercised in a read-mostly audit |
| CRL-029 | `update.sh --root DIR --dry-run`, recursive and rebase-based, never pushes | S3 | `scripts/update.sh` | `--help` shows the flags; not executed | UNVERIFIED | none | LOW | Same reason as CRL-028 |
| CRL-030 | Decisions wizard `constitution_decisions.sh --help` writes only `.constitution/decisions.yml` + a managed block | S3 | `scripts/decisions/constitution_decisions.sh` | file present; not executed | UNVERIFIED | none | LOW | Presence proven, behaviour not |
| CRL-031 | Extensions engine, "experimental, dormant, not independently GO'd: round 11 fixes and round 12 A3 staging-pid fix pending independent re-review" | S3 | `scripts/constitution_ext/constitution_ext.sh` | file present; README states the status itself | DISCLOSED | none | — | Exemplary honest boundary — no ledger action |
| CRL-032 | `/constitution` command: script + skill + registry row `CONSTITUTION` | S3 | `scripts/constitution_cmd/constitution_cmd.sh`, `skills/constitution/`, `actions/registry.yaml` | all three present; `CONSTITUTION` is in the registry `actions` list | PROVEN | none | — | |
| CRL-033 | Shims generated for claude, gemini, qwen, codex by `install_cli_agent_plugins.sh` (opencode, kimi, pi not wired) | S3 | `scripts/install_cli_agent_plugins.sh` | script present and writes `.claude/skills` symlinks + commands; not executed | UNVERIFIED | none | LOW | README already flags "setup.sh invocation UNCONFIRMED" |
| CRL-034 | `bash install_upstreams.sh` at the submodule root configures remotes from `upstreams/*.sh` | S3 | `install_upstreams.sh` | file present at repo root; 8 recipes under `upstreams/` | PROVEN | none | — | Presence proven; the remote rewrite was not executed |

### 4.4 Progressive-disclosure layer (surface S4)

| ID | Claim | Surface | Implemented? | Challenge | Status | Bluff type | Severity | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| CRL-035 | `progressive/core.md` = 999 tokens (budget 3,000) | S4 | `progressive/core.md` | `wc -c` → 3,987 bytes; token count needs a tokenizer and the harness reports `UNCONFIRMED` without a live measurement | UNVERIFIED | none | LOW | Bytes are not tokens; no local tokenizer run in this audit, so the number is not refuted either |
| CRL-036 | Catalog 21,052 tokens, 4.1 % of a 516,424-token monolith | S4 | `progressive/catalog.json` | same measurement gap as CRL-035 | UNVERIFIED | none | LOW | |
| CRL-037 | Rule files **289**; largest is §11.4.230 at 20,442 tokens | S4 | `progressive/rules/` | `ls progressive/rules/*.md \| wc -l` → `312` | STALE | doc-vs-code-drift | LOW | Third anchor count in the same file |
| CRL-038 | MCP server with four tools `search_constitution`, `load_rule`, `list_anchors`, `verify_anchor` | S4 | `progressive/mcp_server.py` | `grep -o` of the tool names → all four present | PROVEN | none | — | Presence proven; no stdio session exercised |
| CRL-039 | Five validators `validate_{structure,behavior,tokens,submodule,evidence}.py` | S4 | `progressive/` | all five files present | PROVEN | none | — | Presence only — and two of the five FAIL: CRL-044, CRL-045 |
| CRL-040 | `validate_behavior.py` passes | S4 | `progressive/validate_behavior.py` | `python3 -I progressive/validate_behavior.py` → rc 0, `BEHAVIOR: PASS` | PROVEN | none | — | |
| CRL-041 | `validate_tokens.py` — README states `UNCONFIRMED (exit 3) without a live provider measurement` | S4 | `progressive/validate_tokens.py` | rc 3, `TOKENS: UNCONFIRMED (no FAIL; a required live measurement is absent)` | DISCLOSED | none | — | The README predicted this exact exit code. Honest boundary |
| CRL-042 | `validate_submodule.py` — README states it needs the consumer's `.constitution-pin` | S4 | `progressive/validate_submodule.py` | rc 3, `SUBMODULE: UNCONFIRMED`; no `.constitution-pin` exists here | DISCLOSED | none | — | |
| CRL-043 | Mutation matrix: **20 of 20 mutations killed** (`EVIDENCE/MUTATIONS.json`) | S4 | `progressive/mutation_matrix.py` | `python3 progressive/mutation_matrix.py` → `FileNotFoundError: … /.cache/claude-tmp/.constitution-pin`; committed `MUTATIONS.json` records `{"mutations": 20, "ok": true, "count": 20}` | UNVERIFIED | none | MEDIUM | The harness needs a consumer `.constitution-pin` beside the repo; absent here **and** in the parent project, so the claim rests on the committed evidence artefact only |
| CRL-044 | `validate_structure.py` passes (listed under Verification) | S4 | `progressive/validate_structure.py` | rc **1**, `FAIL: test_twin_consistency — 4 defined anchor(s) are mirrored by no twin and not declared in progressive/twin_exceptions.txt: ['§11.4.137', '§11.4.139', '§11.4.149', '§11.4.163']`; all four ARE defined (`grep -cE '^### §11.4.137 '` → 1, likewise the others) and none is in `progressive/twin_exceptions.txt` | FALSE | doc-vs-code-drift | HIGH | Reproducible from tracked files alone, so not worktree-induced: the four anchors exist in the canon and in no mirror. The other four structure sub-checks PASS |
| CRL-045 | `validate_evidence.py` passes | S4 | `progressive/validate_evidence.py` | rc **1**; `FAIL: anchors_fresh — ANCHORS.json is stale vs a fresh inventory (inventory ids dropped=['§11.4.184(J)','§11.4.279'…'§11.4.282'])`; plus `manifest_fresh` and `consumers_fresh` FAIL | FALSE | doc-vs-code-drift | HIGH | `anchors_fresh` is a tracked-content fact. `manifest_fresh` and `consumers_fresh` also count untracked scratch files in this worktree (`.fc_worktrees/…`), so those two sub-failures are environment-sensitive and are not used to condemn the row |
| CRL-046 | Token harness: progressive arm 0.178 of the monolith, 1,274,168 vs 7,168,066 tokens, 24/24 vs 22/24 correct | S4 | `progressive/token_harness.py`, `progressive/evidence/TOKENS_*.json` | evidence artefacts present; a live provider run was not repeated | UNVERIFIED | none | LOW | One host, one model, one corpus — the README says so itself |

### 4.5 Decision layer (surface S5)

| ID | Claim | Surface | Implemented? | Challenge | Status | Bluff type | Severity | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| CRL-047 | `scripts/jev/bootstrap.sh` and `scripts/jev/jev-calibrate.sh` exist | S5 | `scripts/jev/` | both present (`ls scripts/jev` → `bootstrap.sh … jev-calibrate.sh …`) | PROVEN | none | — | |
| CRL-048 | `scripts/jev/jev-setup.sh`, `jev-gate.sh`, `jev-stats.sh` exist (tooling map, `scripts/jev/` row) | S6 | `scripts/jev/` | `ls scripts/jev/jev-setup.sh` → **MISSING**; same for `jev-gate.sh`, `jev-stats.sh`. Only a test fixture exists: `tests/jev/fixtures/tools/claude_toolkit/scripts/jev-setup.sh` | FALSE | doc-vs-code-drift | MEDIUM | The decision-layer *table* (S5) honestly disclaims itself — *"verified with `ls scripts/jev scripts/gates \| grep -i jev`, not by this table"*. The **tooling map** carries no such disclaimer, so this is a map defect, not a bluff by the decision-layer prose |
| CRL-049 | Four Jev gates `CM-JEV-DETECTION`, `CM-JEV-WIRING`, `CM-JEV-BOOTSTRAP-IDEMPOTENT`, `CM-JEV-TOKEN-REDUCTION`, each with a paired mutation test | S5 | `scripts/gates/cm_jev_*.sh` | all four gate files present, each with a `_mutation_test.sh` sibling | PROVEN | none | — | Pairing proven (CRL-004 strength limit applies) |
| CRL-050 | Decision-layer runtime artefacts `jev-detection.json`, `jev-thresholds.json`, `decisions.jsonl` | S5 | produced at runtime, not tracked | none present in the tree | UNVERIFIED | none | LOW | Correct to be untracked (runtime state); the §11.4.279 honest boundary already says live decision-layer proof is owed |

### 4.6 Tooling map and machinery (surface S6)

| ID | Claim | Surface | Implemented? | Challenge | Status | Bluff type | Severity | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| CRL-051 | Token-efficiency library with tests in `tests/token_efficiency/` | S6 | `scripts/token_efficiency/`, `tests/token_efficiency/` | `bash tests/token_efficiency/test_token_efficiency_unit.sh` → rc 0, `RESULT: 14 PASS / 0 FAIL` | PROVEN | none | — | Evidence written under `qa-results/token_efficiency/…` |
| CRL-052 | Action registry: **19** registered prefix actions (nine named + ten sub-system shortcuts) | S6 | `actions/registry.yaml` | `python3 -c` on the YAML → `actions: 13`, `subsystems: 10` → 23 addressable tokens (`BACKGROUND, REMINDER, CRITICAL, IMPORTANT, NOTE, BUG, TASK, ISSUE, FEATURE, JEV_BOOTSTRAP, JEV_STATUS, CONSTITUTION, RELEASE` + 10 Helix subsystem shortcuts) | STALE | doc-vs-code-drift | LOW | Undercount: four newer actions are unadvertised, not phantom |
| CRL-053 | `actions/subagent_tiering.yaml`, `scripts/subagent_tier.sh`, `scripts/token_accounting.sh`, `scripts/enable_prompt_caching_check.sh`, `actions/terse_output_guidance.md` | S6 | named paths | all present | PROVEN | none | — | Presence only |
| CRL-054 | `scripts/fastcycle/` implements review-record gates, sampling boundary matrix, timing and golden evidence | S6 | `scripts/fastcycle/` | directory present with `gates`, `review`, `timing`, `verify`, `tests` subdirectories | PROVEN | none | — | Presence only; not exercised |
| CRL-055 | Credential scanner library + three suites; consumer opt-in via `ATMOSPHERE_CREDSCAN=1` | S6 | `scripts/hooks/credential_scan_lib.sh` | `test_credential_scan_lib_akia_literal_free.sh` → rc 0, `10 passed, 0 failed`; `test_credential_scan_lib_subsuite_mutation_test.sh` → rc 0, `SUB-SUITE WIRING PAIR VALID: 7 directions demonstrated`; `test_credential_scan_lib.sh` → **rc 124 (timeout at 180 s)**, its embedded AKIA sub-suite reported `PASS` before the timeout | UNVERIFIED | none | LOW | Two of three suites proven; the parent suite exceeds 180 s here. Not a false claim — an unmeasured one |
| CRL-056 | `scripts/gates/` holds **170** mechanism gates, **102** propagation gates | S6 | `scripts/gates/` | `compute_badges.sh --facts` → 208 mechanism; `ls scripts/gates/cm_covenant_114_*_propagation.sh \| wc -l` → 111 | STALE | doc-vs-code-drift | MEDIUM | 170/102 is a **third** pair of gate counts in the same README (195/109 in S2, 208/… in S1). Three surfaces, three answers |
| CRL-057 | `scripts/audit/zero_findings_sweep.sh` with checked-in ledger and ratchet; `--selftest` proves each detector fires | S6 | `scripts/audit/`, `docs/findings/` | `bash scripts/audit/zero_findings_sweep.sh --selftest` → rc 0, `selftest: golden-good=OK golden-bad=OK negative-control=OK (bad_findings=10, classes_detected=10/10)` | PROVEN | none | — | Self-validated per §11.4.107(10) |
| CRL-058 | `compute_badges.sh --facts`, `--check`, `--selftest`; README badge row equals the computed row | S7 | `scripts/badges/compute_badges.sh` | `--check` → `BADGES: README badge row matches the computed row`; `--selftest` → `SELFTEST PASS: …` | PROVEN | none | — | The badge row is the one self-describing surface that is actually guarded |
| CRL-059 | The four §11.4.259 badge gates pass | S7 | `scripts/gates/cm_readme_badge_row_at_top.sh`, `cm_badge_closed_color_vocabulary.sh`, `cm_badge_machine_derived_source.sh`, `cm_badge_self_validated.sh` | all four → rc 0 | PROVEN | none | — | |
| CRL-060 | §11.4.254 capability matrix exists as an advertised surface | S2/S9 | — | no capability-matrix file in the tree | UNVERIFIED | none | LOW | Recorded so the absence is visible rather than silent: this repository's claim-side enumeration rests on README + docs, and §11.4.266(A) lists the matrix as a minimum surface |
| CRL-061 | `docs/scripts/` holds **285** companion guides at this revision | S6 | `docs/scripts/*.md` | `ls docs/scripts/*.md \| wc -l` → `342` | STALE | doc-vs-code-drift | LOW | |
| CRL-062 | `submodules-catalogue.md` and `templates/helix-deps.yaml.template` exist | S6 | named paths | both present | PROVEN | none | — | |

### 4.7 Documentation, reachability and evidence (surface S9)

| ID | Claim | Surface | Implemented? | Challenge | Status | Bluff type | Severity | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| CRL-063 | Every project document is reachable from `README.md` (§11.4.212, no orphans) | S9 | `README.md` + `docs/**/README.md` indices | `python3 scripts/testing/doc_reachability_report.py --check` → rc **0**, `documents in scope 938 / documents reached 938 / ORPHANS 0 / deepest hop 3` | PROVEN | none | — | Strongest measured claim in the file |
| CRL-064 | Every Documentation Map link and every component-trio link resolves | S9 | 286 local links in `README.md` | scripted resolution of all README markdown links → `local links: 286 ok: 286 broken: 0` | PROVEN | none | — | Covers the 21 component manual + guide + FAQ trios (§11.4.257) as a set |
| CRL-065 | Captured QA evidence lives under `docs/qa/`, one directory per cycle, each with `VERIFICATION.md` | S9 | `docs/qa/` | `ls -d docs/qa/*/VERIFICATION.md \| wc -l` → `14` | PROVEN | none | MEDIUM | 14 of the cycle directories carry one; the claim says "each with its own VERIFICATION.md", which the tree does not universally satisfy — the count is measured, the universal quantifier is not |
| CRL-066 | Badge provenance is declared in `docs/BADGES.md` | S9 | `docs/BADGES.md` | file present and linked from the README | PROVEN | none | — | Presence proven |
| CRL-067 | Four canonical diagram classes documented (§11.4.258) | S9 | `docs/diagrams/` | `architecture.md`, `data_flow.md`, `lifecycles.md`, `decision_flow.md` present and linked | PROVEN | none | — | Presence proven |

### 4.8 Anchor-level mandates advertised on the README (surfaces S5, S7)

| ID | Claim | Surface | Implemented? | Challenge | Status | Bluff type | Severity | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| CRL-068 | `CM-PROVISIONAL-DONE-ANCHOR-WIRED` proves the §11.4.290 rule present in canon, mirrors, lifecycle skill and generated index; "run on every pull by `scripts/post_update_hook.sh`" | S5 | `scripts/gates/cm_provisional_done_anchor_wired.sh` | gate file present; `grep -n provisional scripts/post_update_hook.sh` → line 1188 lists it in the per-pull gate loop | PROVEN | none | — | The "runs on every pull" half is proven by the hook's own loop, not just by the gate existing |
| CRL-069 | §11.4.266 itself: "every advertised capability is a row with a Bluff type and a severity, and a capability with no passing challenge is a release blocker" | S1–S9 spine | `scripts/gates/lib_claim_ledger.sh` + `cm_ledger_row_typed_from_closed_vocabulary.sh` + `cm_unchallenged_capability_blocks_release.sh`, each with a `_mutation_test.sh` sibling; this ledger | `bash scripts/gates/cm_ledger_row_typed_from_closed_vocabulary.sh --root . --ledger <scratch tsv>` → parses, types rows, reports per-row OK/FAIL and a SUMMARY; with an invented type → `FAIL capability='bad type row' bluff_type='made-up-type' reason=TYPE_OUTSIDE_CLOSED_VOCABULARY`; `cm_unchallenged_capability_blocks_release.sh --root . --ledger <scratch tsv>` → `BLIND — ledger has rows but no release-candidate artifact fingerprint was supplied … will not invent the candidate identity` | PROVEN | none | — | **Two of the three recommended gates EXIST and are paired and functional** — this correction replaces an earlier draft of this row that wrongly said all three were absent (the draft tested only the one name that is missing). The honest remaining gap is the wiring and the third gate: CRL-073, CRL-074 |
| CRL-070 | `verify_helix_deps_manifests.sh` checks every own-org manifest; "Measured 2026-10-22: both PASS for every engine" | S6/S2 | `scripts/deps_manifest/verify_helix_deps_manifests.sh`, `scripts/gates/cm_helix_deps_manifest_present.sh` | verifier ran → rc 2, `VERDICT: BLIND (pass=1 fail=0 blind=10 skip_third_party=17 known=0)`; submodules are not initialised in this worktree | UNVERIFIED | none | MEDIUM | The dated measurement is not refuted; it simply cannot be re-earned here. `BLIND` is never a pass (§11.4.201) |
| CRL-071 | `sync_all_upstreams.sh` + gate `CM-SYNC-UPSTREAMS-FF-ONLY` hold the engine to an allow-list; `post_update_hook.sh` runs a read-only check after every pull | S6 | `scripts/sync/sync_all_upstreams.sh`, `scripts/gates/cm_sync_upstreams_ff_only.sh` | both present; hook wiring present | PROVEN | none | — | Presence proven; the fetch-and-report run was not executed (it would touch every remote) |
| CRL-072 | `meta_test_inheritance.sh` proves the gate catches a deletion of the §11.4 anchor | S7 | `meta_test_inheritance.sh` | `bash meta_test_inheritance.sh` → rc 2, `Usage: meta_test_inheritance.sh <project-gate-cmd>` | UNVERIFIED | none | LOW | It is a meta-test harness that mutates the canon and needs a consumer gate command; not exercised in a read-mostly audit |
| CRL-073 | `CM-CLAIM-REALITY-LEDGER-COMPLETE` — "an advertised capability with no row → FAIL naming the capability and the surface it was advertised on" | S1–S9 spine | **absent** — no `scripts/gates/cm_claim_reality_ledger_complete.sh`; registered as deferral `OWED-GATE-065` in `scripts/gates/gate_ledger_deferrals.tsv` with its stated blocker | `ls scripts/gates/cm_claim_reality*` → nothing; `grep CM-CLAIM-REALITY-LEDGER-COMPLETE scripts/gates/gate_ledger_deferrals.tsv` → `OWED-GATE-065 … blocked: needs a consumer advertised-surface inventory plus a capability extractor, neither of which exists in-repo` | OPEN-DEBT | coverage-theater | BLOCKER | This is the gate that makes a claim with **no row** fail — the load-bearing half of the mandate. Without it the ledger is a document that can be skipped |
| CRL-074 | The shipped typed gate accepts an honest full ledger | S1–S9 spine | `scripts/gates/cm_ledger_row_typed_from_closed_vocabulary.sh` | Three scratch ledgers: a row typed `none` → `FAIL — 1/2 ledger row(s) carry no closed-vocabulary bluff type`; a **blank** type cell → same FAIL; an invented type → `TYPE_OUTSIDE_CLOSED_VOCABULARY`. Every row must carry one of the seven members | OPEN-DEBT | coverage-theater | HIGH | **Contract gap, not a defect in either artefact.** §11.4.266(B) mandates a type per row and says an un-typeable finding is "an honest tracked GAP, never an invented type" — but the seven-member set has no member meaning "no bluff", so a PROVEN row cannot be typed truthfully. A full, honest ledger therefore cannot pass this gate as shipped. The remediations are named in §8 |

---

## 5. Findings, counted

Tallies are of the 74 rows above, counted mechanically from the Status column (`re` count over the
`CRL-NNN` rows, not by hand).

| Status | Rows | Meaning for a release |
| --- | --- | --- |
| `PROVEN` | 36 | Challenge executed and passed, or the named artefact is present and matches |
| `STALE` | 16 | A countable claim in prose that no longer matches the tree |
| `FALSE` | 3 | A named artefact absent, or an advertised verification command that fails |
| `UNVERIFIED` | 13 | Could not be executed here; the reason is recorded per row |
| `DISCLOSED` | 4 | The README names the limitation itself |
| `OPEN-DEBT` | 2 | Mandate without its enforcement seam |
| **Total** | **74** | |

Bluff-type tally over the same 74 rows: `doc-vs-code-drift` 19, `coverage-theater` 2, `none` 53. No row
earned `green-but-broken`, `rubber-stamp-verified`, `stubbed-core`, `config-present-but-unwired` or
`byte-identical-fork` — stated explicitly so the empty members of the closed set are visible rather than
assumed absent (§11.4.6).

### 5.1 The release blockers (§11.4.266(D) — no passing challenge)

| Blocker | Rows | Why it blocks |
| --- | --- | --- |
| **BLOCKER-1 — the "Facts at a glance" table is an unguarded advertised surface** | CRL-010 … CRL-023 (14 rows) | No gate reads it (`grep -rl "Facts at a glance" scripts/gates/` → 0 files). Twelve of its fourteen claims are wrong at this commit, and nothing can notice. A number a reader is told is "computed from the repository" that no longer is, is the exact `doc-vs-code-drift` shape §11.4.266 exists to expose |
| **BLOCKER-2 — `progressive/validate_structure.py` FAILS** | CRL-044 | The README lists it under Verification as proof of the progressive layer. It exits 1: four anchors defined in the canon are mirrored by no twin and are not declared exceptions |
| **BLOCKER-3 — `progressive/validate_evidence.py` FAILS** | CRL-045 | Same section, same advertisement. `ANCHORS.json` is stale against a fresh inventory; the EVIDENCE set advertises freshness it no longer has |
| **BLOCKER-4 — the tooling map names three scripts that do not exist** | CRL-048 | `scripts/jev/jev-setup.sh`, `jev-gate.sh`, `jev-stats.sh` are absent. A reader navigating by the map hits three dead ends. The decision-layer table disclaims itself; the tooling map does not |
| **BLOCKER-5 — the claim-ledger machinery is present but unwired, and its completeness gate does not exist** | CRL-069, CRL-073, CRL-074 | Two of the three mechanism gates are implemented, paired and proven functional (CRL-069), yet **no ledger exists at their declared default path** `docs/claim_reality_ledger.tsv`, so both run `SKIP-vacuous — 0 row(s) present` and report PASS (measured: `rc=0`, "no ledger … nothing to type"). The third gate — the one that makes a claim with no row fail — is absent (CRL-073). And the shipped typed gate cannot accept an honest ledger that also lists proven rows (CRL-074). Net effect today: the §11.4.266 mandate measures nothing, and reports green while doing it |

### 5.2 The single most valuable finding, stated plainly

**The README's badge row is true and machine-guarded; the README's facts table twelve lines below it is
neither.** `compute_badges.sh --check` fails the build when the badge row drifts, and it passes today. The
facts table — same page, same audience, same implied authority — is read by no gate, and twelve of its
fourteen numbers are wrong: the release tag is eight releases behind, the canon is two revisions and
50 KB larger than advertised, all four governance mirrors are off by one revision, and the gate counts are
given three different ways in three places (195 in the facts table, 170 in the tooling map, 208 in the
badge). The readiness gauge is green throughout, because it summarises the badges and never looks at the
table.

This is not a new defect introduced by this document, and it is **not fixed here** (§11.4.293 scope
discipline — fixing it is a separate change with its own roadmap item). It is recorded, with the command
that proves each cell, so it can be fixed or gated deliberately.

### 5.3 What is genuinely in good shape

Recorded because a ledger that only lists problems is not a ledger:

- **Reachability (§11.4.212)** — 938 of 938 in-scope documents reached, 0 orphans, rc 0. Strongest claim in the file.
- **All 286 local README links resolve** — including all 21 component manual/guide/FAQ trios.
- **The badge machinery is self-validated** — `--selftest` proves golden-good, golden-bad and negative-control, and the four §11.4.259 badge gates all pass.
- **The index is fresh** — `CM-CONSTITUTION-INDEX-FRESH: PASS`, and the three SHA-256 digests (canon, index, catalog) are equal.
- **The zero-findings sweep works** — `--selftest` kills golden-good/golden-bad/negative-control and reports 10/10 classes detected.
- **The token-efficiency library passes** — 14 PASS / 0 FAIL.
- **The piped bootstrap dry-run really is a dry run** — rc 0, plan printed, nothing written.

---

## 6. Honest boundary (§11.4.6)

- This ledger proves that every **advertised** capability resolves to a row, and records for each row
  whether a challenge exists and whether it passed. It does **not** prove any challenge is strong
  (oracle strength stays §11.4.245 / §11.4.107(10) / §1.1).
- A `PROVEN` row means the quoted command passed **at commit `7b259dd38c04` on this host**. It is not a
  forward guarantee. Re-run before trusting.
- `UNVERIFIED` is never a pass. Each such row names its reason; four of them (CRL-028, CRL-029, CRL-030,
  CRL-033) are merely un-executed, and three (CRL-043, CRL-070, CRL-072) need an artefact this
  environment does not have.
- The claim-keyed keying has a blind side, the same way a feature-keyed ledger does: a capability nobody
  advertised is invisible here. §11.4.25 is the complement.
- Two of `validate_evidence.py`'s failures (`manifest_fresh`, `consumers_fresh`) count untracked scratch
  files in this isolated worktree. They are recorded but **not** used to condemn CRL-045 — the
  `anchors_fresh` failure alone is a tracked-content fact and stands on its own.
- `CRL-004` / CRL-005 / CRL-049: "paired" is proven by sibling-file existence. This ledger does not claim
  all 214 mutation tests were executed, because no single documented runner does so.

## 7. How to re-run every challenge

```bash
cd <constitution checkout>

# the machine-derived surfaces
bash scripts/badges/compute_badges.sh --facts          # CRL-001..CRL-008, 014, 018, 021, 023, 056
bash scripts/badges/compute_badges.sh --check          # CRL-058
bash scripts/badges/compute_badges.sh --selftest       # CRL-009, CRL-058
bash scripts/gates/cm_constitution_index_fresh.sh --root .   # CRL-023

# the countable facts (surface S2)
git tag --list 'helixconstitution-v*' | sort -V | tail -1                 # CRL-010
grep -m1 Revision Constitution.md                                         # CRL-011
wc -l Constitution.md; wc -c Constitution.md                             # CRL-012, 013
for f in CLAUDE.md AGENTS.md QWEN.md GEMINI.md; do grep -m1 Revision "$f"; done   # CRL-017
ls scripts/gates/cm_covenant_114_*_propagation.sh | wc -l                 # CRL-019
find scripts -name '*.sh' | wc -l                                        # CRL-020
git remote; git remote -v | grep -c push                                 # CRL-022
ls progressive/rules/*.md | wc -l                                        # CRL-016, 037
ls docs/scripts/*.md | wc -l                                             # CRL-061

# the progressive verifiers (surface S4)
python3 -I progressive/validate_structure.py    # CRL-044  -> FAIL expected at this commit
python3 -I progressive/validate_behavior.py     # CRL-040
python3 -I progressive/validate_tokens.py       # CRL-041
python3 -I progressive/validate_submodule.py    # CRL-042
python3 -I progressive/validate_evidence.py     # CRL-045
python3 progressive/mutation_matrix.py          # CRL-043

# the advertised gates and suites
for g in cm_readme_badge_row_at_top cm_badge_closed_color_vocabulary \
         cm_badge_machine_derived_source cm_badge_self_validated; do
  bash "scripts/gates/$g.sh" --root .
done                                                                     # CRL-059
bash scripts/audit/zero_findings_sweep.sh --selftest                     # CRL-057
bash tests/token_efficiency/test_token_efficiency_unit.sh                # CRL-051
python3 scripts/testing/doc_reachability_report.py --check              # CRL-063

# the installer (surface S3), safe form only
cat scripts/setup.sh | bash -s -- --dry-run                              # CRL-024, in a scratch git repo
bash scripts/install_constitution.sh --print-snippets                    # CRL-026
```

## 8. Open items and how they are tracked

| Item | Owner anchor | Note |
| --- | --- | --- |
| Reconcile the two twin-freshness instruments | CRL-008 | `compute_badges.sh` judges by git commit time; `cm_docs_composite_sync.sh` judges by mtime with `[ -ot ]`, so a 1–9 ms write-order difference inside one regeneration reads as staleness. Either both use the same clock, or the mtime comparison gains a declared tolerance. Recorded, not fixed here (§11.4.293 scope) |
| Gate the facts table, or derive it at render time | §11.4.266(D) + §11.4.106 | The highest-value fix in this ledger: it closes BLOCKER-1 permanently. Tracked separately (§11.4.197); not attempted here (§11.4.293 scope) |
| Land `CM-CLAIM-REALITY-LEDGER-COMPLETE` | §11.4.266 gates | Owed; needs a paired §1.1 mutation and a golden-FALSE per §11.4.201(1). Registered `OWED-GATE-065`, blocker: a consumer advertised-surface inventory plus a capability extractor |
| Wire the two shipped gates to a real ledger | CRL-069 / CRL-073 | Options, in the anchor's own terms: (a) ship the machine table at the declared default path `docs/claim_reality_ledger.tsv`, generated from one source so the two copies cannot fork (§11.4.251); or (b) teach `lib_claim_ledger.sh` to skip a prose preamble so a single Markdown document can be the ledger. Until one lands, both gates stay `SKIP-vacuous` |
| Resolve the every-row-must-be-typed vs no-member-for-no-bluff gap | CRL-074 | Options: an explicit, visible amendment adding a `no-bluff` member to the closed set (§11.4.266(B) permits extension only that way); or a declared not-a-finding marker the typed gate accepts; or a findings-only machine table beside this full document. Recorded rather than chosen here — it is a vocabulary amendment, not a ledger edit |
| Fix `validate_structure.py`'s four unmirrored anchors | §11.4.157 / §11.4.44 | Either mirror §11.4.137, §11.4.139, §11.4.149, §11.4.163 in the twins, or declare them in `progressive/twin_exceptions.txt` |
| Refresh `progressive/evidence/ANCHORS.json` | §11.4.44 / §11.4.106 | Regenerate, then re-run `validate_evidence.py` |
| Correct or delete the three phantom `scripts/jev/` names | §11.4.106 / §11.4.186 | The tooling map is a navigational contract |
