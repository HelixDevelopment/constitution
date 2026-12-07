# CON-035 — env-census BASH misses: reproduction, fix, and evidence

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T17:22:00Z |
| Status | active |
| Status summary | Evidence record; header authored retroactively for §11.4.44 |


## Table of contents

- [1. Reproduction (RED, on the pre-fix instrument)](#1-reproduction-red-on-the-pre-fix-instrument)
- [2. Fix (root cause, not the instance)](#2-fix-root-cause-not-the-instance)
- [3. Blast radius (like-for-like, both instruments run from the SAME location)](#3-blast-radius-like-for-like-both-instruments-run-from-the-same-location)
- [4. Test](#4-test)
- [5. Honest boundary / open findings](#5-honest-boundary-open-findings)


Instrument: `scripts/gates/lib/gate_env_census.py` (the §11.4.201(6)-(8) ambient-environment census).
Item: CON-035 — "env-census BASH misses: (a) a line continuation after a builtin, (b) a quote-spliced command name
(`ba""sh`), (c) false positives on string literals that merely mention the name."

## 1. Reproduction (RED, on the pre-fix instrument)

The census's own docstring listed `` `bash -c '...$X'` / `sh -c` strings run as child programs `` among the covered
forms. Measured 2026-12-06 on HEAD (6880453a) — a fixture with the three named shapes plus a carrier — the instrument
reported NOTHING, i.e. it never scanned the child program at all:

```
$ cat /tmp/x/c.sh
#!/usr/bin/env bash
bash -c 'echo $AMBIENT_CHILD_ONE'
builtin \
  bash -c 'echo $AMBIENT_AFTER_BUILTIN'
ba""sh -c 'echo $AMBIENT_SPLICED'
echo "docs: bash -c 'echo \$AMBIENT_IN_STRING'"
$ python3 scripts/gates/lib/gate_env_census.py /tmp/x/c.sh ; echo rc=$?
rc=0                       # <-- zero rows: no read reported
```

Same fixture with the suite added to the test (`tests/gates/test_gate_env_census_shell_child.sh`) run against the HEAD
instrument (census stashed) — 5/5 golden-TRUE cases FAIL, the 4 golden-FALSE carriers pass:

```
$ git stash push -- scripts/gates/lib/gate_env_census.py && bash tests/gates/test_gate_env_census_shell_child.sh
FAIL plain-child: $AMBIENT_PLAIN reported as an ambient read of the file
FAIL builtin-continuation: $AMBIENT_AFTER_BUILTIN reported as an ambient read of the file
FAIL spliced-word: $AMBIENT_SPLICED reported as an ambient read of the file
FAIL after-semicolon: $AMBIENT_SEMI reported as an ambient read of the file
FAIL env-prefix: $AMBIENT_ENVPFX reported as an ambient read of the file
PASS literal-mention ... PASS child-local ... PASS no-read ... PASS heredoc ...
RED EXIT=2   (setup error on the mutation case: there is no scan line to mutate pre-fix — expected)
```

## 2. Fix (root cause, not the instance)

A `(ba|z|da|k)?sh -c` command word whose PROGRAM is the quoted region opening right after it runs in a CHILD shell,
which expands `$NAME` inside text the outer shell treats as literal. `split_code` classified that text as literal and
never scanned it for `$NAME`.

- `RE_SH_CHILD` + `is_sh_child_program()`: command-position anchored (like `RE_NONJQ_CMD`) and matched against the
  backslash-continuation-joined prefix with empty quote pairs flattened, so
  (a) `builtin \` + newline + `bash -c` matches (the `logical` line joins the physical lines),
  (b) `ba""sh -c` matches after quote flattening,
  (c) a `bash -c` that only appears inside a string literal does NOT match — inside `"` a `'` opens no region, and the
  anchor demands command position.
- `split_code(text, regions, shc)`: a third per-line output list carrying the text of every such region.
- `census()`: the shell-read classifier was factored into `note_read()` and is applied to those region texts too, with
  one child-only rule — a name the program assigns for itself (`; v=...`) is not an ambient read of the file.

Owner classification is untouched, so the jq whole-environment rule still treats a `sh -c` region as non-jq text.

## 3. Blast radius (like-for-like, both instruments run from the SAME location)

```
$ cp <HEAD census> /tmp/cens/oldcopy.py ; cp <fixed census> /tmp/cens/copy.py
$ python3 /tmp/cens/oldcopy.py scripts/gates/*.sh | sort > /tmp/old.txt   # 223 rows
$ python3 /tmp/cens/copy.py    scripts/gates/*.sh | sort > /tmp/new.txt   # 224 rows
```
Exactly ONE new row, zero lost:
`scripts/gates/cm_agent_type_label.sh  v  ambient  321` — `bash -c '. "$1"; canon_to v "$2" && printf "%s" "$v"'`: a
fail-closed true positive (the program reads `v` and never assigns it; the assignment lives in a sourced function).

Where the mutation is verified: `tests/gates/test_gate_env_census_shell_child.sh` re-runs the golden-TRUE case against
a copy of the census with the scan loop emptied (`# MUT`) and asserts it goes QUIET, plus a control asserting the
mutated instrument still reports a plain script-level read (so the mutation is not simply a crash).

## 4. Test

`tests/gates/test_gate_env_census_shell_child.sh` — 5 golden-TRUE (plain, continuation after `builtin`, spliced word,
after `;` with `sh -c`, `FOO=1 bash -c` wrapper), 4 golden-FALSE-with-carrier (string-literal mention, child-local
assignment, no read, quoted heredoc), 2 paired-mutation cases. Result after the fix:

```
$ bash tests/gates/test_gate_env_census_shell_child.sh
... 11 passed, 0 failed   (exit 0)
```

Regression of the existing census suites: `tests/gates/test_gate_env_census_jq_regions.sh` → 52 passed, 0 failed,
5 known-failure (pre-existing, tracked CON-047).

## 5. Honest boundary / open findings

- `sh -ec '...'` (combined flags) and a program held in a variable are still NOT seen — documented as known false
  negatives in the source, not closed here.
- `CM-GATE-ENV-READS-ALLOWLISTED` reports `VERDICT: BLIND` on this corpus (`UNRESOLVED-SOURCE
  scripts/gates/cm_tracked_symlink_not_absolute.sh:372 "$ROOT/$LIB_REL"`). Measured with the HEAD census too: the
  BLIND verdict is PRE-EXISTING and unchanged by this fix, so the gate could not serve as the pass/fail signal here.
