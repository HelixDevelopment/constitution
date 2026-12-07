# gitleaks_run_scan.md — guide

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
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/gitleaks/gitleaks_run_scan.sh` (a CLI in `scripts/gitleaks/`).

## Overview

Scans the invocation project's FULL git history for secrets with `gitleaks detect`, and captures the real
findings as evidence. Three defensive measures make the verdict trustworthy, and each is proven on every
run rather than assumed:

1. **Attribute-proof options.** `-m --text --no-textconv` are forced into the log options. Without them a
   path marked `-diff`, a binary diff driver or a `textconv` filter makes `git log -p` print "Binary files
   differ", the added lines are never seen, and gitleaks exits 0 with zero leaks. `-m` also makes merge
   commits print a diff against each parent, so a secret that exists only in an "evil merge" is read.
2. **Control needles, before the real scan.** A throwaway repository under `${TMPDIR}` hides three
   fabricated needles behind `-diff`, a `textconv` and a merge-only commit, plus a plain-text negative
   control. All three must be FOUND and the control must NOT be. A miss means the scan cannot see what the
   attributes hide → exit 3 INCONCLUSIVE, never PASS.
3. **A git pre-flight.** The same `git log -p -U0` with the same options is run first; a non-zero exit or
   any stderr means history cannot be read (a really shallow clone) and gitleaks would report "0 leaks" —
   so the run is INCONCLUSIVE (exit 3), with a targeted hint when `.git/shallow` exists.

It also clears the caller's git environment and forces `GIT_NO_REPLACE_OBJECTS=1`, `GIT_GRAFT_FILE` and
`GIT_SHALLOW_FILE` so replace refs, grafts and shallow entries cannot hide commits from the scanner.

## Prerequisites

- `gitleaks` on `PATH` (missing → exit 2 before any evidence directory exists).
- `git`, and a repository whose history is fully present.
- `../lib/safe_rm.sh` next to the connector (used to remove the needle sandbox); its absence is exit 2.
- `jq` for an exact count (`jq 'length'` on the report array); a `grep -c '"RuleID"'` fallback otherwise.
- Optional `GITLEAKS_CONFIG` or `<root>/.gitleaks.toml` for custom rules.

## Usage examples

```sh
bash gitleaks_run_scan.sh                       # scan $PWD's full history
bash gitleaks_run_scan.sh /path/to/repo
bash gitleaks_run_scan.sh . -- --baseline-path .gitleaks-baseline.json
bash gitleaks_run_scan.sh . -- --no-git          # working tree only; skips the history pre-flight
```

| Argument | Meaning |
| --- | --- |
| first non-`--` word | project root (must be a directory, else exit 2); later bare words ignored |
| `--` | forwarded to `gitleaks detect`; `--log-opts` values are rewritten to keep the forced options |

Measured on a host without gitleaks:

```text
[gitleaks][ERROR] gitleaks not on PATH — run gitleaks_install_check.sh
```

exit 2; no evidence directory is created.

## Outputs

| Path | Content |
| --- | --- |
| `<evid>/findings.json` | gitleaks' JSON report — the evidence for the count |
| `<evid>/gitleaks.log` | combined output of the scan |
| `<evid>/git_preflight.err` | stderr of the pre-flight `git log` (empty on a readable history) |
| `<evid>/GITLEAKS_SCAN_REPORT.md` | project root, gitleaks version, real leak count |

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Scan ran; ZERO leaks |
| 1 | Scan ran; one or more leaks (gitleaks' own convention) |
| 2 | gitleaks missing, root missing, `--log-opts` passed without a value, or the needle self-check could not run |
| 3 | INCONCLUSIVE — control needles not all seen, or git could not read the whole history. **Never a PASS** |

## Edge cases — what a reader gets wrong

- **Exit 3 is not "clean" or "dirty"; it is "this scan cannot be trusted".** Any pipeline that treats
  non-zero as failure and 0 as success silently turns a blind scan into a green one — check for 3.
- **The needle self-check builds a real git repository and removes it with `safe_rm_rf`.** If that helper
  refuses (for example a `TMPDIR` under a protected path), the run stops at exit 2 rather than leaking the
  sandbox.
- **`--no-git` disables the history pre-flight** (there is no history to read), so the exit-3 protection
  against a shallow clone does not apply in that mode.
- **Caller `--log-opts` is preserved but the forced text options are inserted before the first `--`**
  because everything after `--` in a git pathspec expression is a path; appending would silently lose the
  options.
- **The default log options are gitleaks' own default plus the forced options**, because supplying
  `--log-opts` at all REPLACES the tool's default `--full-history --all --diff-filter=tuxdb`.
- **A count of 0 is only meaningful when the pre-flight and the needles both passed**; that is exactly the
  condition under which exit 0 is returned.
- **`GIT_GRAFT_FILE` points at a path that cannot exist** (`/dev/null/no-grafts`) on purpose: any existing
  graft file, `/dev/null` included, makes git print a deprecation hint on stderr and gitleaks then stops
  reading history and reports 0 leaks.

## Side effects

Creates the evidence directory, builds and deletes one throwaway needle repository under `${TMPDIR}`,
walks the entire history (read-only). The scanned repository is not modified.

## Internal behaviour

Clear git env vars → export `GIT_NO_REPLACE_OBJECTS=1`, `GIT_GRAFT_FILE`, `GIT_SHALLOW_FILE` → parse args →
validate root and binary → resolve config and evidence dir → normalise `--log-opts` (forcing the text
options) → needle self-check → git pre-flight → `gitleaks detect --source <root> --report-format json
--report-path <evid>/findings.json --no-banner [--config …] [opts]` → map `>1` to exit 2 → count → report →
exit with gitleaks' 0/1.

## Related scripts

| File | Relation |
| --- | --- |
| [gitleaks_lib](gitleaks_lib.md) | `gl_project_root`, `gl_have_gitleaks`, `gl_evidence_dir` |
| [gitleaks_install_check](gitleaks_install_check.md) | Proves the binary; run this when the scan exits 2 |
| [history_secret_scan](history_secret_scan.md) | Scans ALL remotes of one repository with its own in-mirror needles |
| [credscan](credscan.md) | Counts credential shapes in local transcripts, never in git history |

## Last verified

2026-12-04 (source read in full; the no-gitleaks path was executed — the output above is real). No scan was
run: gitleaks is not installed on this host.
