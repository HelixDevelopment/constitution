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
rg_noarchive() { if [ "${1:-}" = archive ]; then tar -c -T /dev/null; return 1; fi; git -C "$R" "$@"; }   # a git double whose `archive` fails (CON-446 F6, RM1)
ld_run() { # ld_run: sets LRC and EV; runs ldc_run on R from BASEC to HEAD in a subshell with the library under test
  # a private TMPDIR per case (CON-446 F5): the scratch-tree check counts only this case's directories
  EV="$W/ev_$$_$RANDOM"; mkdir -p "$EV/tmp"
  ( . "$LIB"; LDC_GIT="${LD_GITFN:-rg}" LDC_LOG=rlog LDC_REF=refs/heads/main; DRIFT_TIMEOUT=60
    LDC_CALLER_FILE="${LD_CALLER:-$ROOT/scripts/release/pr_landing_check.sh}" LDC_CALLER_PATH=scripts/release/pr_landing_check.sh
    export TMPDIR="$EV/tmp"; [ -z "${LD_PATH:-}" ] || export PATH="$LD_PATH:$PATH"; [ -z "${LD_NOHOME:-}" ] || unset HOME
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
chk "L7 no scratch tree left behind" "$(ls -d "$EV"/tmp/ldc_trusted.* 2>/dev/null | wc -l | tr -d ' ')" 0
# L8 an unreadable base (not a commit) fails closed instead of running anything
ld_mk l8; BASEC=0000000000000000000000000000000000000000; ld_run
chk "L8 unreadable base: rc 1" "$LRC" 1

# --- round 2 (review r1a F1, F4, F5, F6)
# L9 (F1 RED) the RUNNING library is a weakened copy of the base's: refused, whatever it would have judged
ld_mk l9; mkdir -p "$R/scripts/release/lib"; cp "$LIB" "$R/scripts/release/lib/landing_drift_checks.sh"
( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m addlib ); BASEC="$(git -C "$R" rev-parse HEAD)"
ld_run; chk "L9 running library equals the base copy: rc 0" "$LRC" 0   # control: the needle can pass
LIB_SAVE="$LIB"; sed 's/^DRIFT_TIMEOUT=900$/DRIFT_TIMEOUT=900 # weakened/' "$LIB" >"$W/weak_lib.sh"; LIB="$W/weak_lib.sh"
ld_run; chk "L9 weakened running library: rc 1" "$LRC" 1; chk "L9 row FAIL-runner-untrusted" "$(ld_row all)" FAIL-runner-untrusted
LIB="$LIB_SAVE"
# L10 (F1 RED) the CALLING script is a weakened copy of the base's
ld_mk l10; mkdir -p "$R/scripts/release"; cp "$ROOT/scripts/release/pr_landing_check.sh" "$R/scripts/release/pr_landing_check.sh"
( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m addcaller ); BASEC="$(git -C "$R" rev-parse HEAD)"
ld_run; chk "L10 caller equals the base copy: rc 0" "$LRC" 0
{ cat "$ROOT/scripts/release/pr_landing_check.sh"; echo '# weakened'; } >"$W/weak_caller.sh"; LD_CALLER="$W/weak_caller.sh" ld_run
chk "L10 weakened calling script: rc 1" "$LRC" 1; chk "L10 row FAIL-runner-untrusted" "$(ld_row all)" FAIL-runner-untrusted
# L11 (F1) a caller that does not declare itself is refused (fail closed)
ld_mk l11; EV="$W/ev_l11"; mkdir -p "$EV"; ( . "$LIB"; LDC_GIT=rg LDC_LOG=rlog LDC_REF=refs/heads/main; unset LDC_CALLER_FILE LDC_CALLER_PATH
  ldc_run "$R" "$BASEC" "$(git -C "$R" rev-parse HEAD)" "$EV" ) >"$EV/out" 2>&1; chk "L11 undeclared caller: rc 1" "$?" 1
chk "L11 row FAIL-runner-untrusted" "$(ld_row all)" FAIL-runner-untrusted
grep -q 'did not declare' "$EV/out" && ok "L11 the reason names the missing declaration" || bad "L11 the reason names the missing declaration"
# L12 (F4 RED) a safe_rm_rf refusal (HOME unset) is said, not swallowed
ld_mk l12; LD_NOHOME=1 ld_run; grep -q 'safe_rm_rf refused to remove the scratch directory' "$EV/out" && ok "L12 the refusal is logged" || bad "L12 the refusal is logged"
# L13 (F6 RM3) the base export-ignores the check script: FAIL-script-missing, the candidate copy is never run
ld_mk l13; printf 'scripts/badges/** export-ignore\n' >"$R/.gitattributes"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m ign ); BASEC="$(git -C "$R" rev-parse HEAD)"
: >"$R/STALE"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m stale ); ld_run
chk "L13 base export-ignores the check: rc 1" "$LRC" 1; chk "L13 row FAIL-script-missing" "$(ld_row badges)" FAIL-script-missing
# L14 (F6 RM1) git archive fails: the base cannot be extracted, FAIL-trusted-base-unreadable
ld_mk l14; LD_GITFN=rg_noarchive ld_run; chk "L14 archive fails: rc 1" "$LRC" 1; chk "L14 row FAIL-trusted-base-unreadable" "$(ld_row all)" FAIL-trusted-base-unreadable
# L15 (F6 RM2) tar fails (a tar double that drains stdin and exits 1)
mkdir -p "$W/tarbin"; printf '#!/bin/sh\ncat >/dev/null\nexit 1\n' >"$W/tarbin/tar"; chmod +x "$W/tarbin/tar"
ld_mk l15; LD_PATH="$W/tarbin" ld_run; chk "L15 tar fails: rc 1" "$LRC" 1; chk "L15 row FAIL-trusted-base-unreadable" "$(ld_row all)" FAIL-trusted-base-unreadable
# L16 (F1) pr_landing_check: --base and --head with no common history are refused (a PR head cannot supply its own "main")
ld_mk l16; ( cd "$R" && git switch -q --orphan other && printf x >f && "${G[@]}" add f && "${G[@]}" commit -q -m orphan )
out="$(bash "${PRLC:-$ROOT/scripts/release/pr_landing_check.sh}" --repo "$R" --base "$BASEC" --head other --evidence-dir "$W/ev_l16" 2>&1)"; chk "L16 unrelated base and head: exit 1" "$?" 1
printf '%s\n' "$out" | grep -q 'share no history' && ok "L16 the reason is named" || bad "L16 the reason is named"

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
# P7 (F6 RM7) a second push url that cannot be read: the remote is NOT ok (never judged by the reachable url only)
mk p7; git -C "$D/w" remote set-url --push r1 "$D/P.git"; git -C "$D/w" remote set-url --add --push r1 "$D/does-not-exist.git"; run
chk "P7 one push url unreadable: exit 1" "$RC" 1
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
