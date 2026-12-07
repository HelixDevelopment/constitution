# safe_rm.sh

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
- [Contract — what a caller must set, what it may read](#contract-what-a-caller-must-set-what-it-may-read)
- [Exit codes / return values](#exit-codes-return-values)
- [What is refused (nothing is deleted)](#what-is-refused-nothing-is-deleted)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

**This is a library. It is `source`d, never executed.** Mode `rw-rw-r--`.

`scripts/lib/safe_rm.sh` is the **runtime layer of §11.4.287**. Source it and call
`safe_rm_rf <path>...` instead of a bare recursive delete.

It exists because of a measured incident (2026-10-23): a review subagent ran
`W="$2"; export HOME="$W/home"; rm -rf "$HOME"` with the arguments empty, so `$HOME` became `/home` and a
recursive delete ran with the operator's own rights against `/home` until a timeout killed it. One empty variable
became an unbounded delete. `safe_rm_rf` refuses that shape, and about two dozen others, before deleting
anything.

The counterpart is `scripts/hooks/guard-destructive-paths.py`, a **PreToolUse** guard that blocks the same class
of command before it is ever run. This library is the last line of defence *inside* a script; the guard is the
preventive layer. They are deliberately **separate data**: the guard carries its own (larger) built-in set, and a
test checks only one direction of alignment.

## Prerequisites

- `bash`, `readlink` (with `-m`), `awk`, `rm`, `dirname`.
- `scripts/lib/protected_paths.list` **next to this file** must exist, be readable, and contain at least one
  absolute entry. If it is missing, unreadable or malformed — or if this library was sourced without a real file
  path (for example by `eval` of its text) — **every call is refused** (fail closed).
- `HOME` must be set and absolute (an unset or relative `HOME` is a config error, refused).
- `TMPDIR`, if set, must be absolute.

## Usage examples

```bash
. "$REPO/scripts/lib/safe_rm.sh"

# a plain recursive delete of a scratch directory
safe_rm_rf "$SB" || exit $?

# several targets; all are validated before ANY is deleted
safe_rm_rf "$SB/a" "$SB/b"

# restrict deletion to a sandbox (strongly recommended in tests)
SAFE_RM_ALLOWED_ROOTS="$SB" safe_rm_rf "$SB/work"

# a fake home without reassigning HOME
SAFE_RM_EXTRA_HOMES="/tmp/fakehome" SAFE_RM_ALLOWED_ROOTS="/tmp/fakehome" \
  safe_rm_rf "/tmp/fakehome/build"

# a deeper minimum, for a stricter script
SAFE_RM_MIN_DEPTH=5 safe_rm_rf "$SOMEWHERE"
```

## Contract — what a caller must set, what it may read

| Variable | Meaning |
| --- | --- |
| `SAFE_RM_EXTRA_HOMES` | colon-separated absolute dirs treated exactly like `$HOME` (lets a test use a fake home without reassigning `HOME`). Not glob-expanded; a relative entry is a config error. |
| `SAFE_RM_EXTRA_HOME_ROOTS` | colon-separated absolute dirs whose **direct children** are user homes (like `/home` and `/Users`, which are always included together with their symlink-resolved forms). |
| `SAFE_RM_MIN_DEPTH` | non-negative integer, **no leading zeros**, at most 3 digits, default `3`. |
| `SAFE_RM_ALLOWED_ROOTS` | opt-in allow-list of absolute roots. Not glob-expanded; a relative entry is a config error; when the variable is **set** it must yield at least one entry (an empty value fails closed). |

Set by the library, read by callers if useful: `_SRM_ABS` / `_SRM_REL` (the parsed list), `_SRM_ERR` (why list
loading failed).

## Exit codes / return values

`safe_rm_rf` **returns** rather than exiting:

| Return | Meaning |
| --- | --- |
| `0` | every target was validated and deleted (or did not exist) |
| `2` | **REFUSED** — a rule failed or a configuration is invalid; **nothing was deleted** |
| other | the exit status of `rm` when the delete itself failed part-way |

Atomicity is split and that distinction matters: **validation is atomic** (all targets are checked before any
delete, so one bad argument means nothing is removed), but **deletion is not** (if `rm` fails on argument *k*,
arguments 1..*k*-1 are already gone and the function returns `rm`'s status without trying the rest).

## What is refused (nothing is deleted)

- An **empty or unset** target (the incident shape).
- An **option-like** target (starts with `-`), a target containing a **newline**, or one whose last component is
  `.` or `..`.
- A target not resolvable by `readlink -m`, or not absolute after resolution.
- The **filesystem root**, or any absolute entry of `protected_paths.list`.
- A **direct child of `/home` or `/Users`** (i.e. a user home directory), and any home root itself.
- A **home directory** (`$HOME` or any `SAFE_RM_EXTRA_HOMES` entry) or an **ancestor** of one.
- A **protected home-relative child** of such a home — the `~/` entries of the list, for example `~/scripts`,
  `~/Projects`, `~/.ssh`, `~/.claude*`.
- The **temp root itself** (`$TMPDIR`, default `/tmp`).
- A path **shallower than `SAFE_RM_MIN_DEPTH`** components (a path strictly below the temp root counts as deep
  enough).
- A path **outside every `SAFE_RM_ALLOWED_ROOTS`** entry, when that variable is set.
- An invalid configuration of any variable above.

## Edge cases

- **Lexical vs resolved path.** Every rule is applied to the **lexical** path (parents resolved, last component
  **not** followed — because that is what `rm` removes) and, when the argument ends in `/`, **also** to the fully
  resolved path. So `link/` is refused when the link points at a protected path, while a plain `link` (no slash)
  is removable as a link. This is **deliberately conservative**.
- **A temp root that is, or contains, a home or a home root** buys **no** depth bonus, so `TMPDIR=$HOME` cannot
  make everything beneath it "deep enough". `TMPDIR=/usr` likewise buys nothing, because it is a protected path.
- **Absolute list entries match exactly, not as subtrees.** System subtrees deeper than a listed entry (for
  example `/usr/local/lib`) are guarded only by the depth rule and the allow-list.
- **Unlisted direct children of a home are not protected.** The header states this explicitly and names the gap:
  the guard protects `Documents`, `Desktop`, `Downloads`, `Pictures`, `Music`, `Videos`, `Obsidian`, `bin`, `go`,
  `opt`, `Android`, `.git`, `.aws`, `.kube`, `.docker`, `.password-store`, but those are **absent from
  `protected_paths.list`**, so `safe_rm_rf` can delete them. Tracked gap (2026-10-26), recorded rather than
  papered over.
- **A missing/non-file/renamed copy of this library** is refused: the list is trusted only when this file really
  is a regular file named `safe_rm.sh` (symlinks resolved). An `eval`-loaded copy reports the caller as
  `BASH_SOURCE` and is refused.
- **The check-to-use race** (a parent directory swapped for a symlink between validation and `rm`) is
  **narrowed but not closed** — stated in the header, not hidden.
- **A target that does not exist** is skipped silently on the delete pass (validated, then `[ -e ] || [ -L ]`
  short-circuits).

## Internal behaviour

1. At source time it resolves `BASH_SOURCE[0]` with `readlink -f`, requires the basename to be `safe_rm.sh`, and
   derives `_SAFE_RM_LIST` as `protected_paths.list` beside the **real** file.
2. `_safe_rm_load_list` parses the list into `_SRM_ABS` (absolute entries plus their resolved forms, trailing
   slashes stripped) and `_SRM_REL` (single-component `~/` patterns), rejecting any bad line and requiring at
   least one absolute entry.
3. `_safe_rm_split_abs` validates each colon list: no newline, every entry absolute, no glob characters, and at
   least one entry when the variable is set.
4. It computes the temp root, decides whether the **temp-root depth bonus** applies, and collects `homes`
   (`$HOME` + extras) and `hroots` (`/home`, `/Users` + resolved forms + extras).
5. For each argument it refuses the option/newline/`.`/`..` shapes, computes the lexical path, and — for a
   trailing-slash argument — also the resolved path, then applies the root / protected-path / home-root /
   home-ancestor / home-child / temp-root / depth / allow-list rules to **every** candidate.
6. Only after all arguments pass does it delete, using the stripped **lexical** paths (`rm -rf --`), so a path
   that was validated is the path that is removed.

## Related scripts

- `scripts/lib/protected_paths.list` — the data this library reads (see `docs/scripts/protected_paths.md`).
- `scripts/hooks/guard-destructive-paths.py` — the preventive PreToolUse guard for the same class.
- `scripts/hooks/guard-destructive-paths.py`'s own test suites — `scripts/hooks/test_guard_destructive_paths.sh`
  and `scripts/hooks/test_guard_bypasses.py`.
- `scripts/lib/test_safe_rm.sh` — this library's own test suite (atomicity, symlink-to-home, trailing-slash,
  fail-closed list, config validation, allow-roots barner, and a paired mutation).
- `scripts/sync/fixture_lib.sh` — a real consumer (`sx_cleanup`). `scripts/sync/robustness_checks.py` uses the
  same discipline.

## Last verified

2026-12-04 — `bash -n scripts/lib/safe_rm.sh` → exit 0 (a library: sourced, not executed).

Refusal check a reader can repeat (must delete nothing):

```bash
bash -c '. scripts/lib/safe_rm.sh; safe_rm_rf "$HOME"; echo "rc=$?"'
```

Expected: a `safe_rm_rf: REFUSED /home/<you> — resolves to a user home directory /home/<you>` line on stderr
and `rc=2`; the home directory is untouched.

Refusal of the incident shape:

```bash
bash -c '. scripts/lib/safe_rm.sh; W=""; safe_rm_rf "$W"; echo "rc=$?"'
```

Expected: `safe_rm_rf: REFUSED (empty) — empty path (unset or empty variable?)` and `rc=2`.
