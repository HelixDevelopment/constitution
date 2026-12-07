# v74 P2 — Danger Zones and Weak Spots

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:40:22Z |
| Status | active |

## Table of contents

- [Method and instrument honesty](#method-and-instrument-honesty)
- [Findings, severity-ranked](#findings-severity-ranked)
  - [D1 — CRITICAL — the `danger_zone` detector exempts 84 % of the corpus by file, not by site](#d1-critical-the-danger_zone-detector-exempts-84-of-the-corpus-by-file-not-by-site)
  - [D2 — MEDIUM — `prove_adapter_mutations.sh`: unguarded `mktemp` base, recursive deletes at root paths](#d2-medium-prove_adapter_mutationssh-unguarded-mktemp-base-recursive-deletes-at-root-paths)
  - [D3 — MEDIUM — `prove_mcp_mutations.sh`: identical defect](#d3-medium-prove_mcp_mutationssh-identical-defect)
  - [D4 — LOW — `report_item.sh`: unguarded `mktemp` base feeds root-path writes](#d4-low-report_itemsh-unguarded-mktemp-base-feeds-root-path-writes)
  - [D5 — LOW — `mutation_harness.sh`: derived `$WORK` from an un-rechecked `cd`](#d5-low-mutation_harnesssh-derived-work-from-an-un-rechecked-cd)
  - [D6 — LOW — `retrieval_bench.py`: `killpg` without an explicit `pgid > 1` assertion](#d6-low-retrieval_benchpy-killpg-without-an-explicit-pgid-1-assertion)
- [Axis verdicts](#axis-verdicts)
  - [1. Destructive operations (§11.4.287) — **1 CRITICAL, 2 MEDIUM, 2 LOW**](#1-destructive-operations-114287-1-critical-2-medium-2-low)
  - [2. Secrets (§11.4.10) — **no finding**](#2-secrets-11410-no-finding)
  - [3. Process-group signals (§11.4.263) — **1 LOW (D6)**](#3-process-group-signals-114263-1-low-d6)
  - [4. Irreversible git (§11.4.113) — **no finding**](#4-irreversible-git-114113-no-finding)
  - [5. Fail-open (§11.4.252) — **no finding**](#5-fail-open-114252-no-finding)
  - [6. SQL built from non-constant input — **no finding**](#6-sql-built-from-non-constant-input-no-finding)
- [The single most dangerous unguarded path](#the-single-most-dangerous-unguarded-path)
- [Residual risks / not fully swept](#residual-risks-not-fully-swept)

Phase: P2 GAP (danger zones / weak spots). Adversarial hunt for genuine blast-radius
risk — not style. Authoritative rules: §11.4.287 (destructive paths), §11.4.263
(process-group signals), §11.4.252 (fail-closed), §11.4.10 (credentials), §11.4.113
(no force-push), §11.4.201 (guard honesty), §11.4.273 (control needling).

Corpus measured at HEAD `3be2181cc591`: 2,637 `.sh` files, 801 of which contain a
recursive `rm`.

## Method and instrument honesty

Every finding below cites a `file:line` I opened and read in full context. Two
instrument discipline notes, because both shaped the result:

1. **Carrier-aware matching (§11.4.201(7)(a)).** A first pass produced 1,102 `rm -rf`
   matches and 84 credential-shaped matches. The majority were *carriers*: probe
   strings inside `H_CMD=` variables, planted golden-bad fixtures in heredocs, guard
   regex definitions and comments. Each survivor was opened before being counted.
   Example: `scripts/gates/cm_guard_class_p_not_overridable.sh:36` reads
   `export HOME="$W/home"` — the exact incident line — but it is the *content of the
   quoted probe string* `H_CMD='...'` at line 35, never executed. Not a finding.
2. **My own meter was blind, and a control needle caught it.** My first
   radius-quantifying script used the POSIX class `[[:space:]]` inside a Python `re`,
   where it matches the literal characters `[:space:]`, not whitespace. It reported
   "0 files contain mktemp", which I recognised as impossible. Re-run with `\s`
   it reported **673**. The corrected figure is the one used below (§11.4.273).

## Findings, severity-ranked

| # | Severity | Location | Class |
| --- | --- | --- | --- |
| D1 | **CRITICAL** | `scripts/audit/zero_findings_sweep.sh:362` | Guard false-negative: file-level exemption makes the `danger_zone` detector blind |
| D2 | MEDIUM | `scripts/label-sync/prove_adapter_mutations.sh:37,40,45` | Unguarded `mktemp` base feeds recursive deletes at absolute root paths |
| D3 | MEDIUM | `scripts/label-sync/mcp/prove_mcp_mutations.sh:40,41` | Same defect as D2 |
| D4 | LOW | `scripts/reporting/report_item.sh:404,405,500` | Unguarded `mktemp` base feeds absolute-path writes |
| D5 | LOW | `scripts/mechanical/mutation_harness.sh:145,158,242` | Derived `$WORK` from un-rechecked `cd` result feeds `rm -rf` |
| D6 | LOW | `scripts/bench/retrieval_bench.py:94` | `killpg` with no explicit `pgid > 1` assertion |

**Counts: CRITICAL 1 · HIGH 0 · MEDIUM 2 · LOW 3.** Six findings, of which one is
systemic (D1) and five are individual sites.

---

### D1 — CRITICAL — the `danger_zone` detector exempts 84 % of the corpus by file, not by site

`scripts/audit/zero_findings_sweep.sh:340-364` is the class-4 (`danger_zone`) detector
that is supposed to find exactly the §11.4.287 incident shape — "recursive delete of a
bare variable". Its candidate matcher is correct; its **guard test is the defect**:

```sh
# scripts/audit/zero_findings_sweep.sh:362
grep -qE 'safe_rm_rf|\$\{[A-Za-z_][A-Za-z0-9_]*:\?|mktemp[[:space:]]' "$sroot/$f" 2>/dev/null && continue
row "danger_zone" "$f" "$ln" "open" "" "" "recursive delete of a bare variable with no safe_rm_rf / \${VAR:?} / mktemp guard (§11.4.287)"
```

`continue` skips **the whole file**. So a single unrelated `mktemp ` anywhere in a
script — including one used for an entirely different purpose, hundreds of lines away —
exempts *every* unguarded recursive delete in that script. The emitted row claims
per-site semantics ("no guard") while the test is per-file.

**Blast radius (systemic).** Measured: **673 of 801 (84.0 %)** shell files containing a
recursive `rm` carry `mktemp` and are therefore fully exempted. Inside just those
exempted files sit **97 recursive deletes of a derived path with no `safe_rm_rf` and no
`${VAR:?}`**, 6 in first-party non-test scripts. The detector cannot see any of them.

**Guard present?** No — and the gap is a *false negative*, which §11.4.201(1)/(2) ranks
equal to a PASS-bluff: the sweep reports the class clean while instances exist.

**Machine proof (control needle, §11.4.201(7)(b)).** I replayed the detector's own
matcher+guard on two fixtures differing only by an unrelated `mktemp` line:

```
a_nomktemp.sh  -> CANDIDATE and REPORTED as danger_zone   [TRUE POSITIVE]
b_withmktemp.sh -> CANDIDATE but EXEMPTED by file-level mktemp guard  [FALSE NEGATIVE]
migrate.sh     -> EXEMPTED (file contains mktemp) => line 2586 never reported
```

The needle proves the instrument can see the shape, and that adding `mktemp` blinds it.
**This is the single most dangerous path in this audit**: it does not delete anything
itself, but it silently re-opens the entire class that destroyed `/home`, across 84 % of
the scripts, while reporting the corpus clean.

**Fix direction (not applied — P2 is analysis).** Make the guard site-scoped, not
file-scoped: require that the *same deletion's* argument is `${VAR:?}`-guarded, or that
the variable was assigned from `mktemp` with a null-check/`||` (as
`gate_mutation_harness.sh:59` and `migrate.sh:326` do correctly), or that the call is
`safe_rm_rf`. The paired §1.1 mutation is the `b_withmktemp.sh` fixture above — it must
make the gate FAIL.

---

### D2 — MEDIUM — `prove_adapter_mutations.sh`: unguarded `mktemp` base, recursive deletes at root paths

```sh
# scripts/label-sync/prove_adapter_mutations.sh:37
S="$(mktemp -d "${TMPDIR:-/tmp}/ls_adapt_mut.XXXXXX")"; [ "$keep" = 1 ] || trap 'rm -rf "$S"' EXIT
# :38
mkdir -p "$S/scripts"
# :40
rm -rf "$S/scripts/label-sync/.git"
# :45
restore() { rm -rf "$A" && cp -a "$S/orig" "$A"; }     # A="$S/scripts/label-sync/adapters" (:41)
```

`set -uo pipefail` (:30) — no `-e`. There is **no null-check on `$S`**: no `|| exit`, no
`[ -n "$S" ]`. If `mktemp` fails (no writable `TMPDIR`, quota, `TMPDIR` pointing at a
full volume) `S=""` and the script continues, because `set -u` does not catch an
*empty* variable.

**Blast radius.** With `S=""`: `mkdir -p "/scripts"`, `rm -rf "/scripts/label-sync/.git"`,
and in `restore()` `rm -rf "/scripts/label-sync/adapters"` followed by
`cp -a "/orig" "/scripts/label-sync/adapters"`. That is the incident shape — a delete
whose absolute target is formed by an empty base — aimed at `/scripts`. It is a no-op
for an unprivileged user, destructive for a privileged one, and it is the class
§11.4.287 exists to stop.

**Guard present?** No. `grep` finds no `:?`, no `safe_rm_rf`, no `-z`/`-n` test on `S`.
This is a live instance of the class D1 should have caught, sitting inside an exempted
file — D1 and D2 together are the demonstration.

---

### D3 — MEDIUM — `prove_mcp_mutations.sh`: identical defect

```sh
# scripts/label-sync/mcp/prove_mcp_mutations.sh:40
S="$(mktemp -d "${TMPDIR:-/tmp}/ls_mcp_mut.XXXXXX")"; [ "$keep" = 1 ] || trap 'rm -rf "$S"' EXIT
# :41
cp -a "$MOD" "$S/mod" && rm -rf "$S/mod/.git"
```

Same absent null-check on `$S` → `rm -rf "/mod/.git"` and a root write at `/mod` when
`mktemp` fails. **Blast radius:** bounded (a `.git` under `/mod`), but the failure shape
is identical to D2 and the fix is the same two lines. `$MOD` at :36 is
`MOD="$(cd … && pwd)"`, i.e. project-relative and safe.

---

### D4 — LOW — `report_item.sh`: unguarded `mktemp` base feeds root-path writes

```sh
# scripts/reporting/report_item.sh:404
TMP_EVID=$(mktemp -d)
# :405
CREATE_LOG="$TMP_EVID/create.log"
# :410
IM_CFG="$TMP_EVID/intake_config.yaml"
# :500
rm -rf "$TMP_EVID"
```

No null-check on `$TMP_EVID`. On `mktemp` failure the tool would write `/create.log` and
`/intake_config.yaml` at the filesystem root. The `rm -rf "$TMP_EVID"` at :500 is
**not** the dangerous part — `rm -rf ""` is refused by `rm` — the danger is the
absolute writes at :405/:410. **Blast radius:** corrupted/dead evidence, plus a
root-level write attempt. Guard: none.

---

### D5 — LOW — `mutation_harness.sh`: derived `$WORK` from an un-rechecked `cd`

```sh
# scripts/mechanical/mutation_harness.sh:141
SCRATCH="$(mktemp -d "${TMPDIR:-/tmp}/mech-mutation.XXXXXX")" || mech_die "cannot create scratch dir"
# :144-145
mkdir -p "$SCRATCH" || mech_die "cannot create scratch dir: $SCRATCH"
SCRATCH="$(cd "$SCRATCH" && pwd)"
# :157-158
PRISTINE="$SCRATCH/pristine"
WORK="$SCRATCH/work"
# :242
rm -rf "$WORK"
```

The `mktemp` (or `mkdir`, both branches) is correctly guarded, so this is far weaker
than D2/D3. The residual hole is :145: `"$(cd … && pwd)"` has **no `||` and no
post-check**, and the file sets `set -uo pipefail` (**:71 — no `-e`**), so a failing
`cd` yields `SCRATCH=""`, making `WORK="/work"` and turning :242 into `rm -rf /work`.
Probability is very low (`mkdir -p` on :144 already succeeded), which is why this is
LOW and not MEDIUM — but it is the same construction, and §11.4.287(C)(4) forbids ending
a script with a recursive delete of a variable it derived without re-validating.

---

### D6 — LOW — `retrieval_bench.py`: `killpg` without an explicit `pgid > 1` assertion

```python
# scripts/bench/retrieval_bench.py:93-94
with contextlib.suppress(ProcessLookupError, PermissionError):
    os.killpg(os.getpgid(p.pid), 9)   # reap the whole group: a surviving grandchild holds the pipes
```

§11.4.263(C) requires an explicit `pgid > 1` validation before every process-group
signal. Here the pgid is derived live (`os.getpgid`) from a child spawned with
`start_new_session=True` (:84), so a pgid of 1 requires the child to be in group 1 —
which that flag prevents. **Blast radius:** effectively nil, but it relies on an
invariant instead of asserting it, and `suppress` would hide a wrong-pgid error rather
than surface it. The other eight production call sites all assert explicitly — see the
clean results below.

---

## Axis verdicts

### 1. Destructive operations (§11.4.287) — **1 CRITICAL, 2 MEDIUM, 2 LOW**
The preventive layer is **live on this host**: `~/.claude/settings.json` registers
`guard-destructive-paths.py` on `PreToolUse` for `Bash|Write|Edit|MultiEdit`
(verified by parsing the JSON), and `scripts/lib/safe_rm.sh` is sourced by 118 files /
120 `safe_rm_rf` call sites. `chmod -R`/`chown -R` are effectively absent from
first-party code (2 and 0 occurrences; the one real `chmod -R` is `${SB:?}`-guarded at
`scripts/sync/fixture_lib.sh:51`). The weakness is not the guard — it is **D1**, the
detector that is supposed to prove the guard was applied.

### 2. Secrets (§11.4.10) — **no finding**
- No `.env` is tracked (only `.env.example`, placeholders only — read in full).
- No tracked key/cert material outside third-party submodules (`*.pem/.key/.p12/.pfx`).
- 84 credential-shaped literals in tracked files; every first-party one opened and
  confirmed synthetic: `AKIAFAKEFAKEFAKEFAKE`, `ghp_ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghij`,
  `sk-ant-api03-abcdefghij…`, `password=hunter2` — test needles, redaction fixtures, and
  one QA log recording a *PASS that the secret was NOT stored*. The rest are third-party
  submodule crypto test data (Go `testdata`, deliberately).
- **Needle check:** the scan *did* return 84 hits, so the instrument was not blind; the
  zeros for `.env`/key files are therefore meaningful.

### 3. Process-group signals (§11.4.263) — **1 LOW (D6)**
Eight of nine production call sites assert explicitly:
`safe_killpg` (`fc_common.py:108-131`, refuses non-int and `<= 1`),
`fc_common.py:1441` (`if not pgid > 1: return False`),
`fc_common.py:1532` (`if pgid <= 1: return`),
`killpg_checked` (`run_full_suite.py:3014`, also refuses `os.getpgrp()`),
`codegraph_mcp_health.py:514`, `custody_sweep.py:408`, `sync_all_upstreams.py:607`.
The Go site (`label-sync/internal/state/flock.go:107`) is signal 0 on a single pid. No
`killpg(1)` or `kill(-1)` construction anywhere in first-party code.

### 4. Irreversible git (§11.4.113) — **no finding**
All 157 `--force` / `update-ref -d` / `filter-branch` / `reflog expire` matches are
guard code, comments, fixtures or deny-lists, not executions. Positive controls:
`scripts/sync/sync_all_upstreams.py:246` holds a `FORBIDDEN_TOKENS` set including
`--force`, `--force-with-lease`, `--hard`, `--amend`, `--delete` and blocks subcommands
`update-ref`/`filter-branch`/`clean`/`gc/prune`; `scripts/hooks/guard-forbidden-commands.sh`
blocks force-push at the tool boundary with its own probe; `scripts/sync/push_all_upstreams.sh:6`
documents that the refspec is `SHA:refs/heads/BRANCH`, never `+`.

### 5. Fail-open (§11.4.252) — **no finding**
205 `|| true` occurrences in `scripts/gates/` + `scripts/hooks/`; the 9 that touch a
verdict path were each opened and are `grep -c … || true` idioms (grep exits 1 on no
match under `set -e`), not verdict suppression. No `except: pass` around a guard
decision; no credential-default or `|| default_target` fallback found. A dedicated gate
`scripts/gates/cm_agent_stack_no_fail_open.sh` enforces the class, with a golden-bad
fixture set (AS-2) and a hermetic empty-`HOME` verdict (AS-3).

### 6. SQL built from non-constant input — **no finding**
Ten f-string SQL sites in first-party Python, all identifier-level:
`charts-engine/lib/wi_query.py:98` interpolates `{label_expr}` but is **allow-list
guarded** — `_ALLOWED_LABEL_EXPRS` (:77) with a `raise QueryError` before any SQL is
built (:91); `check_provisional_verification_lines.py:1386` interpolates `created_col`
drawn from a two-value set (`"created_at"` or `"NULL"`) computed from `pragma table_info`;
the three `codegraph/fk_cascade_probe.py` sites use internal schema names; the one shell
site (`test_consumer_required_helper.sh:314/327/382`) passes a literal fixture string.
No user-controlled value reaches SQL. `# nosec B608` / `noqa: S608` markers show the
sites were consciously audited.

## The single most dangerous unguarded path

**`scripts/audit/zero_findings_sweep.sh:362`** — the file-level `grep … && continue`.

It deletes nothing itself, which is exactly why it is the worst: it is the *instrument*
whose job is to prove the §11.4.287 guard was applied, and it exempts **84 % of the
corpus (673/801 files)** from that proof on the strength of an unrelated `mktemp`
token, while its emitted finding text claims a per-site verdict it never computed. The
original incident (`export HOME="$W/home"; rm -rf "$HOME"`) is precisely the shape it
misses, and D2/D3 are live instances it currently passes over. A false negative at the
gating layer reproduces the forensic condition §11.4.201(2) was written against: the
corpus is reported clean because the meter cannot see.

## Residual risks / not fully swept

- `scripts/gates/cm_unreferenced_gate_bound_or_retired.sh:413` — `rm -rf "$F/g" "$F/root"`
  with `F="$TMP/fx"` (:409); `$TMP`'s own assignment was not traced. Blast radius is
  `/fx/...` (negligible) and the site is test-class, so it is not counted above.
- The 19 unguarded bare-variable `rm -rf` sites in non-test scripts were examined
  individually; the ones not listed (`compute_badges.sh:327`, `control_needle.sh:312`,
  `suite_fanout.sh:127`, `gate_mutation_harness.sh:74`, `migrate.sh:2586`) all have a
  `mktemp … || die` or an explicit `[ -z ]`/`[ ! -d ]` check between assignment and use,
  and are therefore **not** findings.
- `submodules/` (third-party pins) were scanned for credential literals only, not for
  these six axes — not our code, and re-pinning is the remedy.
- A background tool emitted a `pi-lens` notice that
  `tests/release/pvl_property.py` (L97, UP031) changed during this audit. I did not edit
  it; recorded here rather than silently dropped.
