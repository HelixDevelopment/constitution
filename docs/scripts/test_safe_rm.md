# test_safe_rm.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [API surface](#api-surface)
  - [Exit codes](#exit-codes)
  - [Output](#output)
- [Sharp edges — these look like bugs and are not](#sharp-edges-these-look-like-bugs-and-are-not)
  - [Known gaps (reported, not worked around)](#known-gaps-reported-not-worked-around)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

**This is a test harness. It is executed, never `source`d.** Mode `rw-rw-r--`.

`scripts/lib/test_safe_rm.sh` is the test suite for `scripts/lib/safe_rm.sh`, the runtime layer of
§11.4.287. It proves that `safe_rm_rf` refuses the shapes that turn one empty variable into an
unbounded delete, and that it deletes when it is supposed to.

The interesting part is that this suite tests a **delete helper**, so the suite itself could delete
something real if the helper under test were broken. Its own safety design is therefore part of what
it is:

- all scratch lives under ONE `mktemp -d` root, verified non-empty and strictly inside the resolved
  temp base before anything else runs;
- `$HOME` is **never reassigned** — a fake home inside the sandbox is declared through
  `SAFE_RM_EXTRA_HOMES`, which the helper treats exactly like `$HOME`;
- a **fake `rm` is placed first on `PATH`**. It logs every call and deletes only paths strictly
  inside the sandbox; anything else is logged `BLOCKED` and left untouched. Refusal cases assert that
  the fake `rm` was never invoked at all;
- cleanup is a Python `realpath` check (strictly inside the temp base + a marker file present)
  followed by `shutil.rmtree` — never a shell `rm -rf` on a variable.

## Prerequisites

- `bash`, `python3`, `mktemp`, `readlink -m`, `chmod`, `find`.
- `scripts/lib/safe_rm.sh` and `scripts/lib/protected_paths.list` **next to this file**.
- `TMPDIR` (if set) must resolve inside a writable temp base; the sandbox is created inside it.
- A `PATH` the suite can prepend to (it installs the fake `rm` at `$SB/bin/rm`).

## Usage examples

```bash
# full suite (267 assertions, ~2 min)
bash scripts/lib/test_safe_rm.sh
# → "safe_rm tests: pass=267 fail=0", exit 0

# check the exit status explicitly — this is what a gate does
bash scripts/lib/test_safe_rm.sh >/dev/null 2>&1; echo "rc=$?"     # → rc=0
```

There is no argument and no environment knob that changes which library is tested — see the sharp
edges.

## API surface

This tool takes **no arguments**. All arguments are silently ignored.

| Item | Meaning |
| --- | --- |
| *(no flags, no positional arguments)* | Any argument passed is accepted and has no effect. |

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Every assertion passed (`fail=0`). |
| 1 | At least one assertion failed. The `RESULT` line names `fail=<n>`. |
| 99 | **Sandbox abort** — the suite refused to run at all, because one of its own safety preconditions failed (see below). Never reported as a pass. |

### Output

`pass <name>` / `FAIL [<name>]` per assertion, then a final
`safe_rm tests: pass=<n> fail=<n>`.

The three `exit 99` preconditions each print an `ABORT:` line naming the reason:

| `ABORT:` reason | Trigger |
| --- | --- |
| `mktemp -d returned '…'` | `mktemp -d` produced an empty string or `/`. |
| `sandbox … is not inside <TMPBASE>` | The resolved sandbox is not a strict child of the resolved `TMPDIR`. Catches a `TMPDIR` that resolves to `/` or to a symlink that escapes. |
| `fake rm is not first on PATH` | `command -v rm` is not the sandbox's fake `rm`, so the suite cannot guarantee its deletions are contained. |

## Sharp edges — these look like bugs and are not

- **Exit 99 is not a failure, it is a refusal.** A 99 means "I could not establish a safe sandbox, so
  I did not test anything". Treating 99 as a pass is a real hazard; treating it as a test failure is
  also wrong — it needs the environment fixed, not the library.
- **The suite OWNS `PATH`.** It prepends `$SB/bin` so that `rm` is its own instrumented fake. An
  outer harness that rewrites `PATH`, or a shell function named `rm` exported into the environment,
  will trip the `fake rm is not first on PATH` abort. That abort is deliberate: without it the suite
  could be silently deleting real files.
- **A refusal case asserts the fake `rm` was NOT called at all**, not merely that the path survived.
  A helper that deletes and then undoes it would pass a path-existence check but fails here.
- **`HOME` is never touched.** If you are debugging a refusal and reach for `export HOME=…`, you are
  reproducing the 2026-10-23 incident rather than testing against it. Use `SAFE_RM_EXTRA_HOMES`.
- **Cleanup refuses when its marker file is missing.** The sandbox root carries
  `.safe_rm_test_sandbox`; if that marker is gone the Python cleanup exits with
  `refusing, sandbox marker missing` and leaves the tree behind. A leftover `/tmp/tmp.*` directory
  after an odd run is that refusal working, not a leak in the suite.

### Known gaps (reported, not worked around)

- **Arguments are silently ignored, so this suite cannot be pointed at another copy of the library.**
  Its two sibling suites both accept a lib-under-test override — `test_user_bus_env.sh` takes a
  helper path as `$1`, and `test_tmp_run_dir.sh` honours `TMP_RUN_DIR_LIB_UNDER_TEST`. This one has
  neither (`LIB="$HERE/safe_rm.sh"` is hardcoded), while still building mutated copies of the library
  internally for its mutation cases. The practical consequence: **a RED proof against a deliberately
  broken `safe_rm.sh` is not possible through this entry point**, and `bash test_safe_rm.sh --bogus`
  exits **0** having tested the unchanged library — which reads like "the flag was accepted" when
  nothing about the target changed.
- **No in-source documentation block.** §11.4.18 requires a `Purpose / Usage / Inputs / Outputs /
  Side-effects / Dependencies / Cross-references` block at the top of every script; this file's
  header is a descriptive comment set without the mandated field banners, so
  `CM-SCRIPT-DOCS-RATCHET` counts it in `missing_insource`.

## Internal behaviour

- **The fake `rm` is a Python program, and its policy is environment-driven.** It reads
  `SAFE_RM_TEST_SB` (the sandbox root) to decide what is inside, and `FAKE_RM_NODELETE=1` makes it log
  without deleting. The mutation cases use that second switch to assert a mutant was rejected
  *before* anything was deleted.
- **Mutation testing is done in-process, not by editing the file.** `load_mutant` does
  `unset -f safe_rm_rf`, then `. <mutant>`, then checks `declare -F safe_rm_rf` still exists; if the
  mutant fails to load it exits 97. Each `mutate` applies a targeted source edit to a temp copy and
  the suite then runs the helper **in a subshell** so the mutated function does not leak into later
  cases. Three mutants are required to be caught (M1 protected-child, M2 empty-argument, M3
  lexical-path validation), and each has a paired control that re-runs the *unmutated* library and
  asserts the same message still appears.
- **`readlink` is faked too** (`$SB/rlbin/readlink`), and a `READLINK_FAIL` marker word in an argument
  makes the fake fail. That is how the suite exercises the helper's "I could not resolve this path"
  branch without needing a genuinely broken `readlink` on the host.
- **`refuse` and `allow` helpers compare the fake-`rm` call count before and after**, so "refused"
  is measured as "the delete instrument was never touched" rather than inferred from the exit code
  alone.

## Related scripts

- `scripts/lib/safe_rm.sh` — the library under test.
- `scripts/lib/protected_paths.list` — its protected-path data; the suite reads it directly.
- `scripts/lib/test_tmp_run_dir.sh` — the sibling suite for `tmp_run_dir.sh`, and the closer model
  for how a lib-under-test knob should work.
- `scripts/lib/test_user_bus_env.sh` — sibling suite that takes a helper path as `$1`.
- `scripts/hooks/guard-destructive-paths.py` — the preventive PreToolUse counterpart of the library.
- Gate: `CM-SAFE-RM`-class checks live in the pre-build sweep; see
  `scripts/gates/cm_script_docs_ratchet.sh` for the documentation debt on this file.

## Last verified

2026-12-05 — on `fc992286`:

- `bash scripts/lib/test_safe_rm.sh` → `safe_rm tests: pass=267 fail=0`, exit **0**, 2m05s.
- `bash scripts/lib/test_safe_rm.sh --bogus` → identical `pass=267 fail=0`, exit **0** — the
  ignored-argument gap reproduced.
- Mutation cases M1/M2/M3 each printed `ok`, each with its unmutated control passing.
