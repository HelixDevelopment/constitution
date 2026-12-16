# cm_killpg_pgid_guard.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-16T01:20:06Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The incident](#the-incident)
  - [Design — strings are code-bearing by default (round 4, structural, §11.4.276(E))](#design-strings-are-code-bearing-by-default-round-4-structural-114276e)
  - [Strings are read at their run-time value (review r4)](#strings-are-read-at-their-run-time-value-review-r4)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-KILLPG-PGID-GUARD` for **§11.4.263** (the BOB-126 forensic anchor).

### The incident
A Python test bug — an unset `AsyncMock().pid` falling back to `MagicMock`'s default `__int__() == 1` — flowed
into `os.getpgid(1)` → `os.killpg(1, SIGKILL)`, which is **identical on Linux** to `kill(-1, SIGKILL)`: the
disaster syscall that kills every process the caller's UID owns. It killed the operator's entire desktop session
— systemd user manager, gnome-shell, tmux, ssh, browsers, Claude Code — **seven times over 48 hours**.

§11.4.263(B) mandates: validate `isinstance(pid,int) and pid > 1` **and** `isinstance(pgid,int) and pgid > 1`
**before every** process-group signal call — `os.killpg` (Python), `syscall.Kill(-pgid,sig)` (Go),
`nix::killpg` (Rust), `kill -<pgid>` / `pkill -g` (Bash), `killpg` / `kill(-pid,sig)` (C).

This gate is the **pre-build static scanner half** of clause (D)'s four-layer defence.

### Design — strings are code-bearing by default (round 4, structural, §11.4.276(E))
Whether a string *runs* depends on data flow, so a text scanner **cannot** soundly decide "this string is inert
prose, that one is a command". The gate therefore does not try:

- **Strings are code-bearing by default.** Every literal in the file — string, docstring, heredoc body,
  f-string, raw string — that spells a group kill (`killpg(`, `kill -9 -1`, `kill -s S -- -$pg`,
  `pkill -g`, `syscall.Kill(-p,..)`, …) is a finding **exactly like code**. Only **real comments** are ignored.
  Fixture or prose text that legitimately spells a kill is exempted with the audited allow marker, **on a test
  path**.
- **Python (`.py`) is analysed exactly.** The source is decoded with the codec it declares
  (`tokenize.detect_encoding`, so a `# coding: utf-7` file is read as what it spells); `tokenize` yields
  comment/string/f-string tokens; comments are blanked precisely; strings are never guessed about; every
  non-ASCII identifier is **NFKC-normalised** (a fullwidth or mathematical-alphanumeric `killpg` **is** `killpg`
  to the interpreter). String items of one argv list or one `+` concatenation spanning several lines are joined
  into one record. **A file that does not decode or tokenize is a FAIL (cannot analyse), never a pass.**
- **Shell, Go, Rust, C/C++ are BEST EFFORT**: a quote-aware scanner strips comments and reports the rest.

### Strings are read at their run-time value (review r4)
A Python string is judged by the value it has when the program runs, not by the characters between its quotes:

- **Escapes are decoded.** `"\x6bill -9 -1"`, `"\153ill"`, `"kill"`, `"\N{LATIN SMALL LETTER K}ill"`, a bytes
  literal, and a `\n` between two commands are read as the text they produce. A raw string keeps its text.
- **Adjacent literals are glued with no blank.** `"ki" "ll -9 -1"` is `kill -9 -1`; `"kill" "pg"` is `killpg`.
- **F-string fields are rendered**: a plain name as `$name`, a dotted chain as `$self.pg`, digits as digits, and
  anything else (`{pg - 1}`, `{pg:x}`) as `$(?)`, which no guard clears. The literal parts of an f-string are decoded
  too.
- **A lone string whose value differs from its text is a record of its own**, and such a string is read only
  through that record: it is blanked from the view the shell `kill` classifier reads, so the raw text (for example
  `-{ pg }`) is never misread as a signal spec.
- **A `$` written inside a Python string is the shell's expansion**, not the Python name of the same spelling, so
  a Python `pg > 1` never clears a `kill -9 -$pg` written in a string.
- **The file prefilter decodes too**: a file whose plain text holds `kill` only after concatenation or escape
  decoding is scanned, not skipped.

Honest limits (§11.4.6): on Python older than 3.12 an f-string is one STRING token and is kept raw (UNCONFIRMED:
only Python 3.14 was run); a t-string is a template and is never rendered; `%`, `.format()` and `"".join` are not
evaluated. A shell guard written inside the same Python string as the kill (`[ "$g" -gt 1 ] && kill -- "-$g"`
in one template) does not clear it: that is stricter than the shell would be, and the audited marker is the escape.
Because adjacent literals are one record, a template that spans lines needs the kill in a marked constant of its
own, joined with `+` (the repository scan of review r4 found one such test, `test_fc_supervisor_v4r5_findings.sh`,
and it was changed that way, with its shim text proven byte-identical). In shell files a command word split by
quotes or a backslash (`ki''ll`, `"ki"ll`, `k\ill`) is not de-quoted and is missed; that gap is recorded as owed.

## Prerequisites
- `bash`, `python3`.
- A scan root (default resolved from the gate location; otherwise `--root`).

## Usage examples
```bash
# default scan root
bash scripts/gates/cm_killpg_pgid_guard.sh

# explicit root, with a wider guard window
bash scripts/gates/cm_killpg_pgid_guard.sh --root . --window 40

# include vendored code, and exclude one directory
bash scripts/gates/cm_killpg_pgid_guard.sh --include-third-party --exclude 'submodules/vendor'

# findings only
bash scripts/gates/cm_killpg_pgid_guard.sh --quiet
```
Flags: `--root <dir>`, `--window <n>`, `--quiet`, `--include-third-party`, `--exclude <glob>` (repeatable),
`-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | No unguarded group kill found in scope. |
| `1` | At least one finding — the offending file/line is printed. |
| `2` | Usage/environment error — unknown argument, a missing value, `--window` not a non-negative integer, no resolvable default root, an unreadable/absent scan root, a `--exclude` value refused by the glob validator, or a scan root the default/third-party prune list itself matches. |

There is **no BLIND exit**, and that has a specific, measured history rather than being an oversight. An earlier
revision could end in **SKIP (exit 0)** when a scan root was a **symlinked directory** that matched no file at
all — and a consumer read that exit 0 as a pass. That is now **refused with exit 2** (review round 1, finding 1):
an exit 0 must never be reachable from a scan that inspected nothing. So on this gate, **exit 2 is the
"the scan itself was invalid" signal** — including the symlink and prune-list cases — and only exit 0 means a
real scan ran and found nothing.

## Edge cases
- **A `.py` file that fails to decode or tokenize is a FAIL (1), not a pass.** "Cannot analyse" is never green
  here — the one place this gate is stricter than the directory norm, deliberately, because the defect class it
  guards is catastrophic.
- **Docstrings and heredocs count.** That is why the exemption mechanism exists and why it is restricted to test
  paths with an audited marker.
- **`--exclude` is validated, not taken on trust.** A value containing `..`, or not shaped like a relative
  directory-name glob or tail path, is refused with exit 2 — an over-broad exclusion silently narrows the scan.
- **A scan root matching the prune list is refused.** Scanning "everything" by naming a vendored directory is
  the same false-null.
- **`--window` widens the guard-detection radius** around a call site. Raising it finds more guarded calls;
  lowering it may miss a guard a few lines above.
- **Honest scope (§11.4.6).** This is a **static scanner**, and its own header says the non-Python languages are
  best effort. A PASS means no unguarded group kill was *textually visible*; it is the pre-build layer only. The
  other three layers (§11.4.263(D) grep gate, runtime kernel audit rule, paired mutation regression) and the
  §11.4.287 runtime guard remain necessary. Do not present this as a security boundary.
- **A checkout under a name that is not recorded in `.gitmodules` is scanned, never pruned** (CON-008, review
  N-2). The prune rule is the *exact recorded-gitlink* rule: a submodule is pruned only when its directory path is
  an exact `.gitmodules` path with an unambiguous entry, and only when that repository chain's own tracked
  `helix-deps.yaml` marks it `third_party: true`. A module directory that exists under a different name than its
  recorded path, or with no recorded name at all, therefore does not match and is **scanned** — the limit costs scan
  time (and can raise findings in vendored code), never a miss. **Decision recorded (2026-12-06):** the threat model
  does not widen for this shape, because the failure direction is fail-closed (scan more). If the threat model ever
  widens to index/HEAD/`.git` edits outside the worktree-only model, this note is the place to re-open it.

## Internal behaviour
Parses the argument set and validates `--window` and each `--exclude` through `exclude_glob_ok`, resolving the
scan root (exit 2 on any failure, including a symlinked root that yields no files and a root matched by the prune
lists). It then walks the tree honouring the prune rules, and per file dispatches to the Python tokenizer path or
the best-effort quote-aware scanner. Findings print as file/line; `--quiet` suppresses non-finding output.

## Related scripts
- `scripts/gates/cm_killpg_pgid_guard_mutation_test.sh` — the paired §1.1 mutation test.
- `scripts/gates/cm_killpg_pgid_guard_scope_selftest.sh` — the **scope** test (documented separately): it proves
  the third-party prune rule is the exact recorded-gitlink rule and nothing broader.
- `scripts/lib/third_party_prune.sh` — the single prune rule both use.
- `scripts/hooks/guard-destructive-paths.py` — the §11.4.287 sibling runtime guard (also a documented
  best-effort tripwire).

## Last verified
2026-12-16 — the run-time-value reading of strings (review r4) read from `scripts/gates/cm_killpg_pgid_guard.sh`
(1782 lines) in this worktree; its fixtures and mutants are in the paired mutation test.

2026-12-04 — the incident, the strings-are-code design, the best-effort boundary, the exit-0-from-empty-scan
refusal, flags and exit contract read from `scripts/gates/cm_killpg_pgid_guard.sh` (1514 lines) in this
worktree.
