# test_consumer_section_con092_mutations.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

The paired §1.1 mutation set for `fc_consumer_section` / `fc_consumer_exit` in `lib/consumer_section.sh` — the
**mutations variant** of `test_consumer_section_con092_red.sh`, and the same mechanism: the RED test must PASS on
the real library and FAIL on every mutant. Together the two files are one unit of evidence; neither alone proves
the guard is load-bearing.

At 53 lines it is the most compact file in this group, and it carries two rules that most mutation harnesses get
wrong:

- **An edit that does not apply is a FAIL.** If a mutant's anchor is no longer present exactly once, the harness
  exits `3` for that mutant rather than counting it as killed — "no vacuous kill".
- **Recorded equivalents are named, not silently omitted.** The header states: "Recorded equivalent mutant (not
  in the set): dropping the non-integer check of `fc_consumer_exit` still exits `2`, because `exit abc` is itself
  a shell error." That is an honest note that one mutation is behaviourally indistinguishable, kept out of the
  set rather than quietly dropped.

## Prerequisites

- `/bin/sh` and `bash` (the RED test it drives runs its probes under both).
- `tests/lib/consumer_section.sh` and `test_consumer_section_con092_red.sh` beside it — resolved from the
  script's own directory, not from the caller's `cwd`.
- `python3` (used to split the multi-line mutant table), `mktemp`.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_consumer_section_con092_mutations.sh
```

No flags, no environment variables of its own. The one it *sets* is
`FC_CONSUMER_LIB_UNDER_TEST=$real`, pointing the RED test at the real library for the baseline run.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The real library passes the RED test **and** every mutant was killed — prints `test_consumer_section_con092_mutations: all ok`. |
| `1` | The real library failed the baseline, or any mutant survived, or a mutant's edit did not apply — prints `test_consumer_section_con092_mutations: FAILED`. |
| `2` | The scratch root could not be created (`mktemp -d` failing). |
| `3` | Emitted **internally** by the Python splitter when a mutant pattern does not occur exactly once (`if s.count(o)!=1: sys.exit(3)`); the shell sees it as that mutant's failure and folds it into the final `1`. |

Notes for a caller:

- The tail is an explicit two-branch pair — `[ "$fail" -eq 0 ] && { …; exit 0; }` then `echo …FAILED; exit 1` — so
  unlike several siblings there is no status inherited from a bare `[ … ]` test.
- **`3` never reaches the caller.** It is the C-001 "self-test failed" code used correctly *inside* the harness,
  but it is swallowed: a caller cannot tell "a mutant could not be built" from "a mutant survived" by status. The
  distinguishing evidence is only in the per-mutant stdout.
- The suite has **no `77` path**, unlike `test_consumer_required_helper.sh` and
  `test_consumer_required_helper_l29_skip_r1_regression.sh` — it needs no `sqlite3` and no `dash`, so it goes
  green or red on a bare host.
- Nothing here asserts anything about `fc_consumer_exit`'s `77` behaviour; that is the RED test's job.

## Internal behaviour

- Baseline first: `FC_CONSUMER_LIB_UNDER_TEST=$real sh "$red"` — a mutation matrix on top of an already-failing
  suite would report every mutant "killed" for the wrong reason, so the baseline is checked before any mutant.
- The eight mutants live in a **heredoc table**, one `H<n> <name>|<old>=>|<new>` entry each, where `old=>new` may
  span multiple physical lines. A Python block splits the table with `re.split(r'(?m)^(H\d+ [^|]+)\|', txt)` and
  writes one file per mutant.
- What they break, one leg each: `H1` a missing section still runs (the section gate returns `0` instead of
  `1`); `H2` a skipped probe exits `0` instead of `77`; `H3` a FAIL turned into a SKIP; `H4` the skip counter not
  incremented (`FC_CONSUMER_SECTIONS_SKIPPED=$(( … + 1 ))` → `:`); `H5` the `reason=topology_unsupported` suffix
  dropped from the message; `H6` a **directory** counting as absent (`-e` → `-f`); `H7` an absolute path
  re-rooted under the consumer root (`_fcs_abs=$_fcs_p` → `$_fcs_root$_fcs_p`); `H8` always-skip (`-gt 0` →
  `-ge 0`).
- Each mutant is applied to a copy, run, and the copy removed with `rm -rf "${tmp:?}/m"` under the temp root's
  own trap.

## Edge cases

- **Anchors are exact, multi-line shell fragments.** Reformulating the library's section gate or its skip path
  turns mutants into `3`s, which fail the run — correct, but it reads as a regression rather than as maintenance.
- **`H8 always-skip` (`-ge 0`) is a global break**: it makes every probe exit `77`, so it is caught by almost any
  case. It stays in the set because the recorded equivalent is a *different* mutant (the non-integer `fc_consumer_exit`
  check), not this one.
- **Not covered:** the helper library's `fc_consumer_section` behaviour under a *relative* path with a symlinked
  consumer root, and any mutant of the RED test itself.
- The mutant files are plain `sh` copies with no shebang restoration step, so a mutant that broke the shebang
  would fail to run rather than fail an assertion — `UNCONFIRMED:` whether the harness distinguishes those.
- No network, no device, no writes outside `mktemp -d`.

## Related scripts

- `test_consumer_section_con092_red.sh` — the RED test this file drives; its `77`/`1`/`0`/`2` probe contract is
  what the mutants attack.
- `lib/consumer_section.sh` — the library under mutation.
- `test_consumer_required_mutations.sh` — the larger, `--sweep`-capable mutation harness for the neighbouring
  helper; same idea, much bigger catalogue, and it has a `77` skip path this file does not.
- `docs/scripts/fc_common.md` — the C-001 `3` this file uses internally for "the mutation could not be built".
