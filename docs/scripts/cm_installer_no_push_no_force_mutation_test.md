# cm_installer_no_push_no_force_mutation_test.sh — the §1.1 proof that no push, no force and no destructive write can hide in the installer

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:21:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The golden-FALSE half](#the-golden-false-half)
  - [A declared known limit](#a-declared-known-limit)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_installer_no_push_no_force.sh`
(`CM-INSTALLER-NO-PUSH-NO-FORCE`, §11.4.113 / §11.4.234). The gate asserts the installer never
pushes, never forces, never resets `--hard`, and never writes outside its sanctioned places.

This is the largest and most adversarial mutation suite in `scripts/gates/`: each case is a scratch
copy of **both** scripts (same basenames, so the gate's exact exemptions apply) under `mktemp -d`, and
the mutant families are organised by the check that must kill them.

| Family | What it injects |
| --- | --- |
| `S*` | one executable line into `hi_builtin_update`: raw and hidden git, dynamic execution, shells, and **obfuscated spellings** — `${P}ush`, `$'\x70ush'`, `p\ush`, `x=pu; ${x}sh`, printf piped to bash, here-strings, wrappers |
| `W*` | edits of the `hi_gx` wrapper, applied to both copies so the block stays identical — a push label, an allowing default branch, a checkout that allows any ref, no option loop, config writes, `-c` anything |
| `B*` | the block made different between the two files; `HI_GX_COMMIT_OK=1` set twice |
| round 3 | 20 reviewer-authored mutants: forced fetch refspecs, `--refmap`, switch writes via prefix / `printf -v` / declare / nameref / `read` / `for` / `(( ))`, `PATH` and `GIT_CONFIG_*`/`GIT_EXEC_PATH` exports, traps, `rm -R`/`--recursive`, `chmod -R`, `truncate`, `submodule --recursive`, `set-url ext::`, file-writing redirections |
| `W18`–`W24` | remove the transport-helper, `--refmap`, fetch-shape, env-sanitising, ssh, one-time git resolution and `set-url` checks |
| round 5 | code run from a path (`python FILE`, `-m`) and user files replaced (`cp`/`ln`/`mv`/`touch` outside sanctioned places, `rsync`, `curl`, `ssh`) |
| `SP-*` | the shell-state reset's pinned shopt calls, and the multi-line `printf`/`echo` literal carrier (installer SIGPIPE round 2) |
| `ST-*` | a **stale allow-list entry** (`PROGS`, `EXT_EXACT`, `GX_EXACT`, `SANCTIONED_FILE_CMDS`) that no scanned line uses any more |

The `S*` obfuscation cases are the point: a gate matching the literal word `push` is defeated by
`${P}ush` in one line, and the mutation set exists to keep that from happening.

### The golden-FALSE half

`G5`/`G6`: `/dev/null` and fd redirections, an `IFS` prefix, the exact fetch shape, a literal `trap`
and arithmetic reads must still PASS. `G7`: `python -c LITERAL` and the push-mark count literal still
PASS. Without these, a gate that refuses every redirection would be indistinguishable from a working
one (§11.4.201(1)).

### A declared known limit

One case is listed as a **KNOWN LIMIT** — a `printf` producer inside a pinned helper is *expected* to
SURVIVE. It is recorded rather than deleted, which is the honest way to carry a gap (§11.4.3/§11.4.6)
instead of pretending the suite is complete.

## Prerequisites

`bash`, `git`, `mktemp -d`, and the two installer scripts. Clears the caller's repository-locating git
variables first (`CL_GIT_SCRUB_VARS`). The table printed at the end records, per mutant, which check
killed it: `(a)` structure, `(b)` allow-list, `(c)` raw denylist, `(d)` runtime.

## Usage examples

```bash
bash scripts/gates/cm_installer_no_push_no_force_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `META PASS: CM-INSTALLER-NO-PUSH-NO-FORCE kills every mutant (<n> cases)` |
| `1` | a survivor or a misclassified case |
| `2` | environment error |

The final line is the shell status of `[ "$bad" = 0 ]`.

## What a FAIL means, and the top three causes

1. **An `S*` obfuscation case survived** — the gate is matching spellings rather than resolving them,
   so a real push can be hidden in the installer that runs on every clone.
2. **A `W*` case survived** — the `hi_gx` wrapper can be edited into a pushing wrapper while both
   copies stay identical, so the block-identity check does not help.
3. **A golden-FALSE (`G5`/`G6`/`G7`) case FAILed** — ordinary redirections are being refused, which
   would block legitimate installer output handling.

## Related scripts

- `scripts/gates/cm_installer_no_push_no_force.sh` — the gate.
- `scripts/install_constitution.sh`, `scripts/install.sh` — the two scripts copied and mutated.
- `scripts/gates/cm_installer_truncation_safe_mutation_test.sh`, `cm_installer_script_modes_mutation_test.sh`, `cm_installer_snippets_consistent_mutation_test.sh` — the rest of the installer family.
- `Constitution.md` §1.1, §11.4.113, §11.4.234, §11.4.201(1).

## Last verified

2026-12-05T04:21:00Z — read directly from
`scripts/gates/cm_installer_no_push_no_force_mutation_test.sh` (lines 1–30 and the tail). Not executed here.
