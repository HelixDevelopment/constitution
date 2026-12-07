# test_baseline_replay_r4_findings.sh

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

`test_baseline_replay_r4_findings.sh` is the permanent regression guard for T043 **round-4** independent
review's three BLOCKING findings (agent `ad5d869e28efdddbd`, 2026-09-28), all against `baseline_replay.sh` /
`cycle_report.py`.

- **B1** — `SIGHUP`/`SIGQUIT` during a replay's gate-cmd leaked an orphan `git worktree`. The mechanism is worth
  recording because it is a bash semantics trap, not a bug in the tool's own logic: **bash defers a trapped
  signal until the current FOREGROUND command finishes**, so a plain (non-backgrounded) foreground subshell
  running the gate-cmd delayed the `HUP`/`QUIT` trap past the point where it could help. Fixed by (a) converting
  `HUP`/`QUIT` into a direct call to `cleanup()` inside the signal handler itself (no dependency on
  exit→EXIT-trap chaining) and (b) backgrounding the gate-cmd subshell and `wait`ing on it explicitly, which
  **is** promptly interruptible by a pending trapped signal.
- **B2** — `git_subject_freeze()` (`baseline_replay.sh`) and `git_subject_matches()` (`cycle_report.py`) both
  used plain substring matching.
- **B3** — a relative `--worktree-root` did not resolve consistently.

Since round 3's structural consolidation, **B1 is now guarded by the round-3 stop matrix** (see
`test_baseline_replay_r2_findings.sh` case SM), not by a dedicated case here.

## Prerequisites

- `bash`, `git`, `python3`, `mktemp -d`. Real scratch repos; no network.
- `cycle/baseline_replay.sh` and `cycle/cycle_report.py`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_baseline_replay_r4_findings.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All cases passed (`[ "$FAIL" -eq 0 ]`). |
| `1` | At least one `bad()` fired. |

Only `0`/`1`. No `77`, no `2`.

## Internal behaviour

- **B2's substring bug is guarded by making the subject-freeze/match pair agree on a subject that a substring
  match would wrongly accept** — e.g. a commit whose subject is a prefix of another, so `git_subject_matches()`
  must not report a match on a partial token. The two functions must freeze and match **the same** string, or
  the replay picks the wrong commit and the verdict set is silently for a different change.
- **B3's relative-root case changes the current directory before the run and afterwards compares three things**:
  whether the directory exists where expected, the tree field reported, and the cold-verdict set. A fix that
  resolved the path for creation but reported the raw argument would fail the tree-field comparison while
  passing the directory check — which is why all three are asserted.
- **The scratch repos are removed** (`rm -rf "$REPO2" "$OTHER_CWD" "$OUT2"`) so a leaked worktree or directory
  does not accumulate between runs.
- **B1's migration is honest, not a deletion**: the finding is listed as guarded by case SM in the r2 file, and
  that file's matrix covers HUP/QUIT across six gate shapes, which is strictly more coverage than the original
  single case.

## Edge cases

- **Substring matching is only observable with an adversarial subject pair**; a suite using one commit per repo
  would pass forever on the broken code.
- **A relative `--worktree-root` plus a second cwd** is the only shape that distinguishes "resolved" from
  "resolved for creation only".
- **`UNCONFIRMED:`** whether B2's check also covers a subject containing the search string as a suffix (the
  header describes "plain substring" rather than enumerating both directions).
- **Not covered:** determinism and sampling (the `_red` file) and the worktree-leak attribution (the
  `_worktree_cleanup` file).

## Related scripts

- `test_baseline_replay_r2_findings.sh` — owns case SM, which now guards B1.
- `test_baseline_replay_r6_findings.sh` — the round-1 finding guard for the same script.
- `cycle/baseline_replay.sh` (`git_subject_freeze`), `cycle/cycle_report.py` (`git_subject_matches`) — the B2
  pair.
