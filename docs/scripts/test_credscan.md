# test_credscan.md — guide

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
- [What it covers (classes, in file order)](#what-it-covers-classes-in-file-order)
- [Exit codes](#exit-codes)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/credscan/tests/test_credscan.py` (a test, not a tool; `unittest`, ~80 test methods).

## Overview

The test-first suite for `credscan.py` and `credscan_hook.py`, driven through the REAL CLI invocation path
(`subprocess.run([sys.executable, "-I", …])` for the scanner, the hook fed JSON on stdin) rather than by importing
internals — so argument parsing, exit codes, stdin handling and file permissions are all under test.

Every synthetic credential is assembled at runtime from fragments (`"gh" + "p_" + rnd(36)`), so this file itself
never contains a scannable token, even though it is inside the tree the scanner scans.

## Prerequisites

- `python3` (stdlib only), `git` (the units' classes shell out to `systemctl` only in `--dry-run` form, and the
  fixture repo cases use plain files), `flock` for the wrapper classes.
- A writable `TMPDIR`; the suite redirects `tempfile.tempdir` to one session directory and removes it at exit.

## Usage examples

```sh
python3 scripts/credscan/tests/test_credscan.py
python3 -m unittest -k Ratchet scripts/credscan/tests/test_credscan.py
```

No arguments or flags of its own; standard `unittest` CLI options apply.

## What it covers (classes, in file order)

| Class | Coverage |
| --- | --- |
| `Scan` | golden-good per class (`github`, `github_pat`, `gitlab`, `sk`, `jev`, `bearer`, `aws`); golden-bad placeholders; a placeholder word inside a high-entropy token; negative control; the control needle being reported AND failing when injected blind; symlinked dirs followed; no value in output even in text mode; overlap dedup |
| `Ratchet` | equal passes, increase fails, decrease passes, baseline counts-only; a new file with hits fails; a missing baseline is an error |
| `Hook` | `UserPromptSubmit` blocks high-confidence; clean is silent; `PostToolUse` warns with counts only; `warn` mode never blocks; malformed input fails open with exit 0 |
| `Honesty` | a missing root is a usage error not a clean zero; `check` with a missing root is an error; unreadable files are counted and reported; the text output mentions skips |
| `StatusFile` | `check` writes a counts-only 0600 status for ok and violation; missing baseline and blind are recorded |
| `TimerWrapper` | refuses without a baseline and never creates one; exit codes + status for ok/violation; an overlapping run is SKIPPED not failed; the state dir is 0700 |
| `Units` | the service is low-priority and bounded; the timer is 30 minutes; the installer dry-run prints a plan and changes nothing |
| `Round2` | unreadable directory/root counted (not silent); a crash is not exit 1 and leaves no stale status; an unexpected exception exits 4 and writes `error`; the control needle covers every class AND the file path; the `pem` header is counted; a FIFO neither hangs nor is dropped; baseline mode 0600; a symlink loop terminates and counts once; the status contains the skip counters; the blind needle is real, not only injected; the baseline creates a missing parent 0700; wrapper: missing `flock` is an error not a skip; unset `HOME` without a state dir is exit 2; the wrapper marks `running` before the scan; a timeout status carries `time`; a seeded baseline is validated; no consumer path inside the hub units |
| `Round3` | an unreadable root is PARTIAL not ok; an unreadable subdir is partial; a dangling symlink is not a false refusal; the status file equals-form is used on crash; streaming buffers stay bounded; baseline mode is 0600 under any umask; wrapper: a killed run is not left `running`; an engine import failure exit 1 is not left `running` |
| `Round4` | a big file is streamed, not skipped, and a boundary token is found; oversize above the ceiling makes `check` partial; the baseline warns when partial; the cache skips unchanged and rescans changed; a size change with the same mtime rescans; same size+mtime replaced content MISSES (documented limit); the cache is invalid when the source logic changes; a malformed cache entry is a miss; SIGTERM checkpoints progress; a corrupt/foreign cache is ignored; the wrapper exits non-zero when `error` was recorded after python exited 0 |
| `Selftest` | `credscan.py selftest` passes |

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every test passed (`unittest` runner) |
| 1 | at least one test failed |
| non-zero from the runner | import/collection error (for example a missing `flock` for the wrapper classes) |

## Edge cases — what a reader gets wrong

- **This is a UNIT-class suite with synthetic values.** It proves the scanner's decisions and exit codes; it does
  not prove that a real credential in a real transcript is found (that is a live run of `credscan.py scan`).
- **It deliberately builds a fake cache entry that a same-size, same-mtime rewrite defeats** — the test pins the
  KNOWN limitation rather than pretending it does not exist.
- **The units' classes shell out to the installer in `--dry-run` and to `systemctl` only in dry-run form**, so they
  never install anything. They DO read the unit files as text.
- **The wrapper classes need `flock`**; without it the wrapper correctly refuses (exit 2) and those assertions
  would fail rather than skip.
- **The suite redirects `tempfile.tempdir` globally** and cleans it in an `atexit` handler that first re-chmods
  unremovable directories — a hard kill can leave a `credscan_suite.*` directory behind.
- **`CREDSCAN_FAULT_*` variables are injected per test**, so if one leaks into your shell the suite's
  blind/crash cases can pass or fail for the wrong reason.

## Side effects

Creates one session temp directory under `${TMPDIR}` plus per-test fixture directories, fake caches, baselines and
status files; all inside the session directory, removed at exit. No network, no real credentials.

## Internal behaviour

Set `tempfile.tempdir` to a fresh session dir → `fake(kind)` builds a synthetic value per class → `run()` invokes
the scanner with `python3 -I` → each class builds files under its own `mkdtemp`, asserts exit codes / JSON /
permissions / log contents → the `Round*` classes append regression cases as defects were found (each name carries
its review id, e.g. `B1`, `I5`, `N8`).

## Related scripts

| File | Relation |
| --- | --- |
| [credscan](credscan.md) | The scanner under test |
| [credscan_hook](credscan_hook.md) | The hook under test (`Hook` class) |
| [credscan_check_timer](credscan_check_timer.md) | The wrapper under test (`TimerWrapper`, `WrapperRound*`) |
| [install_timer](install_timer.md) | Exercised by the `Units` class in dry-run form |

## Last verified

2026-12-04 (source read; the class/method inventory above is generated from the file's own `def test_` lines. NOT
executed in this pass — it is an ~80-case suite and a long run; `credscan.py selftest` was run instead and passed).

**Owed: an in-source §11.4.18 documentation block.** This file still carries only a three-line module docstring,
which is below the five-non-blank-line floor, so the ratchet counts this script as not fully documented even though
this guide exists. It was deliberately NOT added in this batch: the file carries ~90 pre-existing style findings
(multiple statements per line, several imports per statement, unsorted import block), so editing it pulls that whole
pre-existing debt into a documentation-only change. The block plus a lint cleanup is a separate tracked change; this
line records the gap instead of leaving it silent.
