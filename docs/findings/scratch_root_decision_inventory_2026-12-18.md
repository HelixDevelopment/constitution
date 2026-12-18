# Scratch-root library: decision inventory (round-5 structural replacement)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18T15:00:00Z |
| Status | active |
| Scope | `scripts/lib/scratch_root.sh`, `scripts/lib/scratch_root.py`, the caller `tests/agents/pi/test_pi_live_matrix_logic.sh` |
| Item | `CON-PENDING-HDR-MANIFEST` (placeholder, not an issued id) |

## Contents

- [Why this table exists](#why-this-table-exists)
- [Decisions, proving tests and mutants](#decisions-proving-tests-and-mutants)
- [Judged equivalent mutants](#judged-equivalent-mutants)
- [Decisions changed in this round](#decisions-changed-in-this-round)
- [Mutant count and how to re-measure it](#mutant-count-and-how-to-re-measure-it)
- [Not covered](#not-covered)

## Why this table exists

Rounds 3 to 5 of the review of `fix/header-manifest-gates` kept finding the same class: the scratch-root library behaved correctly on
every probe, but a host-safety or data-safety decision in it was not pinned by a test of its own, so a reviewer's one-line mutant
survived, and some "equivalent" judgements were wrong (review round 5, `R5-1` to `R5-16`). One test per mutant does not close such a class.
This note lists EVERY decision of the library once, names the behavioural test case that proves it and the mutants that case kills,
so a decision without a test, or a test without a mutant, is visible as an empty cell. Test case names are the `ok` lines of
`tests/lib/test_scratch_root.sh` (`S:`) and `tests/lib/test_scratch_root_py.py` (`P:`). Mutant ids are those of
`tests/lib/test_scratch_root_mutations.py`; `A_sh_*` and `A_py_*` are the mechanically derived single-point mutants of every exit code,
return code and comparison (their ids end in a hash of the line they change).

## Decisions, proving tests and mutants

### Shell library (`scratch_root.sh`)

| Id | Decision | Proving test case | Mutants killed |
| --- | --- | --- | --- |
| S01 | PREFIX non-empty, no slash; NEED_BYTES digits only and non-empty (usage = BLIND 2) | S: empty prefix, prefix with slash, non-numeric budget, empty budget, zero budget accepted | D13, D14, N7 |
| S02 | passwd home from `getent passwd <numeric uid>`, never `$HOME`; no entry = BLIND 2 (fail closed); the home is compared RESOLVED; field 6 | S: symlinked passwd home, no passwd entry, shim that answers only for the numeric uid | RM1, RM3, RM6, N1, N21, N22 |
| S03 | a passwd home of `/` contains every path: undeclared locations refused, declared ones still work (R5-13) | S: passwd home `/` (two cases) | N2 |
| S04 | every candidate (TMPDIR, declared root) is resolved (`realpath -m`) BEFORE any check; the printed path is the resolved one | S: symlinked TMPDIR, symlink into `/tmp`, symlink into the checkout, resolved print (tmpdir and declared) | M7, RM2, V1, V1b, N15, N16 |
| S05 | `/tmp` is refused for TMPDIR and for a declared root | S: TMPDIR `/tmp`, declared `/tmp/x`, symlink into `/tmp` | M9, RM8 |
| S06 | the checkout is refused for TMPDIR (resolved path, relative TMPDIR anchored at the cwd); a declared root inside the checkout only as `.helix/work` (by component, not by name prefix); the checkout is derived from the library location | S: TMPDIR in the checkout (absolute, relative, symlink), declared root in the checkout, `.helix/work`, `.helix/workx`, symlink to `.helix/work` | M5, D4, D5, V1, V1b, N26, N27 |
| S07 | the passwd home is refused for TMPDIR only; a declared root under it is accepted (the declaration is the consent) | S: TMPDIR under the home redirected, declared work dir under the home accepted | M6, M10, N1 |
| S08 | location prefix test is by path component, and the location itself matches | S: siblings sharing a name prefix accepted; TMPDIR equal to the home, the checkout, `/tmp` refused | RM4, D15 (equivalent, see below) |
| S09 | declared sources and order: `HELIX_WORK_DIR`, first line of `HELIX_WORK_DIR_FILE`, `HELIX_WORK_VOLUMES` (colon list); relative roots ignored; empty or blanks-only first line declares nothing (R5-9); unreadable file declares nothing | S: order cases, blank first line, blanks-only first line, leading blanks, missing file, later volume entry used, relative root | M13, M16, D9, D10, D11, N11, N12 (see equivalents) |
| S10 | scratch mode tries TMPDIR first (unset means `/tmp`, refused); copy mode never uses TMPDIR and uses `<root>/copies` | S: kept TMPDIR, unset TMPDIR, `--copy` cases, copy message does not blame TMPDIR | M11, D16, N4, N10 |
| S11 | `--skip-undeclared`: exit 77 with `SKIP reason=work_dir_undeclared` only when asked and nothing is declared | S: five `--skip-undeclared` cases and the no-flag case | S1, S2, S3, N25 |
| S12 | nearest existing ancestor must be a writable, searchable DIRECTORY, else BLIND 2 with the reason (R4-5) | S: file ancestor, read-only ancestor, non-searchable ancestor, `/proc/1/x` | D6, D7, N18, N19, N20, N17 (see equivalents) |
| S13 | the floor is declared data: environment over `config/scratch_work.conf`, a percentage floor honoured, nothing declared = BLIND 2, no invented default, unusable floor = BLIND 2 | S: no floor, conf floor, env over conf, percentage floors (env and conf) | M12, M14, M15, D12, N5 |
| S14 | free space and budget: `free < floor` refused 1 (own message), `need > free - floor` refused 1, both boundaries exact | S: boundary cases (equal, +1, free == floor, free == floor-1 with message) | M3, M3b, M8, D8, N8, N28 |
| S15 | a failing space measurement is BLIND 2, never refused 1 | S: failing `df` for free space and for the percentage floor | RM5 |
| S16 | `storage_budget.sh` must be sourceable, else BLIND 2 | S: copy of the library without it | A_sh_orexit->true (3e595b) (see equivalents) |
| S17 | the base is created or the library exits 2: a failing `mkdir` (name too long) and a failing `mktemp` (prefix too long) are BLIND 2 with EMPTY output, never 0 or 1 (R5-7, R5-8) | S: over-long declared root, over-long prefix | A_sh_exit2->0, A_sh_exit2->1 (b7e038 family), N23, N24 (see equivalents) |
| S18 | the directory is fresh (two calls, two names, the second empty), private (0700, owned by the caller, also under `umask 000`) and named PREFIX + 8 random characters (R5-5, R5-6) | S: two calls, mode and owner, name pattern | V6, V7, N14 |
| S19 | nothing is created on a refusal | S: floor violated (find count unchanged), undeclared (nothing in the checkout), every `[ -z "$d" ]` refusal case | covered by the exit-code mutants |
| S20 | a shell caller must refuse an empty or missing path and pass every library code through (R5-7) | S: stubbed library, six caller cases | C1 to C7 |

### Python front end (`scratch_root.py`)

| Id | Decision | Proving test case | Mutants killed |
| --- | --- | --- | --- |
| P01 | exit-code classes: 1 refused, 77 skip, anything else (2, 5) blind; rc 0 with EMPTY output is blind (R5-7); a printed path is registered canonical; NEED_BYTES passed as an integer | P: stubbed library for each code, empty output, symlinked output, float budget | RP7, S4, N30, N31, N42, N43, N44 |
| P02 | `make_or_exit` prints `SKIP ...` on stdout and exits 77, `BLIND ...` on stderr and exits 2, `REFUSED ...` on stderr and exits 1 | P: skip, blind, refused cases | P5, S5, N45 |
| P03 | flags reach the library in both modes | P: skip (scratch) and skipcopy cases, copy base location | P6, S6, S7 |
| P04 | cleanup at normal exit and on TERM, INT, HUP with exit 128+n | P: signal loop, normal exit | P1, P2, N38, N39 |
| P05 | only the owner process cleans up: a forked child (normal exit, TERM, own base) never removes or stops the parent's bases (R5-14) | P: fork, forksig, forkmake | N47, N48, N49 |
| P06 | `remove()` takes exactly a base it made: not its parent, a sibling, a same-prefix name, a subdirectory, `''`, `/`, a link to one; judged on the resolved path; forgotten after removal (R5-2) | P: ownership cases, another spelling, removal then re-created stranger | P3, V9, N32, N33 |
| P07 | cleanup never follows a symlink, never chmods a foreign directory behind one, makes an unreadable base and subdirectories removable, never raises (R5-4) | P: linkdir (mode of foreign dir and its subdir), unreadable base, read-only parent | P8, V3, N34, N35, N36, N37 |
| P08 | descendant walk: recursive, parent chain from the stat line (last `)`), zombies skipped, own uid only (R5-15), never itself, never pid 1 | P: tree, odd command name, uid case, descendants of self | RP1, RP4, RP5, D3 (see equivalents), V11, N40, N41, N51 (see equivalents) |
| P09 | stop order: SIGTERM, grace (15 s) while descendants remain, then re-list and SIGKILL (R5-3); single pids only, never a process group | P: tree, grace, stubborn, regrow, sibling in the caller's group | D1, D2, RP2, RP3, V10, N50 (see equivalents) |
| P10 | descendants are stopped BEFORE the bases are removed | P: child writing into the base | P4 |

## Judged equivalent mutants

Each reason below was checked by running the mutant against the tests and, where stated, by a probe. A mutant is listed here only when no
observable difference (exit code, standard output, files made, files removed, processes left) exists.

| Mutant | What it changes | Why it is equivalent |
| --- | --- | --- |
| `V1b_checkout_declared_unresolved` | declared-root checkout check on the unresolved path (R5-1) | the loop resolves each declared candidate (`c=$(realpath -m ...)`) BEFORE sr_validate, so `$r` and `$p` are the same string for a declared root; the R5-1 mutant is not reachable on this line (the undeclared line is V1, killed; the resolved-candidate cases are killed by N16) |
| `N17_ancestor_stop_dropped` | ancestor walk without the root stop | `/` always exists, so `[ ! -e "$a" ]` is false there and the walk ends without the second condition |
| `N50_py_sigterm_wait_only_if_pids` | grace wait also without pids | with an empty list the wait loop tests `_descendants()` once, finds it empty and ends at once: the same result without the guard |
| `N51_py_k_gt_0` | pid 1 may be listed | pid 1 can be listed only as a child of a pid already in the todo list; init's parent is 0 and the walk starts at this process's own pid (above 1), so pid 1 is never reachable |
| `D3_self_not_excluded` | own pid not excluded from the walk | a process is never its own descendant: the walk starts at the children of the root pid and a pid is listed once, so the own pid never reaches the test |
| `D15_exact_root_accepted` | second pattern of under() dropped (equivalent: "$1/" equals "$2/" only when "$2"/* matches it, the star matches the empty string) | "$1/" equals "$2/" only when "$1" equals "$2", and then "$2"/* matches "$2/" already (the star matches the empty string), so the second pattern is redundant |
| `A_sh_ret1->0_5c02b1` | line 42: p="$(realpath -m -- "$r")" \|\| return 1 | sr_validate is only called with a non-empty argument (TMPDIR or `${TMPDIR:-/tmp}`, or the realpath of a non-empty root + sub) and `realpath -m` fails only for an empty argument (probe: a 5303-byte path succeeds), so the branch is unreachable |

## Decisions changed in this round

- `under()` returns 0 for an ancestor of `/` (a passwd home of `/` used to match nothing, R5-13).
- The library never exits with an empty or missing printed directory: `mkdir` and `mktemp` failures give exit 2 with a message (R5-7, R5-8); the redundant `case ... t="$PWD/$t"` anchoring line was removed because `realpath -m` already anchors a relative path at the cwd.
- A first line of `HELIX_WORK_DIR_FILE` that is only blanks declares nothing (the existing `sed` behaviour), now pinned (R5-9). A first line with blanks before a path is a relative declaration and is ignored (exit 2, not SKIP).
- `scratch_root.py`: an owner pid guards cleanup and signal handling (R5-14); a forked child that makes its own base owns only that one; the base itself is made accessible before the walk, subdirectories become 0700 (not 0755).
- The pi logic wrapper refuses an empty or missing directory with exit 2 (R5-7).

## Mutant count and how to re-measure it

`python3 tests/lib/test_scratch_root_mutations.py --count` prints the exact count and `--check-doc` fails when `docs/scripts/scratch_root.md`
does not hold the same line. The run itself prints `total=... killed=... equivalent=... survived=... invalid=...`. See
[`../scripts/scratch_root.md`](../scripts/scratch_root.md) for the current line and the evidence below.

Final run (`python3 tests/lib/test_scratch_root_mutations.py --jobs 4`): `total=157 killed=150 equivalent=7 survived=0 invalid=0`. Count line in `scratch_root.md`: `Mutants: 157 (117 hand-written, 40 derived mechanically, 7 judged equivalent)`.

## Not covered

- Running as root (the ancestor-permission cases are skipped for uid 0; a root caller bypasses mode bits).
- A process reparented before cleanup (a double fork) cannot be reached by the descendant walk; a small pid-reuse window exists between listing and kill (R4-8, unchanged).
- A SIGKILL of the owning process leaves its bases in the work-data area (never in the checkout).
- Inode exhaustion or quota on the declared volume as a cause of a failing `mkdir` (UNCONFIRMED, not measured).
- `/dev/shm` and `/var/tmp` are accepted for scratch mode (R4-4, unchanged).
