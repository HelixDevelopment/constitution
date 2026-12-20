# Scratch-root library: decision inventory (round-5 structural replacement, structural round 1 additions)

| Field | Value |
| --- | --- |
| Revision | 7 |
| Created | 2026-12-18 |
| Last modified | 2026-12-19T15:00:00Z (revision 7: round hdr_v2_r1: group forms, SR_KILLREC value, oracle decoy control, census check wording); 2026-12-19T13:00:00Z (revision 6: structural replacement round, review hdr_r5: class inventory, N8 decision, mutant count 282); 2026-12-19T02:10:00Z (revision 5: structural round 5, review hdr_s4: exact tag match, guard wiring, exact percentage bound, runner mutants; revision 4: structural round 4, review hdr_s3: one numeric parser, signal guard in the mutation run; revision 3: structural round 3, review hdr_s2) |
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
| S16 | `storage_budget.sh` must be sourceable, else BLIND 2 | S: copy of the library without it | the derived `A_sh_exit2->0` and `A_sh_exit2->1` mutants of the `. "$HERE/storage_budget.sh" \|\| ... exit 2` line (ids carry a hash of the line; list them with `--list`) |
| S17 | the base is created or the library exits 2: a failing `mkdir` (name too long) and a failing `mktemp` (prefix too long) are BLIND 2 with EMPTY output, never 0 or 1 (R5-7, R5-8) | S: over-long declared root, over-long prefix | the derived `A_sh_exit2->0` / `A_sh_exit2->1` mutants of the `mkdir` and `mktemp` lines, N23, N24, MD1 to MD3 |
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
| P07 | cleanup never follows a symlink, never chmods a foreign directory behind one, makes an unreadable base and subdirectories removable, never raises (R5-4); made true in structural round 1 (S1-2): every os call of the cleanup is guarded, a tree deeper than PATH_MAX is removed or left without an exception, each base is handled on its own, SIGTERM ends with 143 | P: linkdir, unreadable base, read-only parent, deep tree remove / atexit / SIGTERM / `except Exception`, NUL and over-long names, forced failures of chmod, rmtree, listdir, realpath | P8, V3, N34, N35, N36, N37, RP05, RP08, RP11, PM1 to PM14 |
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

## Structural round 1 additions (review `hdr_s1`, S1-1 to S1-16)

Class inventories first, then the tests and mutants (all mutants below are killed in the final run).

### Numeric input handling (S1-1)

| Id | Input | Decision | Proving test | Mutants |
| --- | --- | --- | --- | --- |
| NU1 | `NEED_BYTES` | digits only, at most 18 significant digits (leading zeros do not count, never octal); more is exit 2, never a wrapped comparison | S: 2^63, 19 digits, 2^64+1, 41 digits refused; 18 digits accepted (exit 1 when too big); leading zeros; all zeros | NM1 to NM4, RS01 |
| NU2 | `STORAGE_FLOOR_MIN_BYTES` | same limit, from the environment AND from `config/scratch_work.conf` | S: 20-digit floor from both sources, 18-digit floor | NM5 to NM8, RS03 |
| NU3 | `STORAGE_FLOOR_PCT` | same limit | S: 20-digit PCT | NM9, NM10 |
| NU4 | measured volume size with a percentage floor | at most 2^63/99 = 93165374109644200, else exit 2 (the product would wrap) | S: boundary 93165374109644200 accepted, ...201 refused | NM11, NM12, RS11 |
| NU5 | measured free space and the computed floor | plain integers of at most 18 digits, taken as decimal (`10#`), else exit 2 | S: stub `storage_budget.sh` with `0010`, `0020`, `0008`, bad values, MIN_BYTES winning over PCT | NM13 to NM16, RS12 |

### Arguments, created modes, configuration errors

| Id | Decision | Proving test | Mutants |
| --- | --- | --- | --- |
| AG1 | at most `[--copy] [--skip-undeclared] PREFIX NEED_BYTES`: a third positional argument or a misplaced flag is exit 2, nothing made (S1-5) | S: `p 1024 --copy`, `--bogus`, `-x` | AR1, AR2, RS15 |
| AG2 | a prefix starting with a dash is refused | S: `-x` prefix | AR3 |
| MO1 | a created base, declared root, its missing parents, `tmp/` and `copies/` are mode 0700 under umask 000; an existing directory keeps its mode (S1-4) | S: umask-000 creation cases | MD1 to MD3 |
| CF1 | `HELIX_WORK_DIR_FILE` set but unreadable (missing, a directory, no permission) is a configuration error, exit 2, also with `--skip-undeclared`, WHEN NO OTHER declared location is usable; a usable lower-priority `HELIX_WORK_VOLUMES` root is then used (rc 0, the unreadable file is passed over; review S2-6, the chosen root is still validated and floor-checked); an empty variable is "nothing declared" (S1-8) | S: unreadable and directory cases, empty variable gives 77, no filename leak | FB1 to FB4, D10 |
| CF2 | duplicate key in `config/scratch_work.conf`: the first line wins | S: duplicate key | derived mutants of the config reader |
| CF3 | a `HELIX_WORK_VOLUMES` entry containing a blank is not split silently | S: blank entry | derived |
| CF4 | the message names the reason: all declared locations refused versus nothing declared (S1-12) | S: message cases | FB3 |
| CF5 | a declared root that is a symlink loop is skipped and the next root used (the `realpath -m` failure on the loop is the only reachable `return 1` of the validator; the former equivalent judgement was wrong) | S: loop-root case (conditional on `realpath -m` failing on the loop on this host) | `A_sh_ret1->0` of the validator line |

### Round 4 decisions (review hdr_s3)

| Id | Decision | Proving test | Mutants |
| --- | --- | --- | --- |
| NP1 | `storage_budget.sh` has ONE parser for every number from outside, `_storage_norm`: digits only, leading zeros stripped (never octal), at most 18 significant digits, else refusal (usage 2 for an argument or environment value, UNKNOWN 3 for a measurement); `df -Pk` and `du -sk` values are bounded at 9007199254740991 before the x1024 (R3-3, R3-4, R3-7) | `test_storage_budget.sh` T11 matrix: `050`, `08`, `000`, 19 and 20 digits, negatives, blanks, hex, `1e3`, pct 18446744073709551666, padded and overlong df/du values | SBN1-5, SBK1-3, SBD1-4, SBU1-3, SBF1-6, SBC1-2, SBB1-3, SBE1, SBP1-5 |
| NP2 | an all-digit `df -B1` answer that the parser refuses is NOT retried through `df -Pk` (an unusable measurement is never turned into a usable one) | T11 overlong-not-rescued; scratch_root "free overflow" / "size overflow" | SBD4 |
| NP3 | `scratch_root.sh` keeps its own `sr_u63`, deliberately not shared (stub libraries must be judged independently); the two parsers are pinned equal by a twin table | `test_scratch_root.sh` section 47 | NM1-3 |
| NP4 | the gate `cm_storage_floor_and_scratch_budget.sh` oracle reads the volume size with `10#` and skips honestly above 18 digits (R3-7 direct caller) | gate and its mutation test | gate mutants |
| NP5 | floor tests use a fixed df/du shim, no dependence on real free space (R3-6, equality asserted) | T1, T2, T3, T10 | SBC1-2 |
| RM1 | `remove()` never changes the mode of a sibling, the base's parent or a twin parent (R3-2) | `test_scratch_root_py.py` mode-preservation case | R3_01 (adopted) |
| RM2 | `inf` and `-inf` as `need_bytes` are Blind (R3-5) | `test_scratch_root_py.py` bad-value loop | derived |
| SG1 | the runner appends a guard prologue to every mutated copy of `scratch_root.py`: `os.kill` and `os.killpg` signal only processes whose `/proc/PID/environ` carries this run's `SR_TAG`; any other target is recorded as refused in `SR_KILLREC` and never signalled. A SIGKILLed runner leaves an orphan adopted by `systemd --user`; the subreaper alone cannot prevent that, the guard does (R3-1) | `--selftest-sigkill` (stand-in runner SIGKILLed mid-RP5, outsider untouched; negative control: without the guard the outsider is signalled) | RP5, D3, N51 (all run with the guard) |
| SG2 | the walk-root set `SERIAL` is pinned: a missing member is reported (R3-8) | `--selftest-serial` | n/a |
| TM1 | the temp directory of test 19 is `/tmp/sr_t.$SR_TAG`, swept by the runner after every file and at reap (S2-5) | `--selftest-tmpclean` | n/a |
| RV1 | adopted reviewer mutants R3_01, R3_02, R3_03, R3_05, R3_15, R3_17, R3_18 | the tests named above | those ids |

### Cleanup-path os calls (S1-2, S1-9, S1-10, S1-11)

| Id | Call | Decision | Proving test | Mutants |
| --- | --- | --- | --- | --- |
| CL1 | `realpath`, `islink`, `isdir` in `_rm` | `OSError` and `ValueError` (NUL, over-long name) give "nothing to remove" | P: NUL and over-long names | PM1 |
| CL2 | base `chmod` | guarded | P: forced failure | RP05, PM2 |
| CL3 | per-subdirectory `chmod` in the walk | guarded (the tree may be deeper than PATH_MAX) | P: deep tree, forced failure | RP11, RP08 |
| CL4 | `shutil.rmtree` | `OSError` caught, no exception out | P: forced failure, deep tree | PM3 |
| CL5 | `listdir("/proc")` in `_descendants` | failure gives an empty list | P: forced failure | PM6 |
| CL6 | `_stop_descendants` in `_cleanup_all` | failure does not stop the removal of the bases; runs even when no base was made (S1-9) | P: forced failure, nobase | P4, PM7 |
| CL7 | one base per try | a base that cannot be removed does not stop the next (S1-9) | P: two bases | PM8 |
| CL8 | `remove()` | owner guard: a forked child never removes the parent's base (S1-10); its own `realpath` is guarded | P: forkremove, deep-tree remove | PM4, PM5 |
| CL9 | `_on_signal` | `try/finally os._exit(128+n)`: SIGTERM gives 143 even when the cleanup raises (S1-2) | P: deep2sig, deep2catch, forced raise | PM9 |
| CL10 | `_install_signals` | `ValueError` from a non-main thread is caught; the base is registered before the handlers; handlers are installed once and on the first main-thread call (S1-11) | P: thread, signals installed once, forced failure | PM10 to PM14 |

Process hygiene (S1-3): every process a test or the mutation runner starts carries `SR_TAG`; the runner reaps the tag (single pids, own uid) after every test file, on TERM, INT, HUP and at exit, and ends with `LEFTOVER processes tagged by this run: 0`; `test_scratch_root_py.py` asserts it too. Reviewer mutants RS01, RS03, RS11, RS12, RS15, RP05, RP08, RP11 are adopted under the same ids (RP11 as `RP11_rm_chmod_unguarded`).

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

Count line in `scratch_root.md` at structural round 5: `Mutants: 280 (215 hand-written, 65 derived mechanically, 11 judged equivalent)`; the round-3 line was `Mutants: 270 (208 hand-written, 62 derived mechanically, 11 judged equivalent)`. Round-3 runs (sacrificial clone under an empty `mktemp -d` parent, `--jobs 3`, fake HOME, `TMPDIR` and `HELIX_WORK_DIR` outside the checkout): ONE full run on commit `c1791c23`: `total=234 killed=227 equivalent=6 survived=1 invalid=0`, `LEFTOVER 0`, `SUBREAPER OK`; the one survivor, `D14_slash_prefix_accepted`, was caused by the new S2-9 pattern (`../esc_` is now refused by the `..*` arm too, so the old test no longer separated the slash arm); a test with a slash NOT at the start of PREFIX was added in `6ece6d18` and `D14`, `AR3`, `AR4` were re-run on that commit: `total=3 killed=3 survived=0`, `LEFTOVER 0`. The set was therefore NOT re-run as one single full run on the final commit `6ece6d18` (the later commit only adds the three test cases and this documentation). The earlier line below stays as the round-2 record. Older (round-2) line: `Mutants: 224 (165 hand-written, 59 derived mechanically, 6 judged equivalent)`. The reviewer full run on `c9a879b3` (review hdr_s2, `--jobs 3`): `total=224 killed=218 equivalent=6 survived=0 invalid=0`. Runs (`--jobs 4`, fake HOME): full run on commit `c1d91efd`: `total=224 killed=213 equivalent=6 survived=5 invalid=0`; the five survivors (N7, N12, N37, D13, RS11: the 18-digit check made the older shape check redundant in exit code, and the mode-000 config file and the rmtree call contract were unpinned) were then killed by new tests in commit `6d296620` and re-run on that commit: `total=5 killed=5 survived=0` (`LEFTOVER ... 0` in both). The round-2 set was not re-run as one full run on that commit by its author; the independent review did (above).

Hazard found while running it: the existing `remove('')` / `remove('/')` victims became real removals under the `P3_ownership_check_removed` mutant and deleted the checkout the runner ran from (twice). The two victims now run against recorders and the runner starts every test with cwd = the mutant's own copy.

## Not covered

- Running as root (the ancestor-permission cases are skipped for uid 0; a root caller bypasses mode bits).
- A process reparented before cleanup (a double fork) cannot be reached by the descendant walk; a small pid-reuse window exists between listing and kill (R4-8, unchanged).
- A SIGKILL of the owning process leaves its bases in the work-data area (never in the checkout).
- Inode exhaustion or quota on the declared volume as a cause of a failing `mkdir` (UNCONFIRMED, not measured).
- `/dev/shm` and `/var/tmp` are accepted for scratch mode (R4-4, unchanged).

## Structural replacement round (review hdr_r5)

Class inventory (a property the doc claims that no test pins), answered by classes, not instances:

| Class | Closed by |
| --- | --- |
| a guard on every CALL PATH of the guarded function list (`os.kill`, `os.killpg`) | `guarded_calls()` reads the list from the guard text; `--selftest-guardtag` runs one scenario and one negative control per path and fails when a path has none (N2: RV3, RV3b) |
| the kill record is wired end to end | `tag_env_for()` pinned in `--selftest-verdicts`; a control run with no `real` line is BLIND (exit 2); the python suite asserts its own pass-through (N3: RV10, RV10b, RV10c, RV10F, RV11) |
| the generated guide census follows every manifest row change | `test_scratch_root_runner_mutants.py --check-census` (exit 0 or 1, a manual check with no automatic caller) next to `--sync-guide` (N1); the automatic protection is `CM-FULL-SUITE-MANIFEST-COMPLETE` and `run_full_suite.sh --verify-manifest` (hdr_v2_r1 F5) |
| an oracle that can be true for the wrong reason | full-run mutants are judged by an exact exit code plus text per mutant (N6) |
| a kill that proves nothing without a clean control | every mutant kind has an unmutated control that runs first (N7) |
| the GROUP forms of the guard (a negative pid, a tagged group leader, a mixed group, every pid or pgid at or below 1) | `guardgroup_run`: a real mixed group of our own plus a recorder for the forms at or below 1 (never a real signal there, section 11.4.263); faulty guards RVR2, RVR3, RVR3c fail it; RVR10 is equivalent (hdr_v2_r1 F1) |
| the VALUE of a pass-through, not only its presence | the python suite compares `SR_KILLREC` with the runner's value (RVR4); `control_killrec_blind` pins the missing record file (RVR7) (hdr_v2_r1 F2) |
| an oracle that is specific for the wrong reason | a decoy runner mutant (rc 3, not GuardMissing) is a control of `FULL_ORACLE` and must be judged SURVIVED (hdr_v2_r1 F3) |
| stray log or scratch files in a commit | `r5tmp.log` removed (N4); runs write to the work-data location only |

N8 (the percentage pre-check): decided as PINNED, not equivalent. The exit code is the same without the pre-check's decimal reading, but the
run writes `value too great for base` or `division by 0` to stderr, so three shell cases assert a clean stderr for `09`, `0000000000000000008` and `0`, and the library
mutants SRB4 (`-ge 0`) and SRB5 (`10#` dropped) are killed by them (real run, both KILLED). `010` and `050` read as octal in the pre-check give no stderr and the same exit code
because `storage_floor_bytes` applies its own exact bound: that single reading stays equivalent, measured by the reviewer, and is not given a mutant of its own.

## Landing note (review hdr_s4 F8)

Nine commits of the branch carry `Roadmap-Item: UNFILED - owed (...)` and two carry none; history is not rewritten. `scripts/release/land_vehicle.sh prepare`
treats `UNFILED - owed (...)` as neither a placeholder nor an id under its default patterns, so landing needs
`--placeholder-re '^(CON-050|CON-PENDING-[A-Za-z0-9._-]*|<TO-BE-MINTED[^>]*>|UNFILED - owed .*)$'` (the option exists; the default stays strict) and a minted id for the item.
The spotted failures named in `74e9cb6e` (SNAPSHOT x5, opencode no-verdict, 8 helper rows) are still NOT tracked items (§11.4.302(B)): they need `ISSUE` records by the conductor.
