# gate_env_override.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:15:21Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [The decision table](#the-decision-table)
- [Contract — what a caller must set, what it may read](#contract-what-a-caller-must-set-what-it-may-read)
- [Exit codes / return values](#exit-codes-return-values)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

**This is a library. It is `source`d, never executed.** Mode `rw-rw-r--`.

`scripts/lib/gate_env_override.sh` guards the **verdict-affecting ambient environment** of gates
(§11.4.201(6)–(8); §11.4.276 review round 8, class F1).

The problem it answers: a gate verdict — `FAIL`→`PASS`, or *what is scanned* — must never be changeable by a
stray environment variable. The named shapes are a baseline that lists every offender, an exclude list that
prunes the offenders, a scan root pointing at an empty directory, a fake interpreter or tool that exits 0, or a
lowered threshold. Any of those turns a real failure into a clean green.

The rule is therefore: **every verdict-bearing variable a gate reads goes through `cm_gate_env_set`**, and every
*other* ambient read must be listed — with a kind and a justification — in `config/gate_env_allowlist.tsv`, which
`scripts/gates/cm_gate_env_reads_allowlisted.sh` checks **statically** against every gate.

An explicit **CLI flag is not an ambient variable** and stays honoured by each gate: the operator typing
`--root X` is a deliberate act, while an inherited `SCAN_ROOT=X` is not.

## Prerequisites

- `bash`, `readlink` (with `-m`, a GNU coreutils option).
- Sourced by a gate before it reads any verdict-affecting variable.
- For the census side: `config/gate_env_allowlist.tsv` and `scripts/gates/lib/gate_env_census.py`.

## Usage examples

```bash
. scripts/lib/gate_env_override.sh

# a value-kind override: baseline / exclude list / threshold
cm_gate_env_set BASELINE  GATE_BASELINE_FILE  "$DEFAULT_BASELINE"  value
cm_gate_env_set EXCLUDES  GATE_EXCLUDES       ""                   value

# a path-kind override: a scan root, trusted only inside the temp root (tests)
cm_gate_env_set SCAN_ROOT GATE_SCAN_ROOT      "$DEFAULT_ROOT"      path \
  --test-root "$SANDBOX"

# a path-kind override that is ALSO honoured outside test mode, for one exact production path
cm_gate_env_set SCANNER   GATE_SCANNER_BIN    "/usr/bin/real"      path \
  --trusted /usr/bin/real

# print which overrides were honoured, in the verdict line
echo "VERDICT: PASS (overrides: ${CM_GATE_OVERRIDES_HONOURED:-none})"
```

## The decision table

`cm_gate_env_set <outvar> <ENV_NAME> <default> <kind: value|path> [--test-root DIR]… [--trusted ABS_PATH]…`

| Situation | Result |
| --- | --- |
| `ENV_NAME` unset or empty | `<default>` is used, **no note** |
| `kind=path` and the value resolves (`readlink -m`) to **exactly** a `--trusted` path | **honoured**; the **resolved absolute** path is returned |
| `HELIX_TEST_MODE` is exactly `1` **and** (`kind=value`, **or** `kind=path` and the resolved path lies strictly under the temp root `${TMPDIR:-/tmp}` (itself resolved; a temp root of `/` is refused) or under a resolved `--test-root`) | **honoured**; the resolved absolute path is returned for `path` |
| anything else | **ignored** with a stderr note; `<default>` is used (**fail closed**) |

An honoured override is **never invisible**: its name is appended to `CM_GATE_OVERRIDES_HONOURED` (which a gate
may print in its verdict line) and a stderr note `gate_env_override: honouring …` is printed.

## Contract — what a caller must set, what it may read

- **Must** pass the four positional arguments; extra options are `--test-root DIR` and `--trusted ABS_PATH`,
  both repeatable.
- **May read** `CM_GATE_OVERRIDES_HONOURED` afterwards (comma-separated variable **names**, never values). The
  library reassigns it from empty, so a leaked value cannot forge a verdict line.
- **Ambient variables consulted**: the named `ENV_NAME` itself, `HELIX_TEST_MODE`, `TMPDIR`.

## Exit codes / return values

`cm_gate_env_set` returns `0` in every case — it is a setter, not a checker. The *gate* is what must fail closed,
and it does so by receiving the safe default. It sets the caller's variable via `printf -v` (no subshell, so the
value reaches the caller), and prints its notes on **stderr** so stdout stays machine-parsable.

## Edge cases

- **`HELIX_TEST_MODE=1` is the only real barrier — and it is itself an ambient variable.** A shell that exports
  `HELIX_TEST_MODE=1` re-opens every guarded override: `value` kind entirely, and `path` kind for temp /
  test-root paths. The guard defends against a **stray or leaked single override**, not against an actor who sets
  the test switch on purpose. That is why honoured overrides are always announced.
- **A relative path is never returned as typed.** For `kind=path` an honoured value is returned as the
  **resolved absolute** path, because otherwise the check and the use would depend on two different working
  directories.
- **`readlink -m` missing** (non-GNU host) — every path override resolves to `""` and is ignored, i.e. fail
  closed. A path override cannot be honoured on such a host at all.
- **A temp root of `/`** is refused even under `HELIX_TEST_MODE=1`, otherwise every absolute path would qualify.
- **Time-of-check/time-of-use** — the temp-root check is lexical-after-resolution at call time; a path swapped for
  a symlink afterwards is **not** re-checked. Narrowed, not closed, and stated.
- **Only routed variables are guarded.** The census gate is what makes "every other read is allowlisted" true,
  and it is a static, text-level instrument — so a dynamically constructed variable name can evade it.
- **A child process inherits the whole environment.** A tool or interpreter the gate *runs* reads its own
  variables; the census covers the gate and the libraries it sources, not the programs it starts.
- **`set -e` callers** — the code uses an `if` rather than `"$([ … ] && echo …)"`, because that substitution
  returns 1 for `kind=value` and a `set -e` caller would exit.

## Internal behaviour

1. Captures the four positional arguments, then parses the remaining ones into `__troots` / `__trusted`.
2. Reads the named variable with indirect expansion; an unset/empty value short-circuits to the default.
3. For `kind=path`, resolves the value with `readlink -m` and, if any `--trusted` entries exist, compares against
   each resolved trusted path (an exact match sets `__ok=2`).
4. If not already trusted and `HELIX_TEST_MODE=1`, applies the value/temp-root/test-root rule (`__ok=1`),
   recording why not (`__why`) when it does not qualify.
5. On success it appends the variable **name** to `CM_GATE_OVERRIDES_HONOURED`, writes the value (resolved
   absolute for `path`) into the caller's variable, and prints the honouring note distinguishing
   `(trusted production path)` from `(HELIX_TEST_MODE=1)`.
6. On failure it prints the ignoring note naming the variable and the reason, and writes the default.

## Related scripts

- `scripts/gates/cm_gate_env_reads_allowlisted.sh` — the census gate that proves every other ambient read is
  allowlisted.
- `scripts/gates/lib/gate_env_census.py` — the static, text-level instrument behind that gate.
- `config/gate_env_allowlist.tsv` — the allowlist data (variable, kind, justification).
- `scripts/lib/constitution_layout.sh` — the sibling "no ambient surprise" resolver (scrubs repo-selecting
  `GIT_*` rather than verdict-affecting gate inputs).
- `scripts/lib/default_scan_root.sh` — the resolver a scanner gate should use *instead of* an inherited scan-root
  variable.

## Last verified

2026-12-04 — `bash -n scripts/lib/gate_env_override.sh` → exit 0 (a library: sourced, not executed).

Behaviour a reader can repeat (the guard must fail closed without the test switch):

```bash
bash -c '. scripts/lib/gate_env_override.sh; GATE_BASELINE_FILE=/tmp/evil.tsv; \
  cm_gate_env_set B GATE_BASELINE_FILE /real/default.tsv value; echo "B=$B"; \
  echo "honoured=${CM_GATE_OVERRIDES_HONOURED:-none}"'
```

Expected: a stderr line `gate_env_override: ignoring GATE_BASELINE_FILE (a verdict-affecting override needs
HELIX_TEST_MODE=1); using the real default`, then `B=/real/default.tsv` and `honoured=none`.
