# Skill frontmatter writer — convergence assessment before review round 4

**Revision:** 1
**Last modified:** 2026-12-09T15:31:42Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-09T15:31:42Z |
| **Scope** | `scripts/testing/pi_frontmatter.py` (the guarded writer) and its tests, vehicle `vehicle/skill-frontmatter-structural` |
| **Status** | active |
| **Roadmap-Item** | UNFILED - owed (no tracked item exists for this structural item; §11.4.293(A)) |
| **Anchor** | §11.4.276(E) (round-3 convergence assessment, structural round) |

## 1. Where the item stands

| Review round | Reviewed commit | Verdict |
| --- | --- | --- |
| 1 | `99aeeb05` | NO-GO |
| 2 | `814684c8` | NO-GO |
| 3 | `fc76c8a9` | NO-GO |
| 4 | the commit this document lands in | pending |

The round budget is `R_max` 5 (the §11.4.276(G) default; no operator decision raises it for this
item). Round 4 is the structural round of §11.4.276(E)(1): the fix below closes CLASSES, each
enumerated with an instrument, not the instances the round-3 review named one by one.

## 2. Classification of the round-3 findings

Two classes carry more than one finding, so the round is structural.

**Class 1: a write path changes a file property it promises to keep.** Round 3 found that the
in-place path clears set-user-ID and set-group-ID (4755 to 0755, 2775 to 0775), while the guide
said the in-place path keeps the mode. The class is "any property, on any write path", so it
was enumerated as a matrix, not fixed for the two modes named:

- properties (rows): mode 0604, set-user-ID, set-group-ID with group execute, set-group-ID
  without it, sticky, another group of the user, set-group-ID with another group, a user extended
  attribute, an access ACL, inode flags `A s S u t x c d`; each row is made on a real file and
  read back before the write (the control needle: a property that cannot be made is SKIP with
  the error text, never counted as kept);
- write paths (columns): replace, in place through a hard link, in place in a read-only
  directory, in place after a failed metadata copy, in place with a failed write (`EFBIG`);
- checks W44R, W44H, W44D, W44F, W44E. On the unfixed writer (`fc76c8a9`) the four in-place
  columns FAIL on the three special-bit rows and nothing else; the replace column passes.

Members found by the matrix and the reasoning behind it, and what each now is:

| Member | Now |
| --- | --- |
| set-user-ID cleared by an in-place write | set back after the write, before the fsync (W24c, W44H/D/F) |
| set-group-ID cleared (group execute, or a group the writer is not in) | set back (W44 rows 2775, 2670) |
| special bits cleared after a FAILED in-place write | set back and fsynced (W24d, W44E) |
| another user's file with such a bit (only the owner may chmod) | refused before writing (W53a, unit-class) |
| set-group-ID of a group the writer is not in (chmod drops it silently) | refused before writing (W53c, unit-class) |
| file capabilities (`security.capability`, removed by every write) | refused before writing (W53e, unit-class) |
| a mode that does not read back after the restore | `OSError`, old bytes put back (W53f, unit-class) |
| fs-verity | a verity file cannot be opened for writing; stated, UNCONFIRMED (not available on the host) |

**Class 2: a guarantee the guide states is not observed by any check.** Round 3 showed that
several stated guarantees were checked by counting calls or by end state only, so a mutant that
broke the ORDER or the intermediate state survived. The class is "every guarantee in the guide",
so the guide's guarantee list was rewritten with the check that observes each statement named in
brackets, and a statement with no such check is moved to "does NOT guarantee". Members:

| Member | Check now |
| --- | --- |
| R3M2: temp file not fsynced before the rename | W23 (order read with `strace -y`, control-needled) |
| R3M3: in-place restore not fsynced | W24b (order) |
| R3M6: temp file world-readable while it holds the new bytes | W47 (every mode the file has while it is written) |
| R3M7: layout flags of the temp file dropped | W46 |
| R3M8: mode set before the attribute strip and copy | recorded `equivalent`, with the measured reason; W42pre is order-independent |
| R3M9: byte re-check moved before the metadata copy | W48 (an edit at each audit point of the path) |
| R3M10: in-place restore only for `Exception` | W49 (`KeyboardInterrupt` at the ftruncate) |
| R3M11: temp clean-up only for `OSError` | W8, W35, W49b |
| RM7 (recorded equivalent in round 2) | killable: W45 (a target without extents) |
| RM8 (recorded equivalent in round 2) | killable: W43 (a copy error with an already-equal temp file) |
| F6: a metadata change after the copy is undone by the replace | stated limit, characterized by W52 |
| F7: `SIGKILL` leaves the temp file | stated limit, characterized by W51 (one 0600 file) |
| the edit-lost windows | stated limits, characterized by W48w and W48t |

**Other round-3 findings (not a class):** F8 (`$HOME` under `set -u` in the backfill test, now
`${HOME:-}`, RED observed: "HOME: unbound variable"), F9 (the guide's Last modified is a
measured time and only moves forward), F10 (this document), F11 (a mutant whose killers all print
SKIP is reported `UNTESTED (killer skipped)`, not survived). The round-3 finding numbers F2 and
F5 were not in the brief this round received; what they named is UNKNOWN here and they are not
claimed closed by this document.

## 3. Reappearing findings

RM7 and RM8 reappear: round 2 recorded both as `equivalent` with a reason, and round 3 showed
both reasons wrong. The cause was reasoning about the mutant instead of trying to make the
condition it needs: a target without extents CAN be made by a user on ext4 (`chattr -e`), and a
copy error with an already-equal temp file CAN be made with an audit hook. Round 4 records
`equivalent` only with a measured self-check (R3M8), and a kill of an `equivalent` row is a FAIL
of the harness.

## 4. Members not closed (stated)

- Files this user cannot make on this host: another user's file, a set-group-ID file of a group
  the user is not in, a file with file capabilities, an immutable, append-only or
  data-journalled file. The first three are covered UNIT-CLASS only (W53), which proves the
  writer's decision, not the kernel's behaviour.
- The `CAP_FSETID` (root) branch, fs-verity, a project id, a SELinux or Smack label: UNCONFIRMED.
- Timestamps, birth time, inode number and locks are not kept by the replace path (stated).
- R3M0 (the reviewer's identity row) no longer matches the changed source; the harness identity
  control takes its place.
- On tmpfs W45 and W46 are SKIP (no extents flag), so R3M7 and RM7 are `UNTESTED (killer
  skipped)` there and killed only on ext4.
- A precondition race found during the GREEN runs of this round: W45 called `chattr -e` on a file
  it had just written, and on ext4 under IO load that failed with `EOPNOTSUPP` (10 of 40 fresh
  files in a probe; 0 of 40 when the file was fsynced first, measured 2026-12-09). Both ext4
  mutant runs of the first snapshot therefore reported RM7 `UNTESTED (killer skipped)` while the
  same check passed in their batteries. W45 now fsyncs the target before `chattr -e`. That an
  unwritten extent is the cause is UNCONFIRMED; the fsync is the measured toggle.

## 5. Spotted, not in scope (§11.4.302, UNFILED - owed)

- `docs/findings/README.md` said "13 documents" and indexed 13, while 26 documents other than the
  index existed in the directory on this vehicle before this one was added (measured 2026-12-09:
  each file name checked for a `(name)` link in the index). The 13 unindexed ones predate this item. This document is added to
  the index; the other 13 are not touched here.
