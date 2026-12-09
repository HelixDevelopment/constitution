# Claude live matrix: convergence assessment of the structural replacement after the round-5 review

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Status | author's assessment (§11.4.276(E)); not a verdict on this work, which is the independent reviewer's |
| Roadmap item | UNFILED - owed (CON-2012 named by the dispatcher is not in docs/Issues.md) |
| Base | `vehicle/claude-live-matrix-structural` at 85124b1b; review round 5 = NO-GO |
| Round budget | fresh, 5 rounds (§11.4.276(A)); this is the change entering round 1 |

## Spec provenance (honest)

The round-5 review report TEXT was not on disk. The spec (findings F5-1..F5-8 and section 7) was reconstructed by the
author from the reviewer's probes and logs under `/mnt/DATA7TB/claude-tmp/rv-claude-r5/` (probes `*_probe.py`,
`reviewer_mutants.py`, `reviewer_mutants2.py`, logs `reviewer_mutants*.log`, `probe_*.log`) and from the dispatcher's
brief. Any finding not visible in those artefacts is UNKNOWN to this assessment.

## Class of each finding and how the class (not the instance) is closed

| Finding | Class named | Class members enumerated | Closure |
| --- | --- | --- | --- |
| F5-1 (RR1, RR3/RR3b, RR6, RR7, RR8, fixtures F1/F1u/C3-b) | namespace and sharing flags of `unshare`/`clone`/`clone3`/`setns` judged by a DENYLIST of names (`CLONE_NEWNS` by regex) | every flag token strace can print (decoded `CLONE_*`, signal names, `0`, hex residue, missing `flags=`, undecoded `clone3` struct) | ALLOWLIST of decoded flags; undecoded = BLIND everywhere; `NEWNS`/`NEWUSER` imply an fs split; `setns` only one decoded safe namespace |
| F5-2 (open_tree, open_tree_attr, fsopen, fspick, fsconfig) | mount-creating or mount-changing calls chosen by a NAME regex (`mount\|chdir\|chroot\|pivot_root`) | the mount API as the kernel documents it (`mount.h` block comments) plus prototypes taking mount-API objects | `mount_api_candidates` derived from kernel sources with control needles; every member BLIND outside the launcher phase; name regex removed |
| F5-3 (RH2, RH3, RH4, RH5, RH6, C1 negative control) | harness timeout handled per CALLER (each caller had to remember `_no_timeout`) | every `sh()` caller (C1 x2, C5, C7, C8) | `sh()` fails closed by default; C8 opts in explicitly; callers keep their own check as a second line |
| F5-4 (C8 budget overflow) | an unbounded operator integer reaching `subprocess` timeouts | `CC_C8_SUITE_TIMEOUT_S` | capped at 86400 s, no `int()` of long digit strings |
| HM label duplicates | two mutant tables reusing HM30..HM33 | the round-5 rows | renamed HM36..HM39 (see deviation below) |

## Deviation from the brief (stated, not hidden)

The brief said to rename the duplicate labels to HM34..HM37. HM34 and HM35 were already taken (round 3, N8 and N6,
cited in THREAT_BOUNDARY rows I8 and I10), so that rename would have created two new collisions. The round-5 duplicates
were renamed HM36..HM39 instead.

## Interpretations the reviewer should check (UNCONFIRMED)

1. `unshare(CLONE_FS)` (alone or with safe flags) is MODELLED, not BLIND: the brief's safe set did not list `CLONE_FS`,
   but said FS, NEWNS and NEWUSER "imply an fs split"; the verifier models that split.
2. `setns(CLONE_NEWUSER)` stays allowed (the reviewer's own RR3b control wants it clean); `unshare`/`clone` with
   `NEWUSER` are BLIND.
3. Undecoded `unshare`/`clone`/`clone3` flags are BLIND inside the launcher phase too.
4. The reviewer's fixtures F1, F1u and C3-b wanted B1; the replacement gives BLIND (a stronger fail-closed verdict).
5. The reviewer's literal mutants RR1, RR3b, RR6, RR7 cannot be applied (their anchors were removed); class
   equivalents R5S1..R5S4, R5S12 are used and the literal ones are recorded in NOT_APPLICABLE.

## Round-3+ assessment (§11.4.276(E)(1))

- Same-class findings across rounds: yes. State-transition handling drew findings in round 4 (R4-2) and round 5
  (F5-1, F5-2); timeout handling in round 4 (R4-4) and round 5 (F5-3, F5-4). This change is the STRUCTURAL round the
  rule requires: both classes are replaced (allowlist; one derived semantic list; fail-closed default), not patched.
- Ground truth (§11.4.276(B)): kernel semantics were read from the installed headers
  (`/usr/src/linux-headers-7.0.0-44-generic`: `include/uapi/linux/mount.h`, `include/linux/syscalls.h`). The claim
  that `ksys_unshare` forces `CLONE_FS` for `CLONE_NEWNS` and `CLONE_NEWUSER` is from kernel source knowledge, NOT
  re-read from `kernel/fork.c` in this session (that file is not in the headers package): UNCONFIRMED here.
- Residual risk: the launcher-phase trust assumption (R20) and the mount-API derivation's dependence on header comments
  (R21) are stated in THREAT_BOUNDARY revision 5.
