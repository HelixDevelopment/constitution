# Work-data root and storage floor — FAQ

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-18T12:00:00Z (revision 2: questions 14 and 15 on the scratch-root rule); 2026-12-05T01:04:07Z |
| Status | active |
| Status summary | Real questions about `scripts/lib/helix_work_dir.sh` (§12.9 work-data root) and `scripts/lib/storage_budget.sh` (§12.9 free-space floor, scratch byte budget, no-clone-in-scratch). Every answer is read off the code or off a command run on 2026-12-05; the two places where the answer is "this is a gap" say so. |
| Authority | `scripts/lib/helix_work_dir.sh`, `scripts/lib/storage_budget.sh`, `scripts/codegraph/disk_tripwire.sh`, `scripts/gates/cm_storage_floor_and_scratch_budget.sh`, `Constitution.md` §12.9, operator decision D17. No new anchor and no new CM-* token. |
| Scope | Universal (§11.4.17, §11.4.35): floors, budgets and work roots are consumer DATA. |
| Issues | Two gaps (no production caller, no declared floor) and one defect (`helix_work_report` provenance) — both detailed in "Gaps and defects, in the open" below. |

Guide: [`../guides/work_data_and_storage_guide.md`](../guides/work_data_and_storage_guide.md). Reference:
[`../scripts/helix_work_dir.md`](../scripts/helix_work_dir.md),
[`../scripts/storage_budget.md`](../scripts/storage_budget.md).

**1. My root filesystem filled up anyway. The libraries exist — why did nothing stop it?**
Because existing is not running. Measured 2026-12-05: the only callers of `storage_preflight` are the gate
and its mutation test, and no `config/`, `.env.example` or `templates/` file in this repository declares
`STORAGE_FLOOR_MIN_BYTES`, `STORAGE_FLOOR_PCT` or `STORAGE_SCRATCH_MAX_BYTES`. A project that declares
nothing gets exit 2 from the library — the library refuses to invent a threshold (§11.4.6) — so the
pre-flight is correct and idle until an entry point calls it with declared numbers.

**2. Why does `helix_work_report` say `source : unknown` and list no candidates?**
A defect, not a design. `helix_work_report` reads the path from `$( helix_work_dir )`; the command
substitution is a subshell, so `HELIX_WORK_SOURCE` and `HELIX_WORK_TRIED`, which `helix_work_dir` sets, are
discarded when that subshell exits. The resolved path is correct; the provenance is not reported. Until it
is fixed, set `HELIX_WORK_VERBOSE=1` and read the per-candidate lines on stderr.

**3. I called `storage_preflight /` and it exited 2 without checking anything. Why?**
2 is `STORAGE_USAGE`: no floor was declared. `storage_floor_bytes` treats "neither `STORAGE_FLOOR_MIN_BYTES`
nor `STORAGE_FLOOR_PCT` set" as a configuration error and prints "this library invents no threshold". The
fix is to declare one; there is no house default to fall back on.

**4. `STORAGE_FLOOR_PCT=100` is refused as a configuration error. Is that a bug?**
No. The documented range is 1..99, and the code says why: 0 declares no floor at all, and "100% free" is
unsatisfiable by definition — it would refuse every write forever. Use an absolute floor
(`STORAGE_FLOOR_MIN_BYTES`) when you want a fixed amount, or a percentage of the measured volume total
when you want the floor to scale with the disk.

**5. Why did the check exit 3 (`STORAGE_UNKNOWN`) when there is clearly plenty of room?**
3 means "could not determine", and there are four documented causes: no existing ancestor of the path can
be resolved (so there is no volume to measure), `df` or `du` failed, `du` saw only part of the tree, or the
clone scan could not complete. The dangerous move is to fold 3 into 0 — an unmeasurable volume and an empty
one then look identical. A caller MUST treat 2 and 3 as not satisfied (§11.4.201(4)).

**6. My scratch area is 40 GiB. `storage_dir_bytes` said 2 MiB. Which is wrong?**
The 2 MiB, and the library is built to refuse rather than report it. `du` exits non-zero when it cannot read
part of a tree (a mode-000 subdirectory, a file that vanished mid-scan) and still prints a total for what it
did read. `storage_dir_bytes` captures `du`'s own status — deliberately not the status of a
`du | awk | tr` pipeline, which reports `tr` — and returns 3 when `du` was partial. A partial total is never
a measurement.

**7. Why is a full clone or a `git worktree` forbidden inside a scratch area?**
Because a clone is a whole repository inside an area defined as disposable: deleting scratch would then
delete a repository. The check counts both shapes — `.git` as a directory (a clone) and `.git` as a file (a
worktree). Put the clone where work data lives and the scratch under it, not the other way round.

**8. `storage_check_no_clone` passed on a scratch root that does not exist yet. Is that a false pass?**
No: `storage_check_no_clone` returns 0 with the note "does not exist yet: it holds no clone" — an absent
directory provably holds nothing, and refusing it would be a false positive (§11.4.201(1)). The scan only
returns 3 when it *tried* to look and could not.

**9. Where should large work data go on this host?**
Run `helix_work_dir` and read the printed path; the order is `HELIX_WORK_DIR` → `HELIX_WORK_DIR_FILE` →
`<project>/.helix/work` → `/mnt/DATA7TB/helix-work` → `/mnt/DATA1TB/helix-work` → `$TMPDIR` →
`<project>/.helix/work`. Steps 4 and 5 are the reference host's volume names. On another host, set
`HELIX_WORK_DIR` (or a pointer file) rather than editing the library — the library carries no project path
on purpose (§11.4.28).

**10. Does my build run `storage_preflight` automatically now?**
No. This is the second recorded gap: the seam is called only by the gate and its mutation test, and
`helix_work_dir.sh` has three callers in total (`storage_budget.sh`, `scripts/testing/generate_summaries.sh`,
its own test). A consuming project calls `storage_preflight` from its build/deploy wrapper, before the first
write. Documented here as a gap, not as a feature.

**11. `helix_tmp_dir` created a directory — will something delete it, and could it delete the wrong thing?**
`helix_tmp_dir` creates `<root>/tmp/<prefix>.XXXXXXXX` via `mktemp -d`, records it in `HELIX_TMP_DIRS`, and
installs `helix_tmp_cleanup` on `EXIT INT TERM HUP` once. The cleanup removes only paths that still match
`*/tmp/*` and expands them as `"${d:?}"`, so an empty variable cannot widen the removal (§11.4.287). If you
install your own traps afterwards they are not clobbered, but you own calling cleanup yourself if you
replace the trap wholesale.

**12. Can I call this from Python, Go or a Makefile?**
It is a sourced bash shell library, so wrap it:
`STORAGE_FLOOR_MIN_BYTES=… bash -c '. scripts/lib/storage_budget.sh; storage_preflight "$1"' _ /var/lib/build`
and branch on the exit code. Bare query functions print one integer and nothing else on stdout, which is
what makes them capturable; diagnostics go to stderr.

**13. Is a `du` over the whole scratch area expensive enough to matter in a build wrapper?**
It reads metadata for every file in the tree. On a large scratch area that is seconds, not milliseconds, so
run the budget check once per build at the point where the scratch is known to be at its largest (before the
step that writes the bulk), rather than after every step. The floor check is a single `df` and is cheap.

**14. A test exited 2 with "no work-data location is declared (set HELIX_WORK_DIR)". What do I do?**
Declare one. `scripts/lib/scratch_root.sh` refuses a scratch location under `/tmp`, under the passwd home or inside the checkout, and a
copy of the checkout never goes to TMPDIR, so on a host whose temp directory is under the home nothing is acceptable until you export
`HELIX_WORK_DIR` (or `HELIX_WORK_DIR_FILE`, or `HELIX_WORK_VOLUMES`) naming a directory on a volume with room. Under the full-suite
runner the same names are passed to the units; if none is declared the unit is reported SKIP `work_dir_undeclared`, never FAIL.

**15. Why is my declared work directory refused although it exists?**
Three reasons are possible: it lies under `/tmp` (always refused), it lies inside the checkout (accepted only as the gitignored
`.helix/work`), or its nearest existing ancestor is not a writable directory (exit 2). The message names which one.

## Gaps and defects, in the open

| Kind | What | Where it is visible |
| --- | --- | --- |
| Gap | No production caller of `storage_preflight` outside the gate and its mutation test | measured 2026-12-05; "Wire it into your entry point" in the guide |
| Gap | No consumer declares a storage floor or scratch budget anywhere in `config/`, `.env.example`, `templates/` | same |
| Defect | `helix_work_report` reports `source : unknown` and an empty candidate list, because the provenance variables are set inside a command substitution | revisited as question 2; the fix belongs in `scripts/lib/helix_work_dir.sh` |

Recording these here is not a substitute for fixing them: an unenforced §12.9 seam and a blind provenance
report are exactly what §11.4.201 calls a false-null, and a guide that described either as working would be
the bluff the anti-bluff covenant forbids.
