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
#   LDC_LIB=<path>  tests another copy of the drift library;  TAR_SCRIPT=<path> another copy of tag_and_release.sh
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
  printf 'strict() { [ ! -e "$1/STALE" ]; }\n' >"$R/scripts/lib/strict.sh"
  cat >"$R/scripts/badges/compute_badges.sh" <<'SH'
#!/usr/bin/env bash
root=""; while [ $# -gt 0 ]; do case "$1" in --root) root=$2; shift 2 ;; *) shift ;; esac; done
. "$(dirname "$0")/../lib/strict.sh"
strict "$root" || { echo "badge row is stale" >&2; exit 1; }
exit 0
SH
  printf '#!/usr/bin/env bash\nexit 0\n' >"$R/scripts/gates/cm_gate_env_reads_allowlisted.sh"
  ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m base ); BASEC="$(git -C "$R" rev-parse HEAD)"
}
rg() { git -C "$R" "$@"; }
rlog() { echo "$*"; }
ld_run() { # ld_run: sets LRC and EV; runs ldc_run on R from BASEC to HEAD in a subshell with the library under test
  EV="$W/ev_$$_$RANDOM"; mkdir -p "$EV"
  ( . "$LIB"; LDC_GIT=rg LDC_LOG=rlog LDC_REF=refs/heads/main; DRIFT_TIMEOUT=60
    [ -z "${LD_CHECKS:-}" ] || DRIFT_CHECKS=("$LD_CHECKS")
    ldc_run "$R" "$BASEC" "$(git -C "$R" rev-parse HEAD)" "$EV" ) >"$EV/out" 2>&1; LRC=$?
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
chk "L3 weakened check script in the candidate: still rc 1" "$LRC" 1; chk "L3 badges row FAIL" "$(ld_row badges)" FAIL
# L4 (CON-446 RED) the candidate weakens a LIBRARY the check sources (the script text is untouched)
ld_mk l4; : >"$R/STALE"; printf 'strict() { return 0; }\n' >"$R/scripts/lib/strict.sh"
( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m weaklib ); ld_run
chk "L4 weakened sourced library in the candidate: still rc 1" "$LRC" 1; chk "L4 badges row FAIL" "$(ld_row badges)" FAIL
# L5 the candidate deletes the check script: FAIL-script-missing as before
ld_mk l5; ( cd "$R" && "${G[@]}" rm -q scripts/badges/compute_badges.sh && "${G[@]}" commit -q -m del ); ld_run
chk "L5 deleted check script: rc 1" "$LRC" 1; chk "L5 row FAIL-script-missing" "$(ld_row badges)" FAIL-script-missing
# L6 a check that is NEW in the candidate (absent from the base) runs from the candidate and is not required of the base
ld_mk l6; printf '#!/usr/bin/env bash\nexit 0\n' >"$R/scripts/gates/newcheck.sh"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m newcheck )
LD_CHECKS='newcheck|scripts/gates/newcheck.sh|' ld_run; chk "L6 new check from the candidate: rc 0" "$LRC" 0; chk "L6 row PASS" "$(ld_row newcheck)" PASS
grep -q 'new check, not in the base' "$EV/out" 2>/dev/null && ok "L6 the log says the script came from the candidate" || bad "L6 the log says the script came from the candidate"
LD_CHECKS=""
# L7 the trusted scratch tree is removed and the clone stays clean
ld_mk l7; ld_run; chk "L7 clone stays clean" "$(git -C "$R" status --porcelain)" ""
chk "L7 no scratch tree left behind" "$(ls -d "${TMPDIR:-/tmp}"/ldc_trusted.* 2>/dev/null | wc -l | tr -d ' ')" 0
# L8 an unreadable base (not a commit) fails closed instead of running anything
ld_mk l8; BASEC=0000000000000000000000000000000000000000; ld_run
chk "L8 unreadable base: rc 1" "$LRC" 1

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
run() { OUT="$(cd "$D/w" && PATH="$W/bin:$PATH" bash "$S" --tag "$TAG" --sha "$REL" --remotes "r1 r2" --no-badge-check "$@" 2>&1)"; RC=$?; }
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
# (A different tag object or a moved main on the PUSH side is refused by git push itself - a non-fast-forward update -
# so the run still fails; the preflight reads the fetch URL only, which a dry run needs to stay offline.)

# D1 (CON-517 RED) two remotes on github.com URLs and gh not authenticated: the repository-id de-duplication is
# UNCONFIRMED, so the dry run must not say OK (exit 5 GAPS, a gap line names it)
mk d1; git -C "$D/w" config remote.r1.pushurl 'git@github.com:acc/one.git'; git -C "$D/w" config remote.r2.pushurl 'git@github.com:acc/two.git'
run --dry-run
chk "D1 dry run with unconfirmed id de-duplication: exit 5" "$RC" 5; chk "D1 RESULT GAPS dry-run" "$(lastw)" "RESULT: GAPS"
printf '%s\n' "$OUT" | grep -q 'WOULD-GAP .*ID-DEDUP-UNCONFIRMED' && ok "D1 a would-gap line names the unconfirmed check" || bad "D1 a would-gap line names the unconfirmed check"
# D2 control: no github.com URL at all: the dry run stays OK (the check does not apply)
mk d2; git -C "$D/w" remote set-url --push r1 "$D/P.git"; run --dry-run
chk "D2 control: local remotes dry run exit 0" "$RC" 0; chk "D2 RESULT OK" "$(lastw)" "RESULT: OK"
# D3 control: the dry run still aborts on two remotes naming one repository, before any OK
mk d3; git -C "$D/w" remote set-url r2 "$D/F.git"; git -C "$D/w" remote set-url --push r2 "$D/F.git"; run --dry-run
chk "D3 duplicate repository: exit 1" "$RC" 1
# D4 control: github spec with gh unauthenticated stays a gap (exit 5)
mk d4; git -C "$D/w" remote set-url --push r1 "$D/P.git"; run --release github:r1:acc/one --dry-run
chk "D4 gh unauthenticated release leg: exit 5" "$RC" 5

echo "RESULT: pass=$pass fail=$fail"; [ "$fail" -eq 0 ]
