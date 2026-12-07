# test_gen_lumenignore.md — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T21:39:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [What it asserts](#what-it-asserts)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/lumen/tests/test_gen_lumenignore.sh` (a test, not a tool).

## Overview

Black-box test of `gen_lumenignore.py` that validates the generator THROUGH THE REAL LUMEN WALKER: it builds a
fixture repository, generates a `.lumenignore` from a scope file, runs `lumen index` against the stub embedder,
and then asserts the EXACT set of files Lumen actually indexed. Asserting the generator's output text alone would
let a subtle pattern bug through; asserting what the walker indexed cannot.

It also proves its own SKIP logic is load-bearing. When the real `lumen` binary is absent it exits 77 (the
full-suite runner's SKIP verdict) with a closed reason code, never a PASS; the M1/M2 self-checks below prove that
a SKIP cannot hide a real failure.

## Prerequisites

- The real `lumen` binary: `LUMEN_BIN=/path/to/lumen`, else the newest of
  `$HOME/.claude-shared/plugins/cache/claude-plugins-official/lumen/*/bin/lumen-linux-amd64`.
- `python3`, `curl`, `mktemp`, `sort`, `cmp`, `grep`, `seq`.
- No network: the embedder is the local `fake_ollama.py` on a random loopback port.

## Usage examples

```sh
bash test_gen_lumenignore.sh
LUMEN_BIN=/opt/lumen/bin/lumen bash test_gen_lumenignore.sh
LUMENIGNORE_TEST_TOPO_FORCE=absent bash test_gen_lumenignore.sh   # exercise the SKIP path
GEN_OVERRIDE=/tmp/broken_gen.sh bash test_gen_lumenignore.sh      # inject a generator
```

| Env | Meaning |
| --- | --- |
| `LUMEN_BIN` | the real lumen binary (required topology) |
| `LUMENIGNORE_TEST_TOPO_FORCE=absent` | test hook: force the absent-topology path without uninstalling |
| `GEN_OVERRIDE` | run another generator instead of `../gen_lumenignore.py` |
| `LUMENIGNORE_TEST_SELFTEST=1` | recursion guard used by the M1/M2 self-checks |

Measured on this host:

```text
topology ok LUMEN_BIN=/home/…/lumen/0.0.42/bin/lumen-linux-amd64
PASS: deterministic output
PASS: no catch-all pattern
PASS: control needle visible
PASS: lumen indexed exactly the scoped set
PASS: absent topology SKIPs with a closed reason (exit 77, never PASS) while a broken generator still FAILs (exit 1)
RESULT: PASS
→ exit 0
```

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every assertion passed (`RESULT: PASS`) |
| 1 | an assertion failed (`RESULT: FAIL`), including a SKIP whose reason code is outside the closed set |
| 2 | `mktemp -d` failed, so nothing was written |
| 77 | SKIP: the required topology (the real lumen binary) is absent. The last line is `SKIP reason=<closed code>` |

## What it asserts

| Assertion | Why it matters |
| --- | --- |
| the generator is DETERMINISTIC (two runs byte-identical) | a non-deterministic ignore file makes indexing irreproducible |
| no catch-all pattern (`*`, `**`, `**/*`, `/*`) is emitted | lumen refuses to index a root whose ignore file excludes everything — the failure mode a naive generator has |
| a control needle (`src_first/a.go`) is visible in the indexed set | proves the inspection instrument is not blind before the set comparison |
| the indexed set EQUALS the expected five files | the real assertion, made through the real walker |
| M1: forced-absent topology → `SKIP reason=hardware_not_present`, exit 77, never `RESULT: PASS` | a SKIP must not be laundered into a pass |
| M2: topology present + a broken generator (emits `**`) → `RESULT: FAIL`, exit 1, never a SKIP | a real failure must not be laundered into a skip |

## Edge cases — what a reader gets wrong

- **A 77 is not a pass and not a failure.** CI must treat 77 as "not evaluated"; counting it as green is exactly
  what the M1 self-check exists to prevent.
- **The suite runs itself twice** (the M1/M2 children) unless `LUMENIGNORE_TEST_SELFTEST=1`. The recursion guard
  is what stops it running forever.
- **It really indexes a repository** through lumen into a private `XDG_DATA_HOME` under the workspace, with
  `OLLAMA_HOST` pointed at a random port in 20000..39999. A port collision makes the embedder unreachable and the
  index assertion fails — a host-level flake, not a generator bug.
- **The fixture's expected set is hardcoded** (`README.md`, `dev/keep/c.py`, `docs/qa/n.md`, `docs/x.md`,
  `src_first/a.go`), so adding a file to the fixture without updating `want.txt` breaks the test.
- **`true` as a `textconv`** in the M2 fixture is deliberate: it makes the broken generator's catch-all pattern the
  only difference under test.
- **The cleanup trap kills the fake embedder and removes the workspace**, and the `mktemp` result is checked
  first — a previous review found the fixture being written under `/` when `mktemp` returned empty.

## Side effects

Creates one `mktemp -d` workspace, a private `XDG_DATA_HOME`/`XDG_CONFIG_HOME`, a Lumen index database inside it,
and one loopback listener; all removed on exit.

## Internal behaviour

Resolve `LUMEN_BIN` → measure the topology ONCE, independently of the code under test → validate the reason code
against the closed set → build a fixture repo with allow/deny scope JSON → generate the ignore file twice and
`cmp` → reject catch-all patterns → start `fake_ollama.py`, run `lumen index` with a private `XDG_*` → read
`project_files.relative_path` out of the index SQLite DB → control needle → set comparison → M1/M2 self-checks by
re-running the script.

## Related scripts

| File | Relation |
| --- | --- |
| [gen_lumenignore](gen_lumenignore.md) | The generator under test |
| [fake_ollama](fake_ollama.md) | The stub embedder this suite starts |
| [test_lumen_verify](test_lumen_verify.md) | The sibling Lumen suite (stub binary, no real index) |
| [lumen_verify](lumen_verify.md) | The golden-query verifier for a real index |

## Last verified

2026-12-04 (executed on this host with the real lumen 0.0.42 binary — the PASS block above is the real output,
exit 0, workspace removed).
