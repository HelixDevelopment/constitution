# HelixQA incorporation gap — 6 of 8 `replace` targets missing, and no QA bank runs

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T11:57:54Z |
| Status | active |

Scope: the `HelixQA` test type (§11.4.27(B)) as incorporated at `submodules/helixqa` (pinned
`618b8b4dc1f4f3cc1198d649c72364ef848caeb6`) in this hub. Two claims were reported and both are
verified below: **6 of 8 `go.mod` `replace` targets are missing**, and **no real QA bank executes**
— only HelixQA's anti-bluff scanner self-test (plus its host-power guard) runs. A **third** blocker
was found while verifying the first (`§5`): the harness's own build command cannot run at all on the
installed toolchain, so adding the missing targets alone would turn the honest SKIP into a false FAIL.

Supersedes nothing: `docs/mission/v74/P4_helixqa_gap.md` records the incorporation and the owed
decision; this file is the measurement behind both, plus the bank-run answer that document leaves as
owed work (`§7` item 2).

## Table of contents

- [1. The missing-target table (verified)](#1-the-missing-target-table-verified)
- [2. Why 6, measured three ways](#2-why-6-measured-three-ways)
- [3. Own-org or third-party — all six are own-org](#3-own-org-or-third-party--all-six-are-own-org)
- [4. What adding each one would require](#4-what-adding-each-one-would-require)
- [5. A second blocker: the build command itself](#5-a-second-blocker-the-build-command-itself)
- [6. "Only the scanner self-test runs" — TRUE](#6-only-the-scanner-self-test-runs--true)
- [7. What a real bank run would take](#7-what-a-real-bank-run-would-take)
- [8. Decision taken here: nothing added](#8-decision-taken-here-nothing-added)
- [9. Reproduction commands](#9-reproduction-commands)
- [10. Residual risks and UNCONFIRMED items](#10-residual-risks-and-unconfirmed-items)

## 1. The missing-target table (verified)

`../<name>` in `submodules/helixqa/go.mod` resolves against the module directory, so every target
lands at `submodules/<name>` — flat at the hub root, never nested (§11.4.28(C)).

| # | `replace` target | resolves to | present? | own-org? | upstream repo (default branch @ tip) |
| --- | --- | --- | --- | --- | --- |
| 1 | `../challenges` | `submodules/challenges` | **yes** — real checkout, HEAD `2cea0bf` = gitlink `2cea0bf`, `module digital.vasic.challenges` | own-org (`vasic-digital`) | `vasic-digital/Challenges` |
| 2 | `../containers` | `submodules/containers` | **yes** — real checkout, HEAD `ec32935` = gitlink `ec32935`, `module digital.vasic.containers` | own-org (`vasic-digital`) | `vasic-digital/Containers` |
| 3 | `../doc_processor` | `submodules/doc_processor` | **NO** | own-org (`HelixDevelopment`) | `HelixDevelopment/DocProcessor` `master` @ `e89bcc3` |
| 4 | `../llm_orchestrator` | `submodules/llm_orchestrator` | **NO** | own-org (`HelixDevelopment`) | `HelixDevelopment/LLMOrchestrator` `master` @ `8ee5795` |
| 5 | `../llm_provider` | `submodules/llm_provider` | **NO** | own-org (`HelixDevelopment`) | `HelixDevelopment/LLMProvider` `master` @ `97af6f0` |
| 6 | `../llms_verifier/llm-verifier` | `submodules/llms_verifier/llm-verifier` | **NO** | own-org (`vasic-digital`) | `vasic-digital/LLMsVerifier` `main` @ `94e666d` — the Go module lives in its nested `llm-verifier/` directory (`module digital.vasic.llmsverifier`) |
| 7 | `../security` | `submodules/security` | **NO** | own-org (`vasic-digital`) | `vasic-digital/security` `main` @ `1296abb` |
| 8 | `../vision_engine` | `submodules/vision_engine` | **NO** | own-org (`HelixDevelopment`) | `HelixDevelopment/VisionEngine` `master` @ `9deea37` |

**Totals: 8 targets, 2 present, 6 missing. Third-party targets: 0.** The reported "2 present, 6
missing" is correct as stated.

Present/absent is decided by the toolchain's own precondition — a `go.mod` file at the target — never
by a bare directory's existence (§11.4.201(7)). Both present targets satisfy it.

## 2. Why 6, measured three ways

Three independent instruments agree, so no single one is load-bearing:

1. **The registered test itself.** `bash tests/helixqa/test_helixqa.sh` →
   `PASS=6 FAIL=0 SKIP=1 determinism=IDENTICAL`, exit 0, with the SKIP line naming exactly the six:
   ```
   SKIP helixqa.go_build ... 6 of 8 go.mod replace target(s) unsatisfied: [../doc_processor —
   declared-not-incorporated, exists upstream at git@github.com:HelixDevelopment/DocProcessor.git]
   [../llm_orchestrator — ...] [../llm_provider — ...] [../llms_verifier/llm-verifier — ...]
   [../security — ...] [../vision_engine — ...] (reason topology_unsupported ...)
   ```
   The target set is **derived from `go.mod`**, not hardcoded, so a ninth target would widen the SKIP
   instead of manufacturing a false FAIL.
2. **`go build ./...` in workspace mode** (the repo ships `go.work` with `use .`): rc 1, 68 error
   lines, every one naming `../doc_processor/go.mod: no such file or directory`. The toolchain stops
   at the **first** unresolvable module, so the error text alone under-reports the gap — which is why
   instrument 1 reads `go.mod`.
3. **`go build ./...` with `GOWORK=off`**: rc 1, enumerating **all six** distinct missing replacement
   directories —
   `../doc_processor`, `../llm_orchestrator`, `../llm_provider`, `../llms_verifier/llm-verifier`,
   `../security`, `../vision_engine` (12 `replacement directory … does not exist` lines, 6 distinct),
   plus 28 `missing go.sum entry` lines that are an artifact of bypassing `go.work`/`go.work.sum` and
   are **not** a seventh gap.

## 3. Own-org or third-party — all six are own-org

Every one of the six resolves at the URL HelixQA's own tracked `helix-deps.yaml` declares
(`ls-remote --symref` returns a default branch and tip for all six; none 404s). Nothing here is
third-party, so no licence, vendoring or pin-authority question arises.

Two declaration facts this exposes:

- **Both orgs mirror four of them.** `HelixDevelopment/{DocProcessor,LLMOrchestrator,LLMProvider,VisionEngine}`
  and their `vasic-digital/*` counterparts both resolve, and at least DocProcessor resolves to the same
  content on both (`main` `01084c9`, `master` `e89bcc3`). **Which URL is canonical is a declaration
  decision, not a measurement** (§11.4.66) — UNCONFIRMED. The hub's own `helix-deps.yaml` declares only
  `helixqa`; HelixQA's declares the HelixDevelopment form.
- **Clean flat adds, no nesting hazard.** Each of the six has **no `.gitmodules`** and (measured from the
  sibling reference copies at `/home/milosvasic/Projects/vasic/submodules/*`) no own-org nests, so
  adding them satisfies §11.4.28(C) / `CM-HUB-ENGINE-NO-OWNORG-NESTING`. Each also **already carries a
  tracked `helix-deps.yaml`** and its own `upstreams/` + `install_upstreams.sh`, so §11.4.31 and
  §11.4.36 are satisfiable per repo.
- **The closure stops at six.** `challenges` (present) has one `replace` (`../containers`, present);
  `containers` (present) has none; the five missing sibling modules (`doc_processor`, `llm_orchestrator`,
  `llm_provider`, `security`, `vision_engine`) have no `../` replaces; the nested `llm-verifier` module
  has none; and the LLMsVerifier repository's own **root** module — not itself a `replace` target — only
  redirects into that nested module (`replace digital.vasic.llmsverifier => ./llm-verifier`) and to
  `../challenges` (present). So no second wave of siblings hides behind these six.

## 4. What adding each one would require

Per target, in this order (nothing here was done — see `§8`):

1. `git submodule add <ssh_url> submodules/<dir>` at the **exact directory name the `replace` names**
   (`doc_processor`, `llm_orchestrator`, `llm_provider`, `llms_verifier`, `security`, `vision_engine`);
   for #6 the added repo is `LLMsVerifier` but the *directory* must be `llms_verifier`, because the
   `replace` reaches into its nested `llm-verifier/` module.
2. `install_upstreams` from each new checkout's root (§11.4.36) — every one ships `upstreams/` +
   `install_upstreams.sh`.
3. A `helix-deps.yaml` entry per repo (`ssh_url`, `ref` = the recorded gitlink, `why`, `layout`) and,
   because they are engines/siblings of `helixqa`, `layout: grouped` alongside the existing entry (§11.4.31).
4. Re-run the manifest gates: `cm_helix_deps_manifest_present.sh`, `cm_helix_deps_ref_matches_gitlink.sh`
   (both currently report `BLIND`/drift for absent repos).
5. Then `helixqa.go_build` self-upgrades from SKIP to a real `go build ./...` PASS/FAIL **with no test
   change** — but only after `§5` is fixed.
6. Hygiene is **not** an obstacle: `git check-ignore` reports **none** of the six paths ignored, so
   nothing needs force-adding.

Footprint: six further own-org submodules inside the constitution hub. That is an architecture call
already recorded as an open **operator decision** in `docs/mission/v74/P4_helixqa_gap.md` §7 item 1 —
not a repair an agent may take on its own behalf.

## 5. A second blocker: the build command itself

Found while verifying `§2`: the leg's build line is
`( cd "$SUB" && env GOFLAGS=-mod=mod go build ./... )`, and on the installed toolchain
(`go1.26.8 linux/amd64`) with HelixQA's shipped `go.work` (`go 1.26` / `use .`) that command **exits 1
before compiling anything**, for a reason unrelated to topology:

| invocation | rc | what it reports |
| --- | --- | --- |
| `env GOFLAGS=-mod=mod go build ./...` (exactly as the test runs it) | 1 | `go: -mod may only be set to readonly or vendor when in workspace mode, but it is set to "mod"` |
| `env GOFLAGS= go build ./...` (workspace default) | 1 | 68 × `reading ../doc_processor/go.mod: no such file or directory` — zero `go.sum` noise |
| `env GOFLAGS= GOWORK=off go build ./...` | 1 | 6 distinct missing replacement dirs + 28 `missing go.sum entry` (go.work.sum not consulted) |

The defect is **latent, not active**: the test only reaches that line when `n_missing` is 0, so today
it never executes and nothing is red. The moment the six targets are added, the leg stops SKIPping and
runs a command that fails on a healthy tree — an honest SKIP converted into a **false FAIL on healthy
code**, the precise outcome §11.4.1 forbids and the exact reason this leg was built to SKIP rather
than FAIL. Any incorporation work must fix the invocation first (drop `-mod=mod`, or set `GOWORK=off`
and accept the `go.sum` bookkeeping), or the repair manufactures a new defect.

Out of edit scope for this task (it is `tests/helixqa/test_helixqa.sh`, not
`helix-deps.yaml`/`.gitmodules`) → reported, not fixed.

## 6. "Only the scanner self-test runs" — TRUE

The claim is **TRUE**: **no real HelixQA QA bank, bank session, autonomous session or Vision pass
executes anywhere in this hub's suite.** One precision, because the literal wording is narrower than
reality: a *second* real HelixQA script also runs — the CONST-033 host-power guard — but it is a
static shell grep, not a QA run; everything else registered is an assertion *about* the scanner
self-test.

What the single registered row (`config/full_suite_manifest.tsv:1060`) actually drives — 6 PASS legs,
measured live:

| leg | what really executes |
| --- | --- |
| `helixqa.pin` | parent gitlink vs checkout HEAD (`618b8b4`) |
| `helixqa.scanner_selftest` | `submodules/helixqa/scripts/anti-bluff/tests/run-fixtures.sh` ×2, exit 0/0 |
| `helixqa.control_needle` | 7 fixture verdicts + `Scanner self-test PASSED` needle (§11.4.201(7)(b)) |
| `helixqa.determinism` | two runs, identical verdict signatures (§11.4.50) |
| `helixqa.mutation` | neutered scanner copy → `Scanner self-test FAILED` (§1.1) |
| `helixqa.host_power_guard` | `scripts/host-power-management/check-no-suspend-calls.sh`, exit 0 |
| `helixqa.go_build` | **SKIP** `topology_unsupported` (the six absent targets) |

Evidence that no bank runs, with the instrument's own controls (§11.4.273):

- `grep -in 'bank' tests/helixqa/test_helixqa.sh` → **0 hits** (rc 1). Positive control `scanner` → 14
  hits; negative control (fabricated token) → 0 hits. The instrument sees what is there.
- Banks **do exist** in the pinned checkout: `banks/` holds 197 top-level `*.yaml`/`*.json` banks (215
  files total including `ai_interviewing/` and `.bank-id-floor.txt`), and the runner is real Go code —
  `cmd/helixqa-bank-session/main.go`, `pkg/testbank/{loader,dispatch,manager,schema,generator}.go` with
  its own test suite. Nothing is missing from HelixQA; the hub drives none of it.
- **No bank driver is reachable today**: there is no `helixqa` binary in the checkout
  (`find` → none) and none on `PATH`; the binary needs the Go build, which needs the six targets.
- **No suite row invokes one**: grepping tracked non-submodule `*.sh`/`*.py`/`*.tsv` for
  `helixqa run` / `bank-session` / `--banks` → one hit, and it is a *comment*
  (`scripts/gates/cm_unchallenged_capability_blocks_release.sh:63`, listing legitimate runners), not an
  invocation. The only tracked bank file in this repo is `tests/challenges/banks/constitution-hub.bank.json`
  — the **Challenges** type's bank, which `tests/challenges/test_challenges.sh` (manifest row 957) does
  drive through the real framework loader/validator/assertion engine.
- HelixQA's **own** bank driver exists but is unregistered here:
  `submodules/helixqa/challenges/scripts/helixqa_orchestrator_challenge.sh` runs
  `helixqa list --banks banks/ --platform all` with a floor of 30 — and builds
  `BIN_PATH=bin/helixqa-challenge` first. No reference to it exists in this hub's `config/` or `tests/`.

So the `HelixQA` type is **PARTIAL** for two stacked reasons: the framework does not build (six
targets), *and* even a built binary would drive no bank because no row is registered. Fixing the first
does not fix the second.

## 7. What a real bank run would take

Ordered, after `§5` is fixed and the six targets exist:

1. A **hub-registered row** that drives a bank through the real binary, mirroring the Challenges
   pattern: a small harness that loads a hub-owned bank file via `pkg/testbank`'s real loader/validator
   and evaluates its assertions against this repo — a genuine `PASS`/`FAIL` on a real exit code, not a
   narrative.
2. A **bank inventory** leg that needs no target hardware: `helixqa list --banks banks/ --platform all`
   with an on-disk floor (HelixQA's own challenge uses 30) plus a control needle — cheap, deterministic,
   and it makes the 197 on-disk banks observable instead of invisible.
3. Rows whose banks need a device/browser/emulator stay honest SKIPs with a closed reason code
   (`topology_unsupported` / `hardware_not_present`, §11.4.3/§11.4.69) **per bank**, never a
   group-level PASS (§11.4.235(E.3)).
4. Only then may matrix row 15 move PARTIAL → COVERED, and only for the bank classes actually executed.

## 8. Decision taken here: nothing added

No submodule was added and neither `helix-deps.yaml` nor `.gitmodules` was edited. Reasons, in order:

1. **Adding would not green the leg** — it would convert an honest SKIP into a **false FAIL** (`§5`)
   on a healthy tree, because the build command itself cannot run on the installed toolchain.
2. **It is an operator decision, already recorded as such** — `docs/mission/v74/P4_helixqa_gap.md` §7
   item 1: six further own-org submodules in the hub is a footprint/architecture call (§11.4.66), not
   something a worker takes on its own authority. The task authorises an add only when "safe and
   self-contained"; six network clones plus index, `.gitmodules` and manifest mutations are not that.
3. **Nothing else blocks a future add**: paths are not gitignored, all six are own-org, all six have
   their own `helix-deps.yaml` + `upstreams/` + `install_upstreams.sh`, none nests own-org repos, and
   the closure stops at six. When the decision is taken, `§4` is the whole recipe.

## 9. Reproduction commands

```bash
# the registered test, live (this is the authoritative verdict)
bash tests/helixqa/test_helixqa.sh                  # exit 0; PASS=6 FAIL=0 SKIP=1; SKIP names the six

# the table in §1 — derive targets from go.mod, never a hardcoded list
sed -n '/^replace (/,/^)/p' submodules/helixqa/go.mod
for d in challenges containers doc_processor llm_orchestrator llm_provider \
         llms_verifier/llm-verifier security vision_engine; do
  printf '%-32s %s\n' "$d" "$([ -f submodules/helixqa/../$d/go.mod ] && echo PRESENT || echo MISSING)"
done

# §5, all three invocations
cd submodules/helixqa
env GOFLAGS=-mod=mod go build ./...      # rc 1 — workspace-mode/-mod conflict (as the test runs it)
env GOFLAGS= go build ./...              # rc 1 — 68 × ../doc_processor (stops at first module)
env GOFLAGS= GOWORK=off go build ./...   # rc 1 — the six, enumerated

# §6 — the bank claim, with its controls
grep -in 'bank' tests/helixqa/test_helixqa.sh ; echo "rc=$?"   # 0 hits, rc 1
grep -ic 'scanner' tests/helixqa/test_helixqa.sh               # 14  (positive control)
grep -ic 'zzz_fabricated_needle_zzz' tests/helixqa/test_helixqa.sh   # 0 (negative control)
ls submodules/helixqa/banks/*.yaml submodules/helixqa/banks/*.json | wc -l   # 197
command -v helixqa || echo 'no helixqa binary'
```

## 10. Residual risks and UNCONFIRMED items

- **UNCONFIRMED — build greenness after an add.** Workspace-mode `go build` stops at the first
  unresolvable module, so it never enumerated all six in one pass; `GOWORK=off` did enumerate exactly
  six missing directories, so the *missing topology* is at most six, but whether the tree then compiles
  (interface drift between the pinned HelixQA `618b8b4` and today's sibling tips) was **not** measured
  and is not claimed. Expect `go mod tidy`-class work.
- **UNCONFIRMED — canonical org.** Four repos resolve under both `HelixDevelopment` and `vasic-digital`;
  the pin authority for each is a declaration decision (§11.4.66), not a measurement.
- **Not a template**: the sibling copies at `/home/milosvasic/Projects/vasic/submodules/*` are **plain
  source copies with no `.git`** — they evidence directory naming and module paths only, never a
  gitlink/ref to record.
- **Latent, unfixed here** — the `-mod=mod` build invocation (`§5`). Until it is fixed, any work that
  adds the six targets creates a false FAIL.
- **Not measured** — whether HelixQA's `pkg/testbank` suites need a browser/device/emulator (they
  reference Vision fields and Playwright executors); if they do, a fully green bank-run row needs the
  per-bank SKIP discipline of `§7` item 3.
- The `HelixQA` type stays **PARTIAL**, not COVERED, until both halves of `§7` exist.

Cross-references: §11.4.27(B) · §11.4.3 · §11.4.28(C) · §11.4.31 · §11.4.36 · §11.4.50 · §11.4.66 ·
§11.4.69 · §11.4.201(7) · §11.4.235(E.3) · §11.4.273 · §11.4.289 · §1.1 ·
`docs/mission/v74/P4_helixqa_gap.md` · `docs/notes/test-type-coverage.md`.
