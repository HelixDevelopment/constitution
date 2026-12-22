#!/usr/bin/env bash
# tests/test_run_full_suite_preflight.sh -- self-test of `run_full_suite.sh --preflight` (CON-PENDING-CYCLE-TIME).
# Oracle strategy: SPECIFIED. --preflight runs the two cheap refusals of a full retest (the section 11.4.46
# recent-work artefact, the manifest classification) and runs NO unit; it must answer with the SAME distinct
# exits the real run would (12, 3), 0 on success, and 2 when combined with --snapshot.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
R=${FSR_RUNNER:-$HERE/scripts/run_full_suite.sh}
T=$(mktemp -d "${TMPDIR:-/tmp}/rfs_pre.XXXXXX") || exit 2
: "${T:?}"
export HOME="$T/home"; mkdir -p "$HOME"
export FULL_SUITE_TMPDIR="$T"
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
cleanup() { TMPDIR="$(dirname "$T")" safe_rm_rf "${T:?}" >/dev/null 2>&1; }
trap cleanup EXIT
fail=0
chk(){ if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (want '$3' got '$2')"; fail=1; fi; }
gitc(){ git -C "$1" -c user.email=a@b -c user.name=t "${@:2}"; }
mkroot(){
  mkdir -p "$1/tests/a" "$1/config"
  printf 'ceiling=2\nadopted_rows=2\n' > "$1/config/full_suite_excluded_ratchet_baseline.txt"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$1/tests/a/test_x.sh"
  git init -q "$1" && gitc "$1" add -A && gitc "$1" commit -q -m init
}
# A: root with NO manifest -> manifest problem, exit 3, nothing run
A="$T/a"; mkroot "$A"
bash "$R" --root "$A" --preflight >"$T/a.log" 2>&1; chk "A manifest missing -> exit 3" "$?" "3"
# B: valid manifest, no tracker -> exit 0 and PREFLIGHT-OK line
bash "$R" --root "$A" --generate-manifest --write >/dev/null 2>&1; gitc "$A" add -A; gitc "$A" commit -q -m man
bash "$R" --root "$A" --preflight >"$T/b.log" 2>&1; chk "B clean root -> exit 0" "$?" "0"
grep -q 'PREFLIGHT-OK' "$T/b.log"; chk "B prints PREFLIGHT-OK" "$?" "0"
# C: tracker present, no recent-work artefact -> exit 12 BEFORE the manifest is looked at
mkdir -p "$A/docs"; : > "$A/docs/Issues.md"; gitc "$A" add -A; gitc "$A" commit -q -m trk
bash "$R" --root "$A" --preflight >"$T/c.log" 2>&1; chk "C recent-work missing -> exit 12" "$?" "12"
grep -q 'NOTHING WAS RUN' "$T/c.log"; chk "C says nothing was run" "$?" "0"
# D: --snapshot is refused (preflight inspects the live tree)
bash "$R" --root "$A" --preflight --snapshot >"$T/d.log" 2>&1; chk "D --preflight with --snapshot -> exit 2" "$?" "2"
# E: override: the recent-work check is SKIPPED, so the line must NOT claim OK (F1), and no unit ran (F7:
# no engine output directory and no summary file was created under the fixture tmp dir).
bash "$R" --root "$A" --preflight --allow-unvalidated-recent-work >"$T/e.log" 2>&1; chk "E override + valid manifest -> exit 0" "$?" "0"
grep -q 'PREFLIGHT-OVERRIDDEN' "$T/e.log"; chk "E override prints PREFLIGHT-OVERRIDDEN" "$?" "0"
grep -q 'PREFLIGHT-OK' "$T/e.log"; chk "E override never prints PREFLIGHT-OK" "$?" "1"
ls "$T"/full_suite* "$T"/*/summary* >/dev/null 2>&1; chk "E no unit ran (no engine output)" "$?" "2"
# G (F1): --preflight with a mode that skips the recent-work check must refuse, never print PREFLIGHT-OK
for m in --list --verify-manifest --sync-guide --generate-manifest --check-known-open --help; do
  bash "$R" --root "$A" --preflight "$m" >"$T/g.log" 2>&1; chk "G --preflight $m -> exit 2" "$?" "2"
  grep -q 'PREFLIGHT-OK' "$T/g.log"; chk "G --preflight $m never prints PREFLIGHT-OK" "$?" "1"
  bash "$R" --root "$A" "$m" --preflight >"$T/g2.log" 2>&1; chk "G $m --preflight (order swapped) -> exit 2" "$?" "2"
done
# F: release.sh --with-retest runs the preflight at the top of VALIDATE, before badges/manifest/digests/retest
# (structural check -- LIMIT: source order only; the behaviour is covered by A-E).
rel="$HERE/scripts/release/release_all.sh"
pf_l=$(grep -n 'run_full_suite.sh" --preflight' "$rel" | head -1 | cut -d: -f1)
bd_l=$(grep -n 'compute_badges.sh" --check' "$rel" | head -1 | cut -d: -f1)
[ -n "$pf_l" ] && [ -n "$bd_l" ] && [ "$pf_l" -lt "$bd_l" ]; chk "F release.sh preflight precedes the VALIDATE checks" "$?" "0"
exit "$fail"
