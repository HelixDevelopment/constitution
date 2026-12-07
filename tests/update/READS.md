# Census of git-read captures in scripts/update.sh (U-01c, §11.4.276(C) class-exhaustive)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-02 |
| Last modified | 2026-12-03T13:40:19Z |
| Status | active |
Class: a git read that FAILS (exit 128, lock, damaged object) must never be read as "no" / 0 / absent / empty when the
answer decides something. Every `$(g …)` capture and process substitution in the script is listed with its handling.
`tests/update/test_update.sh reads_census` compares this list with the script (control needle included): a capture not
listed here, or a listed one that vanished, fails the test. The status-returning helpers (`gv`, `gv2`, `cap`, `has_ref`,
`is_anc`, `in_tree`, `path_maybe_present`, `stash_count_v`) are not captures: they return the git status and each caller
branches on it; they are covered by the failure sweeps (`failsweep_R/M/T/I/W`), which make every git call fail in turn.

Round 3 (R2-3): `gitpath` is gone: where git keeps a file is read with `gitpath_v` (returns the git status), and `op_in_progress` /
`index_locked` answer 0 / 1 / 2 (2 = could not be told, reported FAILED, never a false "in progress" SKIPPED). The reads of a
file that is not git's own (`.gitmodules`, `.git` of a submodule) use `path_state` (0 present, 1 provably absent, 2 cannot be told,
EACCES is never absence) and `gitcfg_v` (`git config -f` answers exit 1 WITH an error text when the file cannot be read: that is a
failure, not "no key"); both are covered by `sc_walk_unreadable`, `sc_failsweep_cfg`.

Classes: FAIL-CLOSED (a failure refuses the step or reports FAILED/CONFLICT), FAIL-SAFE (a failure only blocks a write or
leaves state alone), HARMLESS (text for a message only).

KEYS (function<TAB>capture, then the class and why):

```
ap_back	$(g "$1" rev-parse -q --short HEAD 2>/dev/null	HARMLESS	message text after a failed step
ap_drop	$(g "$1" rev-parse -q --verify refs/stash 2>/de	FAIL-SAFE	empty differs from the saved id, so the stash is kept, never dropped
ap_move	$(g "$1" update-ref --no-deref -m "$5" HEAD "$3	FAIL-CLOSED	same
ap_move	$(g "$1" update-ref -m "$5" HEAD "$3" "$4" 2>&1	FAIL-CLOSED	the exit status is checked, a failure rolls back/reports
ap_publish	$(g "$d" -c core.quotepath=off diff --name-only	HARMLESS	file list for the message only
ap_publish	$(g "$d" -c submodule.recurse=false read-tree -	FAIL-CLOSED	exit status checked (two sites: reset, switch)
ap_publish	$(g "$d" rev-parse -q --verify HEAD 2>/dev/null	FAIL-CLOSED	HEAD re-checks: empty never equals the expected id, so the step is reported as not as expected (five sites)
ap_publish	$(g "$d" stash apply "$st" 2>&1	FAIL-CLOSED	exit status checked, the stash is kept on failure
ap_publish	$(g "$d" stash apply --index "$st" 2>&1	FAIL-CLOSED	same
ap_publish	$(g "$d" stash store -q -m "update.sh: autostas	FAIL-CLOSED	exit status checked: no stash entry means nothing is cleared
main	$(g "$ROOT_ABS" rev-parse --show-toplevel 2>/dev/null	FAIL-CLOSED	failure is usage error 2
order_remotes	$(g "$d" config --get "branch.$br.remote" 2>/de	FAIL-CLOSED	status 0/1 accepted, anything else returns 2
order_remotes	$(g "$d" remote 2>/dev/null	FAIL-CLOSED	failure returns 2; fetch_target reports FAILED, never "no remote"
parent_remote_url	$(g "$d" config --get "branch.$br.remote" 2>/de	FAIL-SAFE	empty falls back to origin; a wrong URL only makes the nested-init check refuse (url mismatch)
parent_remote_url	$(g "$d" symbolic-ref -q --short HEAD 2>/dev/nu	FAIL-SAFE	same
vbr_update	$(g "$d" merge-tree --write-tree "$TARGET" "$pr	FAIL-CLOSED	failure gives an empty expected tree, so the verified result cannot match and the step reports CONFLICT/FAILED
vbr_update	$(g "$VWT" rev-parse -q --verify 'HEAD^{tree}' 2>	FAIL-CLOSED	empty never equals the expected tree
vbr_update	$(g "$VWT" rev-parse -q --verify HEAD 2>/dev/null	FAIL-CLOSED	empty is FAILED
vbr_update	$(g "$d" rev-parse -q --verify "$TARGET" 2>/dev	FAIL-CLOSED	empty result is FAILED "could not read the verified result" (two sites)
vbr_update	$(g "$d" stash create "update.sh: autostash" 2>	FAIL-CLOSED	empty with uncommitted changes is FAILED, nothing changed
```
