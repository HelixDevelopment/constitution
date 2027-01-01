# PR #181 (WP-S11 next-action printer): independent review findings, re-derived 2026-12-31

**Revision:** 2
**Last modified:** 2027-01-01T17:46:13Z

- Reviewed head: `5f428c1b394d616e6bb0a01503e72819b75f08ea` (branch `task/speed-s11-next-action`, read from remote `github` before and after the review; no newer fixer commit).
- Base: `41de729fff7565c6ad45bcd2a34e1a5bccc3be12` (github/main = merge base; no conflict).
- Scope: whole PR diff, 9 files, +546/-2, 3 commits (7863b6244, f1d90e082, 5f428c1b3).
- Verdict: **GO-with-follow-ups** (0 critical, 0 important, 9 minor, 4 nit). This is not a zero-finding GO.
- Relation to the lost round-3 findings R3-1..R3-6: their texts were searched for and not found. These are new derivations with new ids; which of them match an old id is UNKNOWN.
- Reviewer: Opus 5.6; effort level not readable, so none is claimed.
- Evidence root: `/home/milosvasic/.cache/helix-work/rev-s11/` (`mut/*.patch`, `out/*.txt`, `probe.sh`).

## Findings

### S11-R4-1 | source-defect | minor | claims-dir tree check fails open on any git error
`next_action.py:107`: `toplevel()` returns None for every non-zero git exit, and `claim()` reads None as "not in a work tree". Git exits 128 for "not a repository" and also for other failures. Reproduced: a directory whose `.git` file points to a missing gitdir (rc 128) got a claim, `claimed=yes`, exit 0. The dubious-ownership refusal goes through the same branch (by reading; not run). The docstring says the claims dir "must be outside any git work tree".
Impact: a stray claim file in a damaged or foreign-owned checkout; no wrong action is printed.
Fix: accept only the plain "not a git repository" result with no `.git` entry in any ancestor; otherwise BLIND exit 2. Add a broken-gitdir fixture. `pr_metrics.py` `toplevel()` has the same pattern (pre-existing).

### S11-R4-2 | source-defect | minor | traceback and exit 1 when the work-tree path is not UTF-8
`next_action.py:103`: `subprocess.run(..., text=True)` decodes git output strictly; only `OSError` is caught. Reproduced: claims dir inside a git repo named `r\xffpo` gives an uncaught `UnicodeDecodeError`, exit 1. The documented exit codes are 0 and 2 only. No claim is left behind.
Fix: use bytes with `os.fsdecode`, or also catch `UnicodeError`. Add a fixture.

### S11-R4-3 | source-defect | minor | an unknown event that is not the latest is ignored silently
`next_action.py:167` checks only each PR's winning row (and with `--pr`, only that PR). Reproduced: `bogus_event` at 09:00 followed by `precheck_end` at 10:00 prints an action, exit 0. `pr_metrics.py` `load_journal` rejects any event outside the closed set, so the two readers disagree on the same journal. The guide says "Unknown event ... BLIND" without this limit.
Fix: validate every row's event in `load()`, or document that only the deciding row is checked. Add a test either way.

### S11-R4-4 | test-instrumentation | minor | no test pins that a losing caller cannot delete the holder's claim
Reviewer mutant RM5 (the loser branch of `claim()` returns the path instead of None) survives the test, 51/51 pass. Confirmed harmful: the loser's failed print unlinks the winner's claim, and a third caller then gets `claimed=yes`, so two callers own one state. Head code is correct (claim file kept, exit 2).
Fix: claim as `first`, run `second` with stdout to `/dev/full`, assert the file still exists and `third` gets `claimed=no owner=first`. Add RM5 to the mutation suite.

### S11-R4-5 | test-instrumentation | minor | claim-key fields pr, event and t are not pinned individually
Survivors: RM3 (pr dropped), RM4 (t dropped), RM7 (event dropped). Each was confirmed to change behaviour: with RM3 a second PR with the same round/event/time/head gets `claimed=no`; with RM4 a repeated event, and with RM7 a new event at the same second, is not claimable. The only "new state" test changes event and time together. Head code is correct for all three (two-PR case run on head: both `claimed=yes`).
Fix: one fixture per field, changing only that field (round and head as well); add the mutants.

### S11-R4-6 | test-instrumentation | minor | symlinked claims dir into a work tree is untested
RM2 (`realpath` replaced by `abspath`) survives, and lets a symlink to a repo root through. Head refuses it (exit 2).
Fix: add a symlink fixture and the mutant.

### S11-R4-7 | test-instrumentation | minor | offset timestamps and non-object journal lines are untested
RM1 (times compared as text) and RM8 (the `isinstance(r, dict)` check removed) survive. Head is correct: `12:00+05:00` sorts before `08:00Z`, and line `5` is BLIND exit 2, where RM8 gives a traceback. The producer always writes `Z`, so RM1 matters only for journals written by other means.
Fix: add both fixtures and both mutants.

### S11-R4-8 | process-doc | minor | the guide overstates claim cleanup
`docs/guides/next_action_guide.md`, Honest limits: "so no claim exists that the caller did not see". Cleanup covers caught write and print errors only. By reading, a process killed between the exclusive create and the print leaves an unseen claim, which has no expiry (stated in the same guide). A kill was not reproduced.
Fix: limit the sentence to write errors and name the kill case.

### S11-R4-9 | process-doc | minor | PR body and precheck evidence are stale
The body cites "10 paired mutants" (head has 30) and a GREEN precheck receipt for 7863b6244, the first commit. No receipt for 5f428c1b3 was found in the locations searched under `~/.cache/helix*`; one elsewhere is UNCONFIRMED. `Roadmap-Item: CON-PENDING-SPEED-S11` is still a placeholder (REGISTER.md row 13).
Fix, before landing: run precheck on the head that will land, refresh the body, settle the item id. README twins (F7-F9 per commit f1d90e082) also remain landing-time work.

### S11-R4-10 | source-defect | nit | pyright: `die()` is not annotated NoReturn
Pyright reports 15 "possibly unbound" errors at head (lines 48, 60, 67, 70, 73, 76-78, 107, 135). None is a runtime defect, because `die()` always exits. Annotating `def die(msg) -> NoReturn` gave 0 errors.

### S11-R4-11 | source-defect | nit | blank owner accepted
`--owner " "` passes the check at line 154, creates a claim and prints `owner=` with no name, to the loser as well. Fix: test `a.owner.strip()`.

### S11-R4-12 | source-defect | nit | item text can imitate output fields; null and negative values pass
Item `CON-1 action=start-fix` prints a second `action=` field; `"item": null` prints `item=None`, not UNKNOWN; round -3 is accepted, though the producer refuses negative rounds. Fix: replace spaces in item (or quote it), map null to UNKNOWN, reject round < 0.

### S11-R4-13 | process-doc | nit | revision not bumped
`docs/scripts/next_action.md` changed in f1d90e082 but is still Revision 1.

## The unconfirmed pyright candidate ("split" on None, line 112)
Resolved: it was real in the first commit (7863b6244 line 112, `__doc__.split`, reproduced with pyright). It was fixed in f1d90e082 with `(__doc__ or "")` and is covered by the `python3 -OO` test. At head, line 112 is `real.split(os.sep)` on a str and pyright does not report it. Not a current finding.

## Regression check of the fixer commits
No regression found in f1d90e082 or 5f428c1b3. Checked: validate-all-before-claim, claim removal on print failure (`/dev/full`) and write failure (`ulimit -f 0`), loser keeps the holder's claim, GIT_* scrub, `.git` refusal, missing git BLIND, ordering, two PRs claimable at the same time. The action table plus `parity_done` equals the 15-event set of `pr_metrics.py`.

## What was run
- `tests/review/test_next_action.sh` at head, twice: rc 0, 51 PASS, 0 FAIL each.
- 8 reviewer mutants, one test run each: 1 killed (RM6, stdout dup2 dropped), 7 survived (RM1, RM2, RM3, RM4, RM5, RM7, RM8).
- 1-minute load was 28 to 29 at the start of each test run; nice 15; serial.
- Not run: the author's 30-mutant suite (host-safety instruction), so "all killed" at head is the author's claim, UNCONFIRMED here. precheck.sh and the full suite were not run either.
- UNCONFIRMED until S14: the wait-reduction value of the tool.
