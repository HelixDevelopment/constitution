# gitleaks_run_scan.md — guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-21T11:05:00Z (structural replacement note); 2026-12-20T20:00:00Z (revision 2: scanner cluster round 2, F1-F10: only `--log-opts --all` accepted, argument allow-list, non-commit refs including replace refs, commit and tag messages scanned, one configuration, report checks, the scope on the PASS line; PROVISIONAL, fake-scanner evidence only); 2026-12-04T21:39:40Z |
| Status | active |

> **Structural replacement (2026-12-21, PROVISIONAL):** this script is now a thin caller of `scripts/security/lib/scan_engine.py`; the description below of the old per-script internals (branch-list dump, fake-scanner legs, `$GITLEAKS_*` shims) is superseded where it differs. Behaviour changes D1/D3/D4/D14/D15, finding classes, exit codes and the scope-out list are in `docs/scripts/scan_engine.md`.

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

1. **Attribute-proof options.** `-m --text --no-textconv --no-color --no-ext-diff` are forced into the log options. Without them a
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

4. **Commit and annotated-tag messages are scanned too.** `git log -p` shows a commit message but a message is
   no diff line, and a tag object is never shown; whether gitleaks 8.30.1 scans messages is UNCONFIRMED. The
   script writes every commit message and every tag object (tag chains included) to a throwaway directory and
   scans it with the same gitleaks binary and configuration (`--no-git`). The self-check plants a token in a
   commit message and in a tag message and requires both to be found (exit 3 otherwise).

It also clears every `GIT_*` variable of the caller (config-by-environment included) and forces `GIT_NO_REPLACE_OBJECTS=1`,
`GIT_GRAFT_FILE`, `GIT_SHALLOW_FILE`, `GIT_CONFIG_GLOBAL=/dev/null`, `GIT_CONFIG_SYSTEM=/dev/null` and
`GIT_CONFIG_NOSYSTEM=1`, so replace refs, grafts, shallow entries and the user and system config cannot hide commits.

**Repository config: refuse, do not override (round 3).** Two earlier rounds overrode, key by key, the config keys that
change what `git log -p` prints; each round a reviewer found one more key (`log.diffMerges=off` hid merge diffs). That
approach cannot be complete, so S now reads `git config --list --includes -z` (every scope, includes followed) and
REFUSES with exit 3 INCONCLUSIVE when any key is outside a reviewed allow-list (`glrs_config_key_ok`: identity, remote,
branch, submodule, transport, credential, `core.repositoryformatversion|filemode|bare|logallrefupdates|ignorecase|symlinks|precomposeunicode`,
`extensions.*`, `diff.<driver>.textconv|cachetextconv|binary|command|xfuncname|wordregex`, and similar sections that
never change the printed history). Key NAMES only are written to `<evid>/repo_config_refused.txt`, never values.
An unknown key is refused. A config-free mirror (as H uses) was rejected for S because it would drop the working tree's
`.gitleaksignore` and so change what gitleaks reports. The check is skipped with `--no-git`.

**Raw objects (round 3).** Messages are no longer read with `%B`: every commit object (all headers, the message) and every
annotated-tag object is dumped with `git cat-file --batch`, so extra headers, `mergetag` and the author line are scanned.
Object counts are checked, stderr must be empty and a tag chain deeper than 1000 is INCONCLUSIVE (fail closed).
The self-check plants needles in a message, a tag and an unknown commit header.

## Prerequisites

- `gitleaks` on `PATH` (missing → exit 2 before any evidence directory exists).
- `git`, and a repository whose history is fully present.
- `../lib/safe_rm.sh` next to the connector (used to remove the needle sandbox); its absence is exit 2.
- `jq` for an exact count (`jq 'length'` on the report array); a `grep -c '"RuleID"'` fallback otherwise.
- Optional `GITLEAKS_CONFIG` (must name a readable file, else exit 2) or `<root>/.gitleaks.toml` for custom rules.
  One `--config` value reaches every gitleaks call; every `GITLEAKS_*` variable is removed from the environment.
- `jq` is required (exit 2 without it): the report is checked against the exit status.

## Usage examples

```sh
bash gitleaks_run_scan.sh                       # scan $PWD's full history
bash gitleaks_run_scan.sh /path/to/repo
bash gitleaks_run_scan.sh . -- --redact
bash gitleaks_run_scan.sh . -- --log-opts --all  # the only accepted --log-opts value (it is the default)
bash gitleaks_run_scan.sh . -- --no-git          # working tree only: the PASS line says NO HISTORY READ
```

| Argument | Meaning |
| --- | --- |
| first non-`--` word | project root (must be a directory, else exit 2); later bare words ignored |
| `--` | what follows is checked against an allow-list: `--log-opts --all` (or `--log-opts=--all`), `--redact`, `--verbose`, `-v`, `--no-color`, `--no-git`. Anything else is refused (exit 2): another `--log-opts` value reads less or prints less, and `--exit-code`, `--baseline-path`, `--source`, `--config`, `--report-path` and similar change the verdict, the source or the report. No argument is forwarded verbatim |

Measured on a host without gitleaks:

```text
[gitleaks][ERROR] gitleaks not on PATH — run gitleaks_install_check.sh
```

exit 2; no evidence directory is created.

## Outputs

| Path | Content |
| --- | --- |
| `<evid>/findings.json` | gitleaks' JSON report, plus the message findings — the evidence for the count |
| `<evid>/findings_messages.json` | the report of the commit and tag message scan |
| `<evid>/noncommit_refs.txt` | with exit 3 for non-commit refs: the ref NAMES |
| `<evid>/gitleaks.log` | combined output of the scan |
| `<evid>/git_preflight.err` | stderr of the pre-flight `git log` (empty on a readable history) |
| `<evid>/GITLEAKS_SCAN_REPORT.md` | project root, gitleaks version, real leak count, scope |

The PASS and FAIL lines end with the scope: `read: git log --all (every ref, merge diffs, attributes ignored),
commit messages and annotated-tag messages; not read: unreachable objects, reflogs`, or, with `--no-git`,
`NO HISTORY READ (...)`.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Scan ran; ZERO leaks |
| 1 | Scan ran; one or more leaks (gitleaks' own convention) |
| 2 | gitleaks missing, root missing, a refused argument or `--log-opts` value, a `GITLEAKS_CONFIG` that is not a readable file, `jq` missing, the needle self-check could not run, the scanner exited above 1, wrote no report, wrote a report that is not a JSON array, or exited 1 with an empty report |
| 3 | INCONCLUSIVE — control needles (attributes, merge diffs, commit message, tag message) not all seen, git could not read the whole history, commit or tag messages could not be listed, or a ref (replace refs included) points straight at a blob or a tree. **Never a PASS** |

A scanner exit 0 whose report holds findings is reported as FAIL (exit 1).

## Edge cases — what a reader gets wrong

- **Exit 3 is not "clean" or "dirty"; it is "this scan cannot be trusted".** Any pipeline that treats
  non-zero as failure and 0 as success silently turns a blind scan into a green one — check for 3.
- **The needle self-check builds a real git repository and removes it with `safe_rm_rf`.** If that helper
  refuses (for example a `TMPDIR` under a protected path), the run stops at exit 2 rather than leaking the
  sandbox.
- **`--no-git` reads no history** (and skips the pre-flight, the non-commit check and the message scan): it is
  still accepted, but its PASS line says `NO HISTORY READ`, so a green line is never read as a history scan.
- **`--log-opts` can no longer narrow the scan (round 2, F1).** A branch name, a range, `--branches`, `--tags`,
  `--remotes`, `--full-history`, `--glob=...` or a bare `--` all read less than `--all` and used to give exit 0
  with a clean report. Only `--all` is accepted and it means the default.
- **The log options are gitleaks' own default plus the forced options**, because supplying `--log-opts` at all
  REPLACES the tool's default `--full-history --all --diff-filter=tuxdb`.
- **A ref that points straight at a blob or a tree is INCONCLUSIVE (CON-585), `refs/replace/*` included (F2):**
  `git log --all` reads commits only. `history_secret_scan.sh` wraps such objects in a commit; this script is
  read-only and refuses.
- **What is not read:** unreachable objects and reflogs (stated on the PASS line), and `.gitleaksignore`, inline
  `gitleaks:allow` and config allow-lists committed by the repository still apply (tool semantics). With real
  gitleaks the strict report check (non-empty JSON array, also on a clean repository) is UNCONFIRMED until a live
  run; with the fake scanner it holds.
- **A configuration with no rule for a GitHub token or an allow-list for `*.env`** makes the control needles
  fail: exit 3, and the message names the rule-coverage cause (F9).
- **A count of 0 is only meaningful when the pre-flight and the needles both passed**; that is exactly the
  condition under which exit 0 is returned.
- **`GIT_GRAFT_FILE` points at a path that cannot exist** (`/dev/null/no-grafts`) on purpose: any existing
  graft file, `/dev/null` included, makes git print a deprecation hint on stderr and gitleaks then stops
  reading history and reports 0 leaks.

## Side effects

Creates the evidence directory, builds and deletes one throwaway needle repository under `${TMPDIR}`,
walks the entire history (read-only). The scanned repository is not modified.

## Internal behaviour

Clear `GIT_*` → export the fixed git environment → parse args → refuse non-allow-listed repository config (allow-list) → validate root and binary → resolve ONE config and evidence dir, remove
`GITLEAKS_*` → needle self-check → non-commit-ref check and git pre-flight → `gitleaks detect --source <root> --report-format json
--report-path <evid>/findings.json --no-banner [--config …] [opts]` → map `>1` to exit 2 → check the report
against the exit status → scan commit and tag messages → count → report → exit with gitleaks' 0/1.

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
