#!/usr/bin/env bash
# tests/release/test_con446_516_517.sh - hermetic tests of three v74 release-tooling blockers.
#   CON-446  the drift-check runner (scripts/release/lib/landing_drift_checks.sh, step 6b of land_vehicle.sh and
#            the pull-request check) ran the check scripts from the landing candidate, so a vehicle could weaken
#            the check it is judged by (section 11.4.240 producer/verifier).
#   CON-516  tag_and_release.sh read the remote back with the FETCH url while `git push` writes to the PUSH url.
#   CON-517  tag_and_release.sh --dry-run printed `RESULT: OK dry-run` while the GitHub repository-identity
#            de-duplication was unconfirmed (gh absent or not authenticated).
# Class (section 11.4.289(C)): GATE-LOGIC tests. Real git and real local bare repositories; gh is a UNIT-CLASS
# double on PATH. They prove the scripts' logic only; they are NOT live evidence against any hosting platform.
# Usage: bash tests/release/test_con446_516_517.sh
#   LDC_LIB=<path>  tests another copy of the drift library;  TAR_SCRIPT=<path> another copy of tag_and_release.sh;  PRLC=<path> another copy of pr_landing_check.sh
# Exit 0 all pass, 1 a case failed. Prints "RESULT: pass=N fail=M".
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
LIB="${LDC_LIB:-$ROOT/scripts/release/lib/landing_drift_checks.sh}"
S="${TAR_SCRIPT:-$ROOT/scripts/release/tag_and_release.sh}"
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "PASS $*"; }; bad(){ fail=$((fail+1)); echo "FAIL $*"; }
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi; }
W="$(mktemp -d "${TMPDIR:-/tmp}/con446_test.XXXXXX")"; : "${W:?}"
cleanup(){ [ -n "${W:-}" ] && [ -d "$W" ] && . "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null && safe_rm_rf "$W" 2>/dev/null; }
trap cleanup EXIT; trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
G=(git -c user.email=t@t -c user.name=t -c init.defaultBranch=main -c advice.detachedHead=false)

# ======================================================================= CON-446
# fixture: a repository whose base holds a STRICT badge check (fails when STALE exists) and a library it sources;
# each case builds a candidate commit on top and runs ldc_run against it.
ld_mk() { # ld_mk <name>: fresh repo R with the base commit; sets R and BASEC
  R="$W/$1"; mkdir -p "$R"; "${G[@]}" init -q "$R"
  mkdir -p "$R/scripts/badges" "$R/scripts/gates" "$R/scripts/lib"
  printf 'strict() { [ ! -e "$1/STALE" ]; }\n' >"$R/scripts/badges/strict.sh"
  cat >"$R/scripts/badges/compute_badges.sh" <<'SH'
#!/usr/bin/env bash
root=""; while [ $# -gt 0 ]; do case "$1" in --root) root=$2; shift 2 ;; *) shift ;; esac; done
. "$(dirname "$0")/strict.sh"
strict "$root" || { echo "badge row is stale" >&2; exit 1; }
exit 0
SH
  printf '#!/usr/bin/env bash\nexit 0\n' >"$R/scripts/gates/cm_gate_env_reads_allowlisted.sh"
  ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m base ); BASEC="$(git -C "$R" rev-parse HEAD)"
}
rg() { git -C "$R" "$@"; }
rlog() { echo "$*"; }
rg_noarchive() { if [ "${1:-}" = archive ]; then tar -c -T /dev/null; return 1; fi; git -C "$R" "$@"; }   # a git double whose `archive` fails (CON-446 F6, RM1)
rg_nolstree() { if [ "${1:-}" = ls-tree ]; then return 1; fi; git -C "$R" "$@"; }   # a git double whose `ls-tree` fails: the base copy of a trusted file cannot be read (M02)
ld_run() { # ld_run: sets LRC and EV; runs ldc_run on R from BASEC to HEAD in a subshell with the library under test
  # a private TMPDIR per case (CON-446 F5): the scratch-tree check counts only this case's directories
  EV="$W/ev_$$_$RANDOM"; XT="$W/xt_$RANDOM"; mkdir -p "$EV" "$XT"
  # host-limit: test-fixture per-command wall-clock cap of 60 s on this one fixture invocation so a hang fails the test, not the suite
  ( . "${LD_LIB:-$LIB}"; LDC_GIT="${LD_GITFN:-rg}" LDC_LOG=rlog LDC_REF=refs/heads/main; DRIFT_TIMEOUT=60
    LDC_CALLER_FILE="${LD_CALLER:-$ROOT/scripts/release/pr_landing_check.sh}" LDC_CALLER_PATH=scripts/release/pr_landing_check.sh
    export TMPDIR="$XT"; ldc_head="$(git -C "$R" rev-parse HEAD)"; ldc_acc=""; _la="${LD_ACCEPT:-}"; for _n in ${_la//,/ }; do ldc_acc="${ldc_acc:+$ldc_acc,}$_n@$ldc_head"; done; [ -z "${LD_PATH:-}" ] || export PATH="$LD_PATH:$PATH"; [ -z "${LD_NOHOME:-}" ] || unset HOME
    ldc_run "$R" "$BASEC" "$ldc_head" "$EV" "$ldc_acc" "$ldc_head" ) >"$EV/out" 2>&1; LRC=$?
}
LTREE="$(cd "$(dirname "$LIB")/../../.." && pwd)"   # the tree the library under test belongs to (its judge, safe_rm.sh and protected_paths.list are its siblings)
ld_tree() { # ld_tree <dir>: a copy of the runner files of LTREE under <dir>/scripts; the library may then be edited in the copy
  mkdir -p "$1/scripts/release/lib" "$1/scripts/lib"
  cp "$LTREE/scripts/release/lib/landing_drift_checks.sh" "$LTREE/scripts/release/lib/ldc_judge.sh" "$LTREE/scripts/release/lib/ldc_sandbox.sh" "$1/scripts/release/lib/"
  cp "$LTREE/scripts/lib/safe_rm.sh" "$LTREE/scripts/lib/protected_paths.list" "$1/scripts/lib/"
}
ld_commit_runner() { # ld_commit_runner <tree dir>: commit that tree's runner files into R and make that commit the base (BASEC)
  mkdir -p "$R/scripts/release/lib" "$R/scripts/lib"; cp -r "$1/scripts/release/lib/." "$R/scripts/release/lib/"; cp "$1/scripts/lib/safe_rm.sh" "$1/scripts/lib/protected_paths.list" "$R/scripts/lib/"
  for _c in "$1"/scripts/release/*.sh; do [ -f "$_c" ] && cp "$_c" "$R/scripts/release/"; done
  ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m runner ); BASEC="$(git -C "$R" rev-parse HEAD)"
}
ld_row() { awk -F '\t' -v c="$1" '$1==c {print $5}' "$EV/drift_checks.tsv" 2>/dev/null; }

# L1 control: an honest candidate with no stale marker passes
ld_mk l1; ld_run; chk "L1 honest candidate: rc 0" "$LRC" 0; chk "L1 badges row PASS" "$(ld_row badges)" PASS
# L2 control: a candidate that is genuinely stale and keeps the strict check fails (needle that the check can fail)
ld_mk l2; : >"$R/STALE"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m stale ); ld_run
chk "L2 stale candidate with the strict check: rc 1" "$LRC" 1; chk "L2 badges row FAIL" "$(ld_row badges)" FAIL
# L3 (CON-446 RED) the candidate weakens the CHECK SCRIPT itself and is stale: it must still be judged by the base check
ld_mk l3; : >"$R/STALE"; printf '#!/usr/bin/env bash\nexit 0\n' >"$R/scripts/badges/compute_badges.sh"
( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m weaken ); ld_run
chk "L3 weakened check script in the candidate: still rc 1" "$LRC" 1; chk "L3 badges row FAIL-check-changed (the base copy fails, the changed candidate copy passes)" "$(ld_row badges)" FAIL-check-changed
# L4 (CON-446 RED) the candidate weakens a LIBRARY the check sources (the script text is untouched)
ld_mk l4; : >"$R/STALE"; printf 'strict() { return 0; }\n' >"$R/scripts/badges/strict.sh"
( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m weaklib ); ld_run
chk "L4 weakened sourced library in the candidate: still rc 1" "$LRC" 1; chk "L4 badges row FAIL-check-changed (the sourced library is in the check closure, so its change is a changed check)" "$(ld_row badges)" FAIL-check-changed
# L5 the candidate deletes the check script: FAIL-script-missing as before
ld_mk l5; ( cd "$R" && "${G[@]}" rm -q scripts/badges/compute_badges.sh && "${G[@]}" commit -q -m del ); ld_run
chk "L5 deleted check script: rc 1" "$LRC" 1; chk "L5 row FAIL-script-missing" "$(ld_row badges)" FAIL-script-missing
# L6 a check that is NEW in the candidate (absent from the base) runs from the candidate and is not required of the base
ld_mk l6; printf '#!/usr/bin/env bash\nexit 0\n' >"$R/scripts/gates/newcheck.sh"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m newcheck )
ld_tree "$W/l6tree"; awk '/^DRIFT_CHECKS=\(/ {print; print "  \"newcheck|scripts/gates/newcheck.sh||scripts/gates/newcheck.sh\""; skip=1; next} skip && /^\)/ {skip=0} !skip {print}' "$LTREE/scripts/release/lib/landing_drift_checks.sh" >"$W/l6tree/scripts/release/lib/landing_drift_checks.sh"
LD_LIB="$W/l6tree/scripts/release/lib/landing_drift_checks.sh" ld_run; chk "L6 new check from the candidate: refused, never run (FAIL-new-check): rc 1" "$LRC" 1; chk "L6 row FAIL-new-check" "$(ld_row newcheck)" FAIL-new-check
grep -q 'nothing was run' "$EV/out" 2>/dev/null && ok "L6 the log says nothing was run" || bad "L6 the log says nothing was run"
# L7 the trusted scratch tree is removed and the clone stays clean
ld_mk l7; ld_run; chk "L7 clone stays clean" "$(git -C "$R" status --porcelain)" ""
chk "L7 no scratch tree left behind" "$(ls -d "$EV"/tmp/ldc_trusted.* 2>/dev/null | wc -l | tr -d ' ')" 0
# L8 an unreadable base (not a commit) fails closed instead of running anything
ld_mk l8; BASEC=0000000000000000000000000000000000000000; ld_run
chk "L8 unreadable base: rc 1" "$LRC" 1

# --- round 2 (review r1a F1, F4, F5, F6)
# L9 (F1 RED, round 3 N2) the RUNNING library is a weakened copy of the base's and the HEAD carries the same weakened copy
# (base != head: a trust check that compared with the head, RV1, would accept it): refused by the tripwire
ld_mk l9; ld_tree "$W/l9base"; ld_commit_runner "$W/l9base"
: >"$R/other"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m unrelated ); ld_run
chk "L9 running library equals the base copy: rc 0" "$LRC" 0   # control: the needle can pass
ld_tree "$W/l9weak"; echo '# weakened' >>"$W/l9weak/scripts/release/lib/landing_drift_checks.sh"
cp "$W/l9weak/scripts/release/lib/landing_drift_checks.sh" "$R/scripts/release/lib/landing_drift_checks.sh"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m weaklib )
LD_LIB="$W/l9weak/scripts/release/lib/landing_drift_checks.sh" ld_run
chk "L9 weakened running library (head carries it too): rc 1" "$LRC" 1; chk "L9 row FAIL-runner-untrusted" "$(ld_row all)" FAIL-runner-untrusted
# L10 (F1 RED) the CALLING script is a weakened copy of the base's (base != head)
ld_mk l10; ld_tree "$W/l10base"; mkdir -p "$W/l10base/scripts/release"; cp "$ROOT/scripts/release/pr_landing_check.sh" "$W/l10base/scripts/release/pr_landing_check.sh"
ld_commit_runner "$W/l10base"; cp "$ROOT/scripts/release/pr_landing_check.sh" "$R/scripts/release/pr_landing_check.sh"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m addcaller -q )
ld_run; chk "L10 caller equals the base copy: rc 0" "$LRC" 0
{ cat "$ROOT/scripts/release/pr_landing_check.sh"; echo '# weakened'; } >"$W/weak_caller.sh"; cp "$W/weak_caller.sh" "$R/scripts/release/pr_landing_check.sh"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m weakcaller )
LD_CALLER="$W/weak_caller.sh" ld_run
chk "L10 weakened calling script: rc 1" "$LRC" 1; chk "L10 row FAIL-runner-untrusted" "$(ld_row all)" FAIL-runner-untrusted
# L11 (F1) a caller that does not declare itself is refused (fail closed)
ld_mk l11; EV="$W/ev_l11"; mkdir -p "$EV"; ( . "$LIB"; LDC_GIT=rg LDC_LOG=rlog LDC_REF=refs/heads/main; unset LDC_CALLER_FILE LDC_CALLER_PATH
  ldc_run "$R" "$BASEC" "$(git -C "$R" rev-parse HEAD)" "$EV" "" ) >"$EV/out" 2>&1; chk "L11 undeclared caller: rc 1" "$?" 1
chk "L11 row FAIL-runner-untrusted" "$(ld_row all)" FAIL-runner-untrusted
grep -q 'did not declare' "$EV/out" && ok "L11 the reason names the missing declaration" || bad "L11 the reason names the missing declaration"
# L12 (F4 RED) a safe_rm_rf refusal (HOME unset) is said, not swallowed
ld_mk l12; LD_NOHOME=1 ld_run; grep -q 'safe_rm_rf could not remove the scratch directory' "$EV/out" && ok "L12 the refusal is logged" || bad "L12 the refusal is logged"
# L13 (F6 RM3) the base export-ignores the check script: FAIL-script-missing, the candidate copy is never run
ld_mk l13; printf 'scripts/badges/** export-ignore\n' >"$R/.gitattributes"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m ign ); BASEC="$(git -C "$R" rev-parse HEAD)"
: >"$R/STALE"; printf '#!/usr/bin/env bash\nexit 0\n' >"$R/scripts/badges/compute_badges.sh"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m stale-and-weak ); ld_run
chk "L13 base export-ignores the check (the candidate copy would pass): rc 1" "$LRC" 1; chk "L13 the base copy is staged from git objects (no attribute processing), judges it, the candidate copy is never run: FAIL-check-changed" "$(ld_row badges)" FAIL-check-changed
# L14 (F6 RM1) git archive fails: the base cannot be extracted, FAIL-trusted-base-unreadable
ld_mk l14; LD_GITFN=rg_noarchive ld_run; chk "L14 archive fails: rc 1" "$LRC" 1; chk "L14 row FAIL-trusted-base-unreadable" "$(ld_row all)" FAIL-trusted-base-unreadable
# L15 (F6 RM2) tar fails (a tar double that drains stdin and exits 1)
mkdir -p "$W/tarbin"; printf '#!/bin/sh\ncat >/dev/null\nexit 1\n' >"$W/tarbin/tar"; chmod +x "$W/tarbin/tar"
ld_mk l15; LD_PATH="$W/tarbin" ld_run; chk "L15 tar fails: rc 1" "$LRC" 1; chk "L15 row FAIL-trusted-base-unreadable" "$(ld_row all)" FAIL-trusted-base-unreadable
# L16 (F1) pr_landing_check: --base and --head with no common history are refused (a PR head cannot supply its own "main")
ld_mk l16; ( cd "$R" && git switch -q --orphan other && printf x >f && "${G[@]}" add f && "${G[@]}" commit -q -m orphan )
out="$(bash "${PRLC:-$ROOT/scripts/release/pr_landing_check.sh}" --repo "$R" --base "$BASEC" --head other --evidence-dir "$W/ev_l16" 2>&1)"; chk "L16 unrelated base and head: exit 1" "$?" 1
printf '%s\n' "$out" | grep -q 'share no history' && ok "L16 the reason is named" || bad "L16 the reason is named"


# --- round 3 (r1b R1B-1/3/5/6, r2b N1/N2/N9): the verdict comes from the BASE's code; a candidate cannot weaken the judge
WEAK_TRIPWIRE='ldc_runner_trusted() { return 0; }; DRIFT_CHECKS=()'   # what a hostile candidate appends to the library: the in-band check says "trusted", the list is empty
# L17 (N1 RED, the capability) the candidate edits ONLY the library (tripwire off, list emptied) and is stale: the base's judge still FAILs it
ld_mk l17; ld_tree "$W/l17base"; ld_commit_runner "$W/l17base"
ld_tree "$W/l17weak"; echo "$WEAK_TRIPWIRE" >>"$W/l17weak/scripts/release/lib/landing_drift_checks.sh"
cp "$W/l17weak/scripts/release/lib/landing_drift_checks.sh" "$R/scripts/release/lib/landing_drift_checks.sh"; : >"$R/STALE"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m weaklib-stale )
LD_LIB="$W/l17weak/scripts/release/lib/landing_drift_checks.sh" ld_run
chk "L17 library-only edit with the tripwire disabled, stale candidate: still rc 1" "$LRC" 1; chk "L17 the base's check list judged it: badges row FAIL" "$(ld_row badges)" FAIL
# L18 (R1B-1 RED) the candidate edits ONLY scripts/lib/safe_rm.sh (a line that overwrites the runner's verdict variable) AND disables the tripwire: still FAIL
ld_mk l18; ld_tree "$W/l18base"; ld_commit_runner "$W/l18base"
ld_tree "$W/l18weak"; echo "$WEAK_TRIPWIRE" >>"$W/l18weak/scripts/release/lib/landing_drift_checks.sh"; echo 'bad=0' >>"$W/l18weak/scripts/lib/safe_rm.sh"
echo 'DRIFT_CHECKS=()' >>"$W/l18weak/scripts/lib/safe_rm.sh"
cp "$W/l18weak/scripts/release/lib/landing_drift_checks.sh" "$R/scripts/release/lib/"; cp "$W/l18weak/scripts/lib/safe_rm.sh" "$R/scripts/lib/"; : >"$R/STALE"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m weak-saferm-stale )
LD_LIB="$W/l18weak/scripts/release/lib/landing_drift_checks.sh" ld_run
chk "L18 edited safe_rm.sh (verdict variable, check list) and tripwire off, stale candidate: still rc 1" "$LRC" 1; chk "L18 badges row FAIL" "$(ld_row badges)" FAIL
# L19 (R1B-1) the tripwire itself covers safe_rm.sh and protected_paths.list: an edit of either alone is FAIL-runner-untrusted
for f in scripts/lib/safe_rm.sh scripts/lib/protected_paths.list; do
  ld_mk "l19_${f##*/}"; ld_tree "$W/l19base_${f##*/}"; ld_commit_runner "$W/l19base_${f##*/}"; ld_tree "$W/l19w"; echo '# x' >>"$W/l19w/$f"
  cp "$W/l19w/$f" "$R/$f"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m edit )
  LD_LIB="$W/l19w/scripts/release/lib/landing_drift_checks.sh" ld_run
  chk "L19 edited $f: rc 1" "$LRC" 1; chk "L19 edited $f: row FAIL-runner-untrusted" "$(ld_row all)" FAIL-runner-untrusted
done
# L29 (M02) the base cannot say whether it holds a trusted file (ls-tree fails): refused, never "the file is new"
ld_mk l29; LD_GITFN=rg_nolstree ld_run; chk "L29 ls-tree of the base fails: rc 1" "$LRC" 1; chk "L29 row FAIL-runner-untrusted" "$(ld_row all)" FAIL-runner-untrusted
# L20 (N2 RV2 / M02) the running caller cannot be read although the base holds it: refused, never counted as trusted
ld_mk l20; ld_tree "$W/l20base"; mkdir -p "$W/l20base/scripts/release"; cp "$ROOT/scripts/release/pr_landing_check.sh" "$W/l20base/scripts/release/"; ld_commit_runner "$W/l20base"
LD_CALLER="$W/does-not-exist.sh" ld_run
chk "L20 unreadable running caller: rc 1" "$LRC" 1; chk "L20 row FAIL-runner-untrusted" "$(ld_row all)" FAIL-runner-untrusted
grep -q 'cannot read the running' "$EV/out" && ok "L20 the reason says the running file could not be read" || bad "L20 the reason says the running file could not be read"
# L21 (N9) an empty check list is never a pass
ld_mk l21; ld_tree "$W/l21"; awk '/^DRIFT_CHECKS=\(/ {print; skip=1; next} skip && /^\)/ {skip=0} !skip {print}' "$LTREE/scripts/release/lib/landing_drift_checks.sh" >"$W/l21/scripts/release/lib/landing_drift_checks.sh"
ld_commit_runner "$W/l21"; LD_LIB="$W/l21/scripts/release/lib/landing_drift_checks.sh" ld_run
chk "L21 empty check list: rc 1" "$LRC" 1; chk "L21 row FAIL-no-checks" "$(ld_row all)" FAIL-no-checks
# L22 (R1B-1 class instrument) every file the runner SOURCES is in LDC_TRUSTED_FILES; the extractor is control-needled
SRC_PY='import re,sys
pat=re.compile(r"(?m)(?:^|[;&|(]|\bthen\b|\bdo\b|!)\s*(?:\.|source)\s+(\"[^\"\n]*\"|[^\s;&|)]+)")
for f in sys.argv[1:]:
    for m in pat.finditer(open(f, errors="replace").read()):
        t=m.group(1).strip("\"")
        if t.startswith("#"): continue
        print(f.rsplit("/",1)[-1] + "\t" + (t.rsplit("/",1)[-1] if re.search(r"[A-Za-z0-9_]\.(sh|list)$", t) else "DYNAMIC:" + t))'
srcs() { python3 -I -c "$SRC_PY" "$@"; }
RF=("$LTREE/scripts/release/pr_landing_check.sh" "$LTREE/scripts/release/land_vehicle.sh" "$LTREE/scripts/release/lib/landing_drift_checks.sh" "$LTREE/scripts/release/lib/ldc_judge.sh")
SRCOUT="$(srcs "${RF[@]}")"
printf '%s\n' "$SRCOUT" | grep -q $'^pr_landing_check.sh\tlanding_drift_checks.sh$' && ok "L22 control needle: the extractor finds the library sourced by pr_landing_check.sh" || bad "L22 control needle: the extractor finds the library sourced by pr_landing_check.sh"
printf '%s\n' "$SRCOUT" | grep -q 'zz_not_sourced' && bad "L22 negative needle: a fabricated name is not found" || ok "L22 negative needle: a fabricated name is not found"
printf '%s\n' '. "$HERE/lib/evil_zz.sh"' >"$W/synth_src.sh"; srcs "$W/synth_src.sh" | grep -q $'\tevil_zz.sh$' && ok "L22 golden-bad: a newly sourced file is seen by the extractor" || bad "L22 golden-bad: a newly sourced file is seen by the extractor"
TRUSTED_BN="$(bash -c '. "$1"; for f in "${LDC_TRUSTED_FILES[@]}"; do basename "$f"; done' _ "$LIB")"
while IFS=$'\t' read -r from what; do
  [ -n "$what" ] || continue
  case "$what" in
    DYNAMIC:*) case "$from:$what" in
        landing_drift_checks.sh:'DYNAMIC:$lib'|land_vehicle.sh:'DYNAMIC:$_lv_lib'|land_vehicle.sh:'DYNAMIC:$_lv_rc'|pr_landing_check.sh:'DYNAMIC:$SAFE_RM') ok "L22 dynamic source in $from ($what) is one of the known trusted-copy loads" ;;
        *) bad "L22 unknown dynamic source in $from: $what" ;; esac ;;
    *) printf '%s\n' "$TRUSTED_BN" | grep -qx "$what" && ok "L22 $from sources $what: it is in LDC_TRUSTED_FILES" || bad "L22 $from sources $what: NOT in LDC_TRUSTED_FILES" ;;
  esac
done <<<"$SRCOUT"
# L23 (R1B-5) the declared caller path of each shipped caller exists in this repository (a wrong declaration would leave the caller leg of the tripwire "new" and uncompared)
for c in pr_landing_check land_vehicle; do
  decl="$(grep -o 'LDC_CALLER_PATH=[^ ]*' "$LTREE/scripts/release/$c.sh" | head -n 1 | cut -d= -f2)"
  [ "$decl" = "scripts/release/$c.sh" ] && [ -f "$LTREE/$decl" ] && ok "L23 $c declares its own repository path ($decl)" || bad "L23 $c declares its own repository path (got '$decl')"
done
grep -q 'LDC_CALLER_PATH=scripts/release/zz_none.sh' "$LTREE/scripts/release/pr_landing_check.sh" && bad "L23 negative needle" || ok "L23 negative needle: no fabricated declaration"
# L24 (R1B-5 behavioural) the REAL pr_landing_check.sh of a head that edited the caller is refused; the base's own copy passes (control)
ld_mk l24; ld_tree "$W/l24base"; mkdir -p "$W/l24base/scripts/release"; cp "$LTREE/scripts/release/pr_landing_check.sh" "$W/l24base/scripts/release/"; ld_commit_runner "$W/l24base"
git -C "$R" branch -q basebr "$BASEC"; echo '# edited caller' >>"$R/scripts/release/pr_landing_check.sh"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m editcaller ); HEADC="$(git -C "$R" rev-parse HEAD)"
mkdir -p "$W/l24head"; git -C "$R" archive "$HEADC" scripts | tar -x -C "$W/l24head"
out="$(bash "$W/l24head/scripts/release/pr_landing_check.sh" --repo "$R" --base "$BASEC" --head "$HEADC" --evidence-dir "$W/ev_l24" 2>&1)"; rc24=$?
chk "L24 the head's own edited pr_landing_check.sh is refused: exit 1" "$rc24" 1
chk "L24 row FAIL-runner-untrusted" "$(awk -F '\t' '$1=="all" {print $5}' "$W/ev_l24/drift_checks.tsv" 2>/dev/null)" FAIL-runner-untrusted
mkdir -p "$W/l24base_t"; git -C "$R" archive "$BASEC" scripts | tar -x -C "$W/l24base_t"
out="$(bash "$W/l24base_t/scripts/release/pr_landing_check.sh" --repo "$R" --base "$BASEC" --head "$HEADC" --evidence-dir "$W/ev_l24b" 2>&1)"; rc24=$?
chk "L24 control: started from the base's copy the same head passes: exit 0" "$rc24" 0
# L25-L28 (R1B-3) a check changed together with the data it judges: base copy FAIL + candidate copy PASS
ld_mk l25; printf '#!/usr/bin/env bash\nroot=""; while [ $# -gt 0 ]; do case "$1" in --root) root=$2; shift 2 ;; *) shift ;; esac; done\n[ "$(cat "$root/VERSION")" = 1 ]\n' >"$R/scripts/badges/compute_badges.sh"
echo 1 >"$R/VERSION"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m v1 ); ld_tree "$W/l25"; ld_commit_runner "$W/l25"
printf '#!/usr/bin/env bash\nroot=""; while [ $# -gt 0 ]; do case "$1" in --root) root=$2; shift 2 ;; *) shift ;; esac; done\n[ "$(cat "$root/VERSION")" = 2 ]\n' >"$R/scripts/badges/compute_badges.sh"
echo 2 >"$R/VERSION"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m v2 )
LD_LIB="$W/l25/scripts/release/lib/landing_drift_checks.sh" ld_run
chk "L25 check changed together with its data, not accepted: rc 1" "$LRC" 1; chk "L25 row FAIL-check-changed" "$(ld_row badges)" FAIL-check-changed
grep -q -- '--accept-check-change' "$EV/out" && ok "L25 the refusal names the way to accept a reviewed change" || bad "L25 the refusal names the way to accept a reviewed change"
LD_ACCEPT=badges LD_LIB="$W/l25/scripts/release/lib/landing_drift_checks.sh" ld_run
chk "L26 the reviewed change accepted by name: rc 0" "$LRC" 0; chk "L26 row PASS-candidate-check" "$(ld_row badges)" PASS-candidate-check
LD_ACCEPT=gate-env-allowlist LD_LIB="$W/l25/scripts/release/lib/landing_drift_checks.sh" ld_run
chk "L27 acceptance of ANOTHER check does not accept this one: rc 1" "$LRC" 1; chk "L27 row FAIL-check-changed" "$(ld_row badges)" FAIL-check-changed
echo 3 >"$R/VERSION"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m v3 )
LD_ACCEPT=badges LD_LIB="$W/l25/scripts/release/lib/landing_drift_checks.sh" ld_run
chk "L28 the candidate copy fails as well: acceptance never turns it into a pass: rc 1" "$LRC" 1; chk "L28 row FAIL-candidate-check" "$(ld_row badges)" FAIL-candidate-check

# ======================================================================= CON-516 / CON-517
TAG=fixture-v9.1
mkdir -p "$W/bin"
cat >"$W/bin/gh" <<'SH'
#!/bin/sh
case "$1 $2" in
  "auth status") exit 1 ;;
esac
exit 1
SH
chmod +x "$W/bin/gh"
# mk <name>: bare remotes F (fetch side), P (push side), and a work repo whose HEAD is the release commit; r1 has
# DIFFERENT fetch and push URLs, r2 is an ordinary remote.
mk() {
  D="$W/$1"; mkdir -p "$D"
  for b in F P P2 r2; do "${G[@]}" init -q --bare "$D/$b.git"; done
  "${G[@]}" init -q "$D/w"; git -C "$D/w" config user.email t@t; git -C "$D/w" config user.name t
  ( cd "$D/w" && printf '# Changelog\n\n## Unreleased — base\n' >CHANGELOG.md && "${G[@]}" add CHANGELOG.md && "${G[@]}" commit -q -m base \
    && "${G[@]}" remote add r1 "$D/F.git" && "${G[@]}" remote add r2 "$D/r2.git" \
    && for b in F P P2; do "${G[@]}" push -q "$D/$b.git" HEAD:refs/heads/main; done && "${G[@]}" push -q r2 HEAD:refs/heads/main \
    && printf '# Changelog\n\n## %s — 2026-01-01 — PROVISIONAL pre-release\nNOTES-BODY\n\n## Unreleased — base\n' "$TAG" >CHANGELOG.md \
    && "${G[@]}" commit -q -am release )
  REL="$(git -C "$D/w" rev-parse HEAD)"; BASE="$(git -C "$D/w" rev-parse HEAD~1)"
}
reject_main() { printf '#!/bin/sh\n[ "$1" = refs/heads/main ] && { echo rejected >&2; exit 1; }\nexit 0\n' >"$1/hooks/update"; chmod +x "$1/hooks/update"; }
run() { OUT="$(cd "$D/w" && GIT_SSH_COMMAND="${SSHCMD:-false}" PATH="$W/bin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check "$@" 2>&1)"; RC=$?; }
rmain() { git --git-dir="$D/$1.git" rev-parse -q --verify refs/heads/main 2>/dev/null || echo -; }
rtag()  { git --git-dir="$D/$1.git" rev-parse -q --verify "refs/tags/$TAG^{commit}" 2>/dev/null || echo -; }
lastw() { printf '%s\n' "$OUT" | tail -n 1 | cut -d' ' -f1-2; }

# P1 control: r1 fetch and push URL are the same repository: normal happy path
mk p1; git -C "$D/w" remote set-url --push r1 "$D/F.git"; run
chk "P1 control exit 0" "$RC" 0; chk "P1 r1 tag" "$(rtag F)" "$REL"
# P2 (CON-516 RED) fetch URL F already shows main and the tag; the PUSH URL P refuses main. The read-back must look at P.
mk p2; ( cd "$D/w" && "${G[@]}" tag -a "$TAG" -m t "$REL" && "${G[@]}" push -q "$D/F.git" "$REL:refs/heads/main" "refs/tags/$TAG" ); reject_main "$D/P.git"
git -C "$D/w" remote set-url --push r1 "$D/P.git"; run
chk "P2 push URL refused main, fetch URL looks done: exit 1" "$RC" 1; chk "P2 RESULT FAIL" "$(lastw)" "RESULT: FAIL"
printf '%s\n' "$OUT" | grep -q 'PUSH r1 already OK' && bad "P2 r1 must not be reported already OK from the fetch URL" || ok "P2 r1 not reported already OK from the fetch URL"
chk "P2 push repository P has no tag" "$(rtag P)" -
# P3 (CON-516 RED) the fetch side is a lagging mirror (no main update, no tag); the push URL accepts: read-back must PASS on P
mk p3; git -C "$D/w" remote set-url --push r1 "$D/P.git"; run
chk "P3 push URL accepted, fetch URL lagging: exit 0" "$RC" 0; chk "P3 P has the tag" "$(rtag P)" "$REL"
chk "P3 fetch repository untouched" "$(rtag F)" -
# P4 (CON-516 RED) two push URLs, one refuses main: the read-back must cover EVERY push URL
mk p4; reject_main "$D/P2.git"; git -C "$D/w" remote set-url r1 "$D/P.git"; git -C "$D/w" remote set-url --push r1 "$D/P.git"; git -C "$D/w" remote set-url --add --push r1 "$D/P2.git"; run
chk "P4 one of two push URLs refused: exit 1" "$RC" 1; chk "P4 second push repository has no tag" "$(rtag P2)" -
# P5 (CON-516 F2 RED) the PUSH url's main diverged while the fetch url is clean: the preflight refuses before any write,
# in the real run AND in the dry run
mk p5; ( cd "$D/w" && git switch -q --detach HEAD~1 && printf x >other && "${G[@]}" add other && "${G[@]}" commit -q -m diverge && "${G[@]}" push -q "$D/P.git" HEAD:refs/heads/main && git switch -q --detach "$REL" )
git -C "$D/w" remote set-url --push r1 "$D/P.git"; run --dry-run
chk "P5 dry run, push-side main diverged: exit 1" "$RC" 1
run; chk "P5 real run, push-side main diverged: exit 1" "$RC" 1; chk "P5 nothing pushed to r2" "$(rtag r2)" -
printf '%s\n' "$OUT" | grep -q 'PUSH r1 atomic ok' && bad "P5 no push attempted" || ok "P5 no push attempted"
# P6 (CON-516 F2 RED) the PUSH url already holds a DIFFERENT tag object of the same name: refused before any write
mk p6; ( cd "$D/w" && "${G[@]}" tag -a "$TAG" -m t "$REL" ); git -C "$D/w" remote set-url --push r1 "$D/P.git"
( cd "$D/w" && "${G[@]}" push -q "$D/P.git" "$REL:refs/heads/main" && "${G[@]}" tag -a other-t -m other "$REL" && "${G[@]}" push -q "$D/P.git" "refs/tags/other-t:refs/tags/$TAG" )
run --dry-run; chk "P6 dry run, push-side tag differs: exit 1" "$RC" 1
run; chk "P6 real run, push-side tag differs: exit 1" "$RC" 1; chk "P6 nothing pushed to r2" "$(rtag r2)" -
# P5b / P6b (CON-446 round 3, N6: RV7, RV8c) TWO push urls of r1, only the SECOND is bad: the preflight reads EVERY push url
mk p5b; ( cd "$D/w" && git switch -q --detach HEAD~1 && printf x >other && "${G[@]}" add other && "${G[@]}" commit -q -m diverge && "${G[@]}" push -q "$D/P2.git" HEAD:refs/heads/main && git switch -q --detach "$REL" )
git -C "$D/w" remote set-url --push r1 "$D/P.git"; git -C "$D/w" remote set-url --add --push r1 "$D/P2.git"
run --dry-run; chk "P5b dry run, second push url diverged: exit 1" "$RC" 1
run; chk "P5b real run, second push url diverged: exit 1" "$RC" 1
chk "P5b no tag on the first push repository" "$(rtag P)" -; chk "P5b no tag on the second" "$(rtag P2)" -; chk "P5b no tag on r2" "$(rtag r2)" -
mk p6b; ( cd "$D/w" && "${G[@]}" tag -a "$TAG" -m t "$REL" ); git -C "$D/w" remote set-url --push r1 "$D/P.git"; git -C "$D/w" remote set-url --add --push r1 "$D/P2.git"
( cd "$D/w" && "${G[@]}" push -q "$D/P2.git" "$REL:refs/heads/main" && "${G[@]}" tag -a other-t -m other "$REL" && "${G[@]}" push -q "$D/P2.git" "refs/tags/other-t:refs/tags/$TAG" )
run --dry-run; chk "P6b dry run, second push url holds another tag object: exit 1" "$RC" 1
run; chk "P6b real run, second push url holds another tag object: exit 1" "$RC" 1
chk "P6b no tag on the first push repository" "$(rtag P)" -; chk "P6b no tag on r2" "$(rtag r2)" -
# P7 (F6 RM7) a second push url that cannot be read: the remote is NOT ok (never judged by the reachable url only)
mk p7; git -C "$D/w" remote set-url --push r1 "$D/P.git"; git -C "$D/w" remote set-url --add --push r1 "$D/does-not-exist.git"; run
chk "P7 one push url unreadable: exit 1" "$RC" 1
# CON-446 round 3 (N4, RV12): the real run aborts BEFORE ANY WRITE: no tag on the readable push repository, none on r2
chk "P7 no tag on the readable push repository" "$(rtag P)" -; chk "P7 no tag on r2" "$(rtag r2)" -; chk "P7 main of r2 unchanged" "$(rmain r2)" "$BASE"
printf '%s\n' "$OUT" | grep -q '^ABORT push URL 2 of r1 could not be read' && ok "P7 the pre-write abort line names push URL 2" || bad "P7 the pre-write abort line names push URL 2"
# P10 (N5 / mutant N5) the push URL answers the ancestry fetch but its tag read then fails: the real run aborts before any write
# (a failed read is never "no tag here"); the ssh double lets the first call per repository through and fails the later ones
mk p10; mkdir -p "$D/gh/acc"; ln -s "$D/P.git" "$D/gh/acc/one.git"
git -C "$D/w" config remote.r1.pushurl 'git@github.com:acc/one.git'
printf '#!/bin/sh\nfor a; do last=$a; done\ncase "$last" in *one.git*) n=$(cat %s/cnt 2>/dev/null || echo 0); n=$((n+1)); echo $n >%s/cnt; [ "$n" -le 1 ] || exit 1 ;; esac\ncd %s && exec sh -c "$last"\n' "$D" "$D" "$D/gh" >"$W/bin/fakessh"; chmod +x "$W/bin/fakessh"
SSHCMD="$W/bin/fakessh" run
chk "P10 tag read of a push URL fails: exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q 'could not be read for its tag' && ok "P10 the abort names the tag read" || bad "P10 the abort names the tag read"
chk "P10 no tag on the push repository" "$(rtag P)" "-"; chk "P10 no tag on r2" "$(rtag r2)" "-"
# P9 (F2) a dry run with an unreadable push url is a gap (exit 5), never OK; the real run aborts (P7)
mk p9; git -C "$D/w" remote set-url --push r1 "$D/does-not-exist.git"; run --dry-run
chk "P9 dry run, push url unreadable: exit 5" "$RC" 5
printf '%s\n' "$OUT" | grep -q 'WOULD-GAP PUSH-URL-UNREADABLE' && ok "P9 a would-gap line names it" || bad "P9 a would-gap line names it"
# P7b (F6 RM7, remote_state itself) the preflight passes, then the second push url disappears while the first push runs (a
# post-receive hook of the first repository renames the second away): the read-back must not judge by the first url alone
mk p7b; printf '#!/bin/sh\nmv "%s" "%s"\n' "$D/P2.git" "$D/P2.gone" >"$D/P.git/hooks/post-receive"; chmod +x "$D/P.git/hooks/post-receive"
git -C "$D/w" remote set-url --push r1 "$D/P.git"; git -C "$D/w" remote set-url --add --push r1 "$D/P2.git"; run
chk "P7b second push url vanished during the push: exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q 'VERIFY r1 MISMATCH' && ok "P7b r1 reads as MISMATCH" || bad "P7b r1 reads as MISMATCH"
# P8 (F6 RM17) tag-only split: both push urls show main == release, only one has the tag (the other refuses tags)
mk p8; ( cd "$D/w" && "${G[@]}" push -q "$D/P2.git" "$REL:refs/heads/main" ); printf '#!/bin/sh\ncase "$1" in refs/tags/*) echo no >&2; exit 1;; esac\nexit 0\n' >"$D/P2.git/hooks/update"; chmod +x "$D/P2.git/hooks/update"
git -C "$D/w" remote set-url --push r1 "$D/P.git"; git -C "$D/w" remote set-url --add --push r1 "$D/P2.git"; run
chk "P8 tag-only split: exit 1" "$RC" 1
printf '%s\n' "$OUT" | grep -q 'MISMATCH.*SPLIT' && ok "P8 reads as SPLIT" || bad "P8 reads as SPLIT"

# D1 (CON-517 RED) two remotes on github.com URLs and gh not authenticated: the repository-id de-duplication is
# UNCONFIRMED, so the dry run must not say OK (exit 5 GAPS, a gap line names it)
# (round 3, M18: the push side is READABLE through the ssh double, so exit 5 comes from the id check alone)
ghmap() { mkdir -p "$D/gh/acc"; ln -sfn "$D/P.git" "$D/gh/acc/one.git"; ln -sfn "$D/P2.git" "$D/gh/acc/two.git"
  printf '#!/bin/sh\nfor a; do last=$a; done\ncd %s && exec sh -c "$last"\n' "$D/gh" >"$W/bin/fakessh"; chmod +x "$W/bin/fakessh"; }
mk d1; ghmap; git -C "$D/w" config remote.r1.pushurl 'git@github.com:acc/one.git'; git -C "$D/w" config remote.r2.pushurl 'git@github.com:acc/two.git'
SSHCMD="$W/bin/fakessh" run --dry-run
chk "D1 dry run with unconfirmed id de-duplication: exit 5" "$RC" 5; chk "D1 RESULT GAPS dry-run" "$(lastw)" "RESULT: GAPS"
printf '%s\n' "$OUT" | grep -q 'WOULD-GAP .*ID-DEDUP-UNCONFIRMED' && ok "D1 a would-gap line names the unconfirmed check" || bad "D1 a would-gap line names the unconfirmed check"
printf '%s\n' "$OUT" | grep -q 'PUSH-URL-UNREADABLE' && bad "D1 the push side is readable (the id check alone makes the gap)" || ok "D1 the push side is readable (the id check alone makes the gap)"
# D2 control: no github.com URL at all: the dry run stays OK (the check does not apply)
mk d2; git -C "$D/w" remote set-url --push r1 "$D/P.git"; run --dry-run
chk "D2 control: local remotes dry run exit 0" "$RC" 0; chk "D2 RESULT OK" "$(lastw)" "RESULT: OK"
# D3 control: the dry run still aborts on two remotes naming one repository, before any OK
mk d3; git -C "$D/w" remote set-url r2 "$D/F.git"; git -C "$D/w" remote set-url --push r2 "$D/F.git"; run --dry-run
chk "D3 duplicate repository: exit 1" "$RC" 1
# D4 control: github spec with gh unauthenticated stays a gap (exit 5)
mk d4; git -C "$D/w" remote set-url --push r1 "$D/P.git"; run --release github:r1:acc/one --dry-run
chk "D4 gh unauthenticated release leg: exit 5" "$RC" 5

# D5 (CON-517 F3 RED) the REAL run with an unconfirmed id de-duplication ends GAPS (exit 5), never RESULT: OK. The push urls
# are github.com ssh urls whose transport is a local ssh double (a script that runs the requested git-upload-pack or
# git-receive-pack against local bare repositories under a directory): a real git transport, no network. gh is the unit-class
# double (unauthenticated), so the repository-id check cannot be completed.
mk d5; mkdir -p "$D/gh/acc"; ln -s "$D/P.git" "$D/gh/acc/one.git"; ln -s "$D/P2.git" "$D/gh/acc/two.git"
git -C "$D/w" config remote.r1.pushurl 'git@github.com:acc/one.git'; git -C "$D/w" config remote.r2.pushurl 'git@github.com:acc/two.git'
printf '#!/bin/sh\nfor a; do last=$a; done\ncd %s && exec sh -c "$last"\n' "$D/gh" >"$W/bin/fakessh"; chmod +x "$W/bin/fakessh"
SSHCMD="$W/bin/fakessh" run; chk "D5 real run, id check unconfirmed: exit 5" "$RC" 5; chk "D5 RESULT GAPS" "$(lastw)" "RESULT: GAPS"
printf '%s\n' "$OUT" | grep -q 'RESULT: OK' && bad "D5 never RESULT: OK" || ok "D5 never RESULT: OK"
chk "D5 the push really happened (tag on the github-url repository)" "$(rtag P)" "$REL"
echo "RESULT: pass=$pass fail=$fail"; [ "$fail" -eq 0 ]
