# CON-312 verification — RED on the pre-fix artifact, GREEN at HEAD, host-only

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:12:00Z |
| Status | active |

## Table of contents

- [The item](#the-item)
- [The fix commit and its pre-fix parent](#the-fix-commit-and-its-pre-fix-parent)
- [IMPORTANT: the pre-fix tree has no `test_sigpipe.sh`](#important-the-pre-fix-tree-has-no-test_sigpipesh)
- [RED — pre-fix installer, commit 763726e0](#red-pre-fix-installer-commit-763726e0)
- [GREEN — HEAD installer, commit 05344682](#green-head-installer-commit-05344682)
- [GREEN suite at HEAD — three iterations, identical](#green-suite-at-head-three-iterations-identical)
- [Environment the RED and GREEN were observed in](#environment-the-red-and-green-were-observed-in)
- [Non-claims](#non-claims)

## The item

Installer SIGPIPE behaviour under `set -o pipefail`: a pipe into an early-exit reader (`grep -q`) makes the writer
die of SIGPIPE, the pipeline status becomes 141, and a MATCH reads as NO MATCH. In `scripts/install_constitution.sh`
this turned an unchanged remote into "a push happened" (false refusal) and made a missing fingerprint tool (the `Z`
line) invisible, which is a false pass of a fail-closed check.

Surface: **host-only** (no device involved), so this item is eligible to reach VERIFIED-DONE on this host under
§11.4.292(D).

## The fix commit and its pre-fix parent

Proof of the pairing, captured verbatim:

```
$ git rev-list --parents -1 d0a6832f43cd7745570c8afaf532f6a47e7e6591
d0a6832f43cd7745570c8afaf532f6a47e7e6591 763726e08c5f6f8278bd225dbc0b33ed5b6176de

$ git log -1 --format='%H %ci %s' d0a6832f
d0a6832f43cd7745570c8afaf532f6a47e7e6591 2026-11-15 11:48:49 +0100 fix(install): CON-312 installer SIGPIPE under pipefail, review round 2 squashed (GO-with-follow-ups; PROVISIONAL)

$ git log -1 --format='%H %ci %s' 763726e0
763726e08c5f6f8278bd225dbc0b33ed5b6176de 2026-11-14 23:55:04 +0100 fix(release): CON-234 release-tooling hardening, rounds 1-14 squashed (reviewed r14 GO-with-follow-ups; PROVISIONAL)
```

- **FIX** — `d0a6832f43cd7745570c8afaf532f6a47e7e6591`, "fix(install): CON-312 installer SIGPIPE under pipefail".
  It is the only commit that ever touched `tests/install/test_sigpipe.sh` except a later unrelated git-env change
  (`3281d92e`), and the only commit besides the installer's creation (`a0609ec2`) that touched
  `scripts/install_constitution.sh` in this range.
- **PRE-FIX PARENT** — `763726e08c5f6f8278bd225dbc0b33ed5b6176de`, the first and only parent of the fix.

Corroboration that this parent really is the artifact the original session measured against: the item's declared
red-command names `old = b5a1815a installer`, and the installer blob is **identical** at all three commits:

```
$ git rev-parse 763726e0:scripts/install_constitution.sh   -> dd70e9d19bd8ac26c5a5dc5b5dc15bc1e855768b
$ git rev-parse b5a1815a:scripts/install_constitution.sh   -> dd70e9d19bd8ac26c5a5dc5b5dc15bc1e855768b
$ git rev-parse d0a6832f:scripts/install_constitution.sh   -> 70e336f25ae970ab2a87c6dfaae953dfcf551f13   (fixed)
$ sha256sum  /tmp/con312-prefix/scripts/install_constitution.sh  -> cbef578f8645a830ea7bb1f2da26036d2265c7f05264f4e82f05bf4a7ad87ec2
$ sha256sum  scripts/install_constitution.sh                    -> ba46d3f92ef780976b93989b323ee2eb4f9066f9aefe54b5e3157a4263d0c0eb
```

`b5a1815a` is **not** an ancestor of the fix (9 commits apart on another line), but it carries the same pre-fix
installer blob, so a checkout of the fix's own parent is the same pre-fix artifact, and is the cleaner choice: it is
the exact tree the fix was applied to.

## IMPORTANT: the pre-fix tree has no `test_sigpipe.sh`

`tests/install/test_sigpipe.sh` was **created by the fix commit**. It does not exist at the pre-fix parent:

```
$ git cat-file -e 763726e0:tests/install/test_sigpipe.sh
fatal: path 'tests/install/test_sigpipe.sh' exists on disk, but not in '763726e0'
```

So the suite cannot be the instrument that shows the RED — it is a post-fix regression guard by construction, and a
"RED" produced by copying it backwards would prove nothing about the pre-fix installer. The artifact the item's own
reproduction record names, and the one designed to run against either installer, is
`docs/qa/installer_sigpipe_2026_11_13/tools/red_harness.sh`: it takes an installer path, sources it with
`HELIX_INSTALLER_LIB_MODE=1`, and counts misreads by the real `hi_push_changed` function. That is the instrument used
below, and the RED is the genuine pre-fix behaviour it measures.

## RED — pre-fix installer, commit 763726e0

Throwaway worktree, main checkout untouched:

```
$ git worktree add /tmp/con312-prefix 763726e0
Preparing worktree (detached HEAD 763726e0)
HEAD is now at 763726e0 fix(release): CON-234 release-tooling hardening, rounds 1-14 squashed
```

Command (identical to the historical `red_runs.sh`, minus the `systemd-run` TasksMax wrapper which only bounds
process count):

```
$ env -i HOME=/tmp PATH=/usr/bin:/bin LC_ALL=C \
    bash docs/qa/installer_sigpipe_2026_11_13/tools/red_harness.sh \
         /tmp/con312-prefix/scripts/install_constitution.sh 3000
```

Verbatim output (`docs/qa/con-312/prefix-red/red_prefix_run1.txt`):

```
control_needle_yes_grep_141=3/3
raw_small_pipe_141=13/3000 herestring_misses=0/3000
raw_medium_pipe_141=20/3000 real_medium_false_push=107/3000
real_small_false_push=92/3000
real_large_false_push=3/3 bytes=1468997
positive_needle_change_seen=3/3
z_fail_closed_large=0/3
RC=0
```

**The RED.** Every leg that runs the installer's own function fails:

| Leg | Pre-fix | Required |
| --- | --- | --- |
| `real_small_false_push` (b == a) | **92/3000** read as a push | 0 |
| `real_medium_false_push` (b == a) | **107/3000** read as a push | 0 |
| `real_large_false_push` (b == a, 1 468 997 B) | **3/3** read as a push — deterministic | 0 |
| `z_fail_closed_large` (missing fingerprint tool) | **0/3** — the fail-closed check is MISSED | 3/3 |

**The controls prove the harness is not simply reading everything false:**

- `control_needle_yes_grep_141=3/3` — a pipe whose reader exits first DOES show `PIPESTATUS[0]=141` here, so the
  harness can see a SIGPIPE death. The zeros below are therefore not a blind instrument (§11.4.201(7)(b)).
- `positive_needle_change_seen=3/3` — a genuinely moved ref is still read as a push, so the function is not
  blanket-false.
- `raw_small_pipe_141` / `raw_medium_pipe_141` run the same raw pipe in both columns by design (they demonstrate the
  race; the fix does not touch them) and are within the historical spread, which is the expected behaviour of a
  timing race.

## GREEN — HEAD installer, commit 05344682

The same harness, the same N, the same host, the same shell, the same `env -i` — only the installer differs
(`docs/qa/con-312/prefix-red/green_head_run1.txt`):

```
control_needle_yes_grep_141=3/3
raw_small_pipe_141=14/3000 herestring_misses=0/3000
raw_medium_pipe_141=17/3000 real_medium_false_push=0/3000
real_small_false_push=0/3000
real_large_false_push=0/3 bytes=1468997
positive_needle_change_seen=3/3
z_fail_closed_large=3/3
RC=0
```

Paired, side by side:

| Leg | Pre-fix 763726e0 | Fixed 05344682 |
| --- | --- | --- |
| `real_small_false_push` | 92/3000 | **0/3000** |
| `real_medium_false_push` | 107/3000 | **0/3000** |
| `real_large_false_push` | 3/3 | **0/3** |
| `z_fail_closed_large` | 0/3 | **3/3** |
| control needle (can see SIGPIPE) | 3/3 | 3/3 |
| positive needle (a real change seen) | 3/3 | 3/3 |

Same command, same target identity, same symptom signature, polarity flipped — the §11.4.292(E) pairing.

## GREEN suite at HEAD — three iterations, identical

```
$ bash tests/install/test_sigpipe.sh    (×3)
run1: sigpipe: PASS 67 FAIL 0
run2: sigpipe: PASS 67 FAIL 0
run3: sigpipe: PASS 67 FAIL 0
```

Deterministic across three runs with identical verdicts (§11.4.50). The suite carries its own paired mutants
(Z-pipe, Z-here-string, loop-here-string, no-reset, Z-reads-before-only), each shown to misread a case above and to
be flagged by its static scan, so this green is not a vacuous pass.

## Environment the RED and GREEN were observed in

```
host      anton (x86_64), nproc=16
kernel    7.0.0-44-generic
bash      GNU bash, version 5.3.9(1)-release (x86_64-pc-linux-gnu)
shell env env -i HOME=/tmp PATH=/usr/bin:/bin LC_ALL=C   (a clean, fixed environment; no HOME dotfiles)
driver    app-shell builtins + GNU coreutils grep from /usr/bin
harness   docs/qa/installer_sigpipe_2026_11_13/tools/red_harness.sh  (N=3000)
HEAD      05344682a3fb7f93523aa2b790bee02395233281
```

The GREEN above was measured at `05344682`. Concurrent sessions advanced `main` to `67653887` while this record was
being written; the files this item concerns are byte-identical across that advance, so the GREEN applies to the
current `main` as well:

```text
$ git diff --stat 05344682..67653887 -- scripts/install_constitution.sh tests/install/test_sigpipe.sh
(no output — unchanged)
$ sha256sum scripts/install_constitution.sh
ba46d3f92ef780976b93989b323ee2eb4f9066f9aefe54b5e3157a4263d0c0eb
```

## Non-claims

- This proves the SIGPIPE misread existed in the pre-fix installer and is absent at HEAD **on this host, this bash,
  and this clean `env -i`**. It does not prove the fix behaves identically under a different `bash` version, a
  different `grep`, a real interactive terminal, or a loaded host where the race window differs. The `raw_*` legs
  show the underlying race is still present in an arbitrary bare pipe — it is only the installer's own decision paths
  that no longer take it.
- The two `raw_*` legs were NOT fixed and were never in the fix's scope; their counts are expected to remain non-zero
  and timing-dependent.
- F9 (the `test_round8` chaos-loop race) was recorded UNREPRODUCED by the original session and remains so here; this
  record covers only the SIGPIPE defect that CON-312 describes.
- The counts differ in magnitude from the historical capture (e.g. 107/3000 vs 12–18/3000 for the medium leg). Both
  are the same race on different host load; the sign of the result is what matters and it is identical. The historical
  capture ran under `systemd-run --user --scope -p TasksMax=3000 nice -n 10`; this one did not, so the load profile
  differs. **UNCONFIRMED:** whether the exact historical counts are reproducible on this host under that exact wrapper
  — not claimed, and not needed for the RED, which is bounded by the deterministic `real_large_false_push=3/3` and
  `z_fail_closed_large=0/3` legs.
- This does not verify the installer end to end; it verifies one decision function's SIGPIPE exposure, which is the
  whole of what CON-312 describes.
