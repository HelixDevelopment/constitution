# Review round 3 (r8) evidence, vehicle/dynamic-limits

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-16 |
| Last modified | 2026-12-21T07:44:46Z |
| Head the final runs ran on | f824c4d71bdf6e187ce5ad36bccdb39225c7d093 (detached checkout) |
| Status | NOT a clean two-run result, see below |

## What was verified (`runs/`)

- Run 1 (`run1_*`): 10 of 11 suites exit 0. `test_memfloor_mutations` exit 1: 82 of 83 cases passed, the failing one is
  the unmutated golden-false case (36 of 37 U47-U86 cases green).
- Run 3 (`run3_*`): one bounded re-run of `test_memfloor_mutations` only, same head: exit 0, 83 cases, 0 failed.

## What was NOT verified

- There is no second full run. Run 2 was stopped by me after run 1 failed; it had finished `test_host_capacity` only.
- U83 (supervisor-exit wait) is FLAKY under load: it failed in 1 of 3 runs alone at load 19 to 28, and in one
  full U47-U86 pass (`u83/gold_run1.log`). Five and then further single runs did not reproduce it. UNCONFIRMED: that it is
  what failed in run 1's golden case (that log was not kept), and its root cause. Not fixed.
- No RED logs against the previous head 48000edf were captured in this directory. `tools/red_r8.sh` was not run.
- `dev/` tables were produced during development, before the final commits.
- The full `host_capacity` library mutation suite and the gate mutation suite ran once (run 1), not twice.

## Disclosures

- The first detached-checkout attempt (head 51261c4a) failed the gate: one new literal in the committed seam test
  (fixed in f824c4d7). That attempt was stopped and its logs are not copied here.
- Review round 7 cited an `evidence/r7_2026-12-16/` directory that was never committed.
- Earlier in round 7: one mutation log ended `exit=0` while reporting `fail=1`; one RED log came from an earlier test
  version; one attempt used a relative TMPDIR; 274 sandbox directories were deleted through guarded paths.
- My mistakes this round: a shell variable status read after an assignment in U85 (fixed); an annotation script that
  crashed before writing; a baseline regeneration that dropped the hand-written header (restored from git before commit);
  a process clean-up command whose `pgrep` matched my own shell; stopping run 2's driver left child processes that I
  then had to find and stop; many short waits instead of one.

Paths under the home directory are shown with `<U>` in place of the user name. Integrity: `SHA256SUMS`.

Sanitising: `sanitise_check.log` says BLIND (exit 2) only because its positive control found no user name in the
copied sources to rewrite; its planted-needle and negative controls both passed (0 occurrences in the copy).

Dated note (2026-12-21, CON-PENDING-GIT-ENV-CLASS): `tools/red_r8.sh` gained the canonical git-environment scrub line
(`for _ge_v in GIT_DIR ...; do unset ...; done`) so the git-environment census accounts for it; the line only clears
caller variables and changes no behaviour of the tool. Its `SHA256SUMS` line changed accordingly (old
`55a0234a...`, new `87a23627...`). The tool was not run for this round's record (see above), so no run record is affected.
