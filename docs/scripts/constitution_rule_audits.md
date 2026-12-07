# `scripts/lib/constitution_rule_audits.sh`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:55:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [The exception file](#the-exception-file)
- [Per-audit behaviour and honest boundaries](#per-audit-behaviour-and-honest-boundaries)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

The four built-in rule audits behind the §11.4.32 sweep: CONST-053 (`.gitignore` /
no versioned build artefacts), CONST-052 (§11.4.29 naming), CONST-050(A)
(§11.4.27(A) no fakes outside unit tests) and CONST-035 (anti-bluff pairing).

## Overview

CON-672. §11.4.32 lists six checks its post-pull sweep must run. Two were already
landed gates and the sweep delegates to them. The other four had **no**
implementation anywhere in the tree when this landed — measured, not assumed:
`ls scripts/gates | grep -iE 'gitignore|case|no_fakes|bluff'` returned zero hits.
This library is those four audits, written so the sweep can run them as separate
processes and so each can be exercised on its own by the meta-test.

**Every audit is an instrument that proves it can see.** A blind detector and a
clean tree both return silence, and silence must never be read as a pass
(§11.4.201(7), §11.4.273). So each audit runs a needle pair before it reports:
a synthetic offender that MUST be flagged, a synthetic clean entry that MUST NOT
be, and a non-empty work-list check. If a needle pair misbehaves the audit prints
`BLIND` and exits 2 — it never converts an instrument failure into a PASS.

## Prerequisites

- `bash` 4+ and coreutils; `git` only to enumerate tracked paths unless
  `CRA_FILE_LIST` supplies them; `awk`. No python, no network, no device.
- An optional exception file (default
  `<root>/config/constitution_rules_sweep_exceptions.tsv`).

## Usage

```bash
# as a library
. scripts/lib/constitution_rule_audits.sh
cra_list                                   # the four audit ids
cra_run const053_gitignore --root .        # one audit, in-process

# as an executable (how the sweep calls it — one process per audit)
bash scripts/lib/constitution_rule_audits.sh --list
bash scripts/lib/constitution_rule_audits.sh const053_gitignore --root . --max-offenders 25
bash scripts/lib/constitution_rule_audits.sh const052_case --root /tmp/fixture --quiet
CRA_FILE_LIST=/tmp/paths bash scripts/lib/constitution_rule_audits.sh const050a_mock_from_production --root /tmp/fixture
CRA_REGISTRY=/tmp/reg.tsv bash scripts/lib/constitution_rule_audits.sh const035_antibluff_pairing --root /tmp/fixture
```

Exit codes: `0` PASS, `1` FAIL, `2` BLIND, `3` SKIP (empty scope), `4`
configuration error (bad argument, malformed exception or registry file).

Output is one `PASS|FAIL|BLIND <RULE> — …` verdict line, directed
`FAIL: <rule> — <what> at <path>` offender lines in the shape §11.4.32(3)
requires, and an `AUDIT|<id>|<verdict>|<offenders>|<checked>` machine line.

## The exception file

An exception is not a suppression; it is a classified, written-down reason why a
path that matches a forbidden pattern is legitimately tracked. The reason class
is closed and validated (an unknown class or an empty justification is a
configuration error, never a silent skip):

| Class | Meaning |
| --- | --- |
| `captured-evidence` | a run transcript / screenshot / log the corpus mandates be kept (§11.4.5, §11.4.69, §11.4.108) — not a build derivative |
| `fixture` | a test fixture that must reproduce an upstream shape verbatim |
| `tooling-state` | tracked state that code READS at run time |
| `vendored` | a third-party artefact whose layout we do not own |
| `placeholder` | an explicitly allowed placeholder (§11.4.30 allows `.env.example`) |
| `test-tooling` | a §1.1 mutation-proof / test-support module living beside the code it proves |

## Per-audit behaviour and honest boundaries

**`const053_gitignore`** — a closed class list (build artefacts, caches, temp
files, secrets, generated logs, IDE state) matched as shell globs against tracked
paths. `.env.example` is skipped by rule. Boundary: it classifies by PATH, not by
content — whether a file's contents are secret is §11.4.10's credential scan, a
different instrument.

**`const052_case`** — DIRECTORY names only, which is §11.4.29's own subject
("Submodules and directories"). Dot-prefixed segments are exempt because tool
state directories (`.git`, `.claude-plugin`, `.codegraph`, `.opencode`, `.helix`)
are named by the tool that owns them. Boundary, printed on every run as a
`NOT-CHECKED` line: the FILE-name half is deliberately not enforced. Measured on
the tree this landed against, 2 250 tracked file names carry uppercase
characters, overwhelmingly conventional (`README`, `CHANGELOG`, `AGENTS`),
language-mandated, or quoted fixture names. A file-name check on that population
is a false-positive refusal machine (§11.4.201(1)), so the half is declined
visibly rather than tuned until green.

**`const050a_mock_from_production`** — one ERE, shared by the scan and the needle
pair, applied with a single batched `grep -nHE` over non-test sources; test,
fixture, `prove_*` and `tests_support*` paths are classified test-class.
Boundary: a text instrument — a mock reached through `importlib`, `eval` or a
plugin registry is not seen.

**`const035_antibluff_pairing`** — every `gate`-row of the sweep's registry must
carry a paired §1.1 mutation test, because a gate nobody has shown able to fail
is unvalidated instrumentation (§11.4.115(F)). Existence is required;
executability is not (this repository invokes tests as `bash <file>`), and a
non-executable pairing is reported as a `NOTE`. Boundary: it audits the pairing's
existence, not the mutation test's quality.

## Edge cases

- Empty path enumeration, an unreadable file list, a failed needle pair, or an
  empty candidate set → BLIND, never PASS.
- A malformed exception row (wrong field count, unknown class, empty
  justification) → exit 4 for the whole file, so one bad row cannot silently
  disable a check for a single audit.
- `CRA_FILE_LIST` changes only the SOURCE of paths, never the matcher — which is
  what makes it safe for the meta-test's hermetic plants.
- Performance traps already paid for and documented in-source: a per-path
  command substitution (12 660 forks ≈ 57 s) and a per-segment `grep` fork
  (≈ 73 s) were both measured and removed; the audits now complete in seconds.

**`gate_coverage`** — the §11.4.32 sweep-coverage audit (added 2026-12-05). It
enumerates the gate population (`scripts/gates/*.sh` at DEPTH 1, minus the §1.1
`*_mutation_test.sh` pairs) and asserts every gate is BOUND — either registered in
`config/constitution_rules_sweep.tsv` (so it runs) or declared in
`config/constitution_rules_sweep_unregistered.tsv` with a class from a closed set
and a non-empty reason. It reports three defect classes: a gate in NEITHER file;an unregistered declaration naming a file that does not exist (a stale claim that
narrows the census while looking like diligence); and a gate that is BOTH
registered and declared unregistered (a contradiction — neither file may win
silently). Boundary: it proves the two sets PARTITION the tree and that every
recorded class is in the closed set with a stated reason. It does NOT prove a
registered gate is correct, nor that a recorded reason is a *good* one — that is
a review obligation (§11.4.142). Depth-1 is load-bearing: `scripts/gates/lib/`
holds sourced helpers and `scripts/gates/fixtures/` holds test fixtures; a
recursive glob reported 44 of them as unbound, which is also the measured proof
that this audit can FAIL rather than always pass.

## Related scripts

- `scripts/verify-all-constitution-rules.sh` — the caller (the §11.4.32 sweep).
- `config/constitution_rules_sweep.tsv`, `config/constitution_rules_sweep_exceptions.tsv`.
- `tests/constitution/test_verify_all_constitution_rules_mutation.sh` — plants a
  violation for each of these five audits and asserts the sweep FAILs.
  `gate_coverage`'s plant lives in `test_verify_all_constitution_rules.sh`
  (A16-A20), because a builtin row carries `-` in the registry's paired column.

## Last verified

2026-12-05 — `gate_coverage` added and verified: `PASS` over 372 gate scripts
(285 registered, 87 declared with a closed-class reason), ~2.9 s; and it FAILs on
a planted orphan gate, a stale unregistered row, and a class outside the closed
set (the configuration-error path). The pre-existing four audits were last
measured on the 2026-12-05 tree: CONST-053 `FAIL (2 offenders / 12 660 paths)`,
CONST-052 `FAIL (1 offender / 1 632 dirs)`, CONST-050(A) `PASS (1 130 non-test
sources)`, CONST-035 `PASS`. Needle pairs verified by the meta-test's clean
controls (each clean fixture reports PASS, each planted violation reports FAIL).
