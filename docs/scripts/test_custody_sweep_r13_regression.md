# test_custody_sweep_r13_regression.sh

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

T140 Round 13 regression guard for `orchestration/custody_sweep.py` — the round-12 independent review findings
**B-1** (the positive RESTORABILITY ORACLE), **I-1** (gitignored files), **I-2** (unmerged state, a submodule
`ignore=all` config override, a staged rename — each with a paired mutation), **M-1** (symlinked `--repo-root`) and
**M-2/M-3** (the exit-code contract documented consistently with the live code).

B-1 is the reason this file exists. Round 11's oracle was a plain byte-compare of "backup applied vs live files".
Round 12 showed that shape is too weak, because several classes of work survive a byte-compare and are still lost
by `git apply`. So r13 replaces it with a **positive restorability oracle** whose bypass classes are:

- `assume-unchanged`
- `skip-worktree`
- staged-vs-worktree divergence **in a worktree AND in a stash**
- a lossy clean filter

Each bypass case is proven **in both directions**: the tool must REFUSE, and a plain `git apply` round-trip must
show the backup really does lose data — so a REFUSED here is a *correct* refusal, not an over-refusal. The mirror
half is the golden-good controls, which prove the oracle does not over-refuse genuinely restorable work: exec bit,
symlink, rename, fully-staged change, `eol` attribute, `core.autocrlf`, plain stash, fully-staged stash.

## Prerequisites

- `bash`, real `git` (the suite pins `GIT_CONFIG_NOSYSTEM=1`, `GIT_CONFIG_GLOBAL=/dev/null`, fixed
  `GIT_AUTHOR_*`/`GIT_COMMITTER_*` identities and `-c commit.gpgsign=false -c core.hooksPath=/dev/null`), `python3`,
  `mktemp`.
- The canonical option set spelled out as an array in the file:
  `--binary --no-color --no-ext-diff --no-textconv --no-relative --src-prefix=a/ --dst-prefix=b/
  --ignore-submodules=none`. A case that drifts from it is testing a different contract.
- `fc_common.py` and `fc_entry.py` from the same tree (`$FC/lib/`), and a canon root resolved **from the test's own
  location** (three levels up) per CON-097 — never as `<consumer root>/constitution`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_custody_sweep_r13_regression.sh
```

No flags, no documented environment variables. The suite *exports* a hermetic git environment rather than reading
one, so the ambient `git config` cannot change a verdict.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `=== R13 REGRESSION GUARD (custody_sweep.py): … and every check is proven load-bearing by a paired mutation. ===` |
| `1` | `=== R13 REGRESSION GUARD (custody_sweep.py): FAILURES ABOVE -- see 'NOT ok' lines. ===` |

Points a caller must know:

- Only `0`/`1`. The **tool's** vocabulary is `ALLOWED`/`REFUSED` with a detail string, and the assertion is that
  the detail names the intended check.
- **M-2/M-3 exist because the exit-code contract was documented inconsistently with the live code.** That is a
  documentation defect class, not a code defect, and it is asserted here as such — a reader looking for a
  behavioural change for M-2/M-3 will not find one.
- A guard-viability mutant that fails to give the wrong answer produces the same `1` as a product defect; the
  `NOT ok` text is the only discriminator.

## Internal behaviour

- Builds real throwaway repositories under `mktemp -d`; `g()` wraps `git` with hooks and gpgsign disabled, and
  `gsub()` adds `-c protocol.file.allow=always` for submodule cases so the file transport works.
- The oracle's own internals are exercised **directly at unit level** with backups that **apply but do not
  restore**. The header's justification is precise: "the earlier byte-match check would otherwise shadow them
  end-to-end" — i.e. an end-to-end case could pass on the strength of the byte-match and never reach the new
  restorability logic.
- Every REFUSED case asserts the verdict **detail names the intended check**, and every round-12 bypass case adds
  the `git apply` round-trip proving data really is lost.
- The golden-good set is as load-bearing as the bypass set: without it, an oracle that refuses everything would be
  indistinguishable from a strict one.
- Producer ≠ verifier (§11.4.240): the bypass cases reproduce the round-12 reviewer's own scripts
  (`scratchpad/adv/{adv.sh,st.sh,x.sh}`), **not** the tool's selftest. Using the reviewer's fixtures rather than
  the author's is what makes the refusal evidence independent.

## Edge cases

- **`core.autocrlf` and `eol` attribute cases are host-sensitive.** They are in the golden-good set deliberately,
  but a host `git` built without the relevant support changes what the case exercises.
- The submodule `ignore=all` case needs `protocol.file.allow=always`; without it the case fails for a transport
  reason rather than the config override it targets.
- **Not covered:** whether `worktree remove` deletes state *outside* the files (BLOCKING-1/2 in r15), the reflog
  "old oid" branch (r17), `os.walk`'s `followlinks` default (r19) and pseudo-ref FIFOs (r21). This file's scope is
  the oracle, not the candidate-collection walk.
- The `scratchpad/adv/*.sh` reviewer scripts are referenced by path; whether they are tracked in this repository is
  `UNCONFIRMED:` — the header treats them as reproducible inputs.

## Related scripts

- `test_custody_sweep_r11_regression.sh` — the round whose plain byte-compare oracle this file replaces.
- `test_custody_sweep_r15_regression.sh` — extends the "what does removal delete *outside* the files" question to
  the per-worktree admin dir.
- `scripts/fastcycle/lib/fc_common.py`, `scripts/fastcycle/lib/fc_entry.py` — the libraries resolved from the
  test's own location per CON-097.
