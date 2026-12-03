#!/usr/bin/env bash
# mutants_setup_script.sh — §1.1 paired mutations for scripts/setup.sh.
# Each mutant changes ONE place of a copy of setup.sh and runs the matching tests of tests/install/test_setup_script.sh
# against it (SETUP_UNDER_TEST); the tests MUST FAIL (mutant killed). A control run on the unmutated copy MUST pass first.
# The copies live INSIDE this checkout as scripts/zz_*.sh (so the mode detection of t18 sees a constitution checkout, exactly like the
# real file) and are removed on exit. The real setup.sh is never touched.
# Usage: bash tests/install/mutants_setup_script.sh [M1 R3 O2 ...]   Exit 0 all killed · 1 a survivor · 2 environment/control problem
# The tests are gate-logic fixtures (§11.4.289): they prove the script decides correctly, not that codegraph/lumen work.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; repo="$(cd "$here/../.." && pwd)"
src="$repo/scripts/setup.sh"; [ -f "$src" ] || { echo "no $src" >&2; exit 2; }
out="$(mktemp -d "${TMPDIR:-/tmp}/setupmut.XXXXXX")" || exit 2
# shellcheck source=../../scripts/lib/safe_rm.sh
. "$repo/scripts/lib/safe_rm.sh"
trap 'rm -f -- "${repo:?}"/scripts/zz_mut_*.sh "${repo:?}/scripts/zz_control.sh"; SAFE_RM_ALLOWED_ROOTS="$(dirname "${out:?}")" safe_rm_rf "${out:?}"' EXIT
only=" $* "; onlyn=$#
runt() { (cd "$repo" && SETUP_UNDER_TEST="$1" SETUP_TESTS="$2" TMPDIR="$out" timeout 1500 bash tests/install/test_setup_script.sh >"$out/o.$3.txt" 2>&1); }
cp "$src" "$repo/scripts/zz_control.sh"
echo "# control: the unmutated copy must pass"
CTRL_TESTS="${CTRL_TESTS:-t01 t02 t04 t05 t06 t07 t08 t09 t10 t12 t13 t16 t18 t19 t20 t23 t25 t25b t26 t28 t29 t30 t31 t34 t36 t36b t37 t38 t39 t40 t41 t42 t43 t44 t45 t46 t47 t48 t49 t50 t51 t52 t53 t53b t54 t55 t56 t56b t56c t57 t58 t59 t60 t61 t62}"
if runt "$repo/scripts/zz_control.sh" "$CTRL_TESTS" ctrl; then echo "  ok   control"; else echo "  FAIL control (the mutants below mean nothing)"; tail -12 "$out/o.ctrl.txt"; exit 2; fi
killed=0; surv=0; n=0
mut() { # id name tests old new
  local id="$1" name="$2" tests="$3" old="$4" new="$5"; n=$((n+1))
  if [ "$onlyn" -gt 0 ]; then case "$only" in *" $id "*) ;; *) return 0 ;; esac; fi
  local f="$repo/scripts/zz_mut_$n.sh"
  OLD="$old" NEW="$new" python3 -I -c 'import os,sys
s=open(sys.argv[1]).read(); o=os.environ["OLD"]; c=s.count(o)
if c!=1: sys.exit("META: old text occurs %d times" % c)
open(sys.argv[2],"w").write(s.replace(o,os.environ["NEW"]))' "$src" "$f" || { echo "META: $id did not apply" >&2; exit 2; }
  if runt "$f" "$tests" "$n"; then echo "  SURVIVED $id $name"; surv=$((surv+1)); else echo "  killed   $id $name"; killed=$((killed+1)); fi
}
mut M1 "prepend drops the original content" "t06 t34" 'elif [ "$bom" = 1 ]; then tail -c +4 -- "$f"; else cat -- "$f"; fi; } >"$tmp"' 'else true; fi; } >"$tmp"'
mut M2 "existing inheritance not recognised (block added again)" "t02 t07" 'if hs_has_inherit "$f" "$name" "$HS_SUB_ABS"; then HS_CARRIER_RESULT="unchanged"' 'if false; then HS_CARRIER_RESULT="unchanged"'
mut M3 "entry sentinel check removed (truncation safety)" "t10 t18" '[ "${1:-}" = "$HS_SENTINEL" ] ||' 'true ||'
mut M4 "indexing runs even when verification failed" "t12" 'elif [ "$FAILS" -gt 0 ]; then hs_say "  skipped' 'elif false; then hs_say "  skipped'
mut M5 "dry-run writes files" "t13" '[ "$HS_DRY" = 1 ] && { HS_CARRIER_RESULT="would-change"; return 0; }' '[ "$HS_DRY" = 99 ] && { HS_CARRIER_RESULT="would-change"; return 0; }'
mut M6 "failed verification exits 0" "t12 t36" 'return 3; return 5; }' 'return 3; return 0; }'
mut M7 "non-git directory accepted silently" "t08" '      return 3
    fi
  fi' '      :
    fi
  fi'
mut R1 "symlink handling removed (writes over a symlinked carrier)" "t28" '  HS_CARRIER_NOTE=""
  if [ -L "$f" ]; then' '  HS_CARRIER_NOTE=""
  if false; then'
mut R3 "carrier inheritance verification always passes" "t36 t28" 'else chk bad "$name does not inherit $SUBREL/$name"; fi' 'else chk ok "$name"; fi'
mut R4 "installed-hooks --check-only verification always passes" "t36" '|| chk bad "installed hook files differ from the constitution'"'"'s sources (setup.sh --check-only)"' '|| chk ok "x"'
mut R5 "nested-submodule verification always passes" "t36" '|| chk bad "$miss mandatory nested submodule(s) not initialised"' '|| chk ok "x"'
mut R6 "a failing init of the declared constitution is ignored" "t36b" 'nothing else was changed"; return 1; fi ;;' 'nothing else was changed"; fi ;;'
mut R7 "update target ignores --ref" "t38" 'if [ -n "$REF" ]; then target="$(hs_resolve_ref "$REF" || true)"' 'if false; then target="$(hs_resolve_ref "$REF" || true)"'
mut R8 "drain of the piped remainder removed" "t37" '  timeout 2 cat >/dev/null 2>&1 || true' '  true'
mut O1 "update gets no explicit target (S1)" "t23" 'ucargs+=(--ref "$target")' ':'
mut O2 "constitution found by URL substring (S3)" "t25 t25b" 'hs_name_is_const "${p##*/}" || hs_name_is_const "$url" || continue' 'case "$p $url" in *onstitution*) ;; *) continue ;; esac'
mut O3 "URL credentials accepted (S4)" "t26" 'hs_url_has_userinfo "$u" && {' 'false && {'
mut O4 "files staged even with unrelated edits (S8)" "t30" 'if [ "$created" = 1 ] || { [ "$tracked" = 1 ] && [ "$dirty" = 0 ]; }; then' 'if true; then'
mut O5 "ambient HELIX_SETUP_MODE read again (S9)" "t31" 'case "${HELIX_SETUP_INTERNAL_MODE:-}" in' 'case "${HELIX_SETUP_INTERNAL_MODE:-${HELIX_SETUP_MODE:-}}" in'
mut O6 "BOM no longer kept first (S12)" "t34" "if [ \"\$bom\" = 1 ]; then printf '\\357\\273\\277'; fi" ':'
mut O7 "update result not verified against the target (S1)" "t23" 'elif hs_subgit 30 merge-base --is-ancestor "$target" HEAD >/dev/null 2>&1; then reached=1' 'elif true; then reached=1'
mut O8 "update.sh used without checking its flags (S2)" "t04 t24" 'if [ -z "$REF" ] && [ -f "$us" ] && hs_update_sh_capable "$us"; then' 'if [ -z "$REF" ] && [ -f "$us" ]; then'
# ── review round 3: one mutant per structural mechanism, plus the four survivors of round 2 ──
mut RV4 "a terminal on stdin is drained for 2 s (the pipe-only guard removed)" "t29" '  [ -p /dev/stdin ] || return 0' '  true'
mut RV6 "update_constitution.sh path loses --no-hook" "t48" 'local -a ucargs=(--project-root "$ROOT" --no-hook)' 'local -a ucargs=(--project-root "$ROOT")'
mut RV9 "http:// and git:// URLs accepted without the flag" "t50" 'case "$u" in http://*|git://*) [ "$INSECURE" = 1 ] ||' 'case "$u" in NO-SUCH-SCHEME://*) [ "$INSECURE" = 1 ] ||'
mut RV10 "a checked-out foreign submodule named constitution is taken over" "t49" 'if [ -d "$root/$p" ] && [ -n "$(ls -A "$root/$p" 2>/dev/null)" ]; then continue; fi' 'if false; then continue; fi'
mut F1 "a vendored copy is taken for a repository of its own" "t39" '  [ "$p" = "$d" ]' '  true'
mut F2 "identity read from both files at once (path headers count)" "t40" 'hd="$(head -n 8 -- "$1/$f" 2>/dev/null || true)"' 'hd="$(head -n 8 -- "$1/CLAUDE.md" "$1/Constitution.md" 2>/dev/null || true)"'
mut F3a "a heading alone counts as inheritance" "t41 t07" '  [ -n "$sub" ] || return 1
  subp=' '  grep -qE "^##[[:space:]]+INHERITED FROM" "$f" 2>/dev/null && return 0
  [ -n "$sub" ] || return 1
  subp='
mut F3b "a pointer that does not resolve counts as inheritance" "t41" '  [ -d "$ptr" ] && [ "$(cd "$ptr" 2>/dev/null && pwd -P)" = "$3" ]' '  true'
mut F4 "a stale local branch wins over the remote branch" "t42 t46" '"refs/remotes/origin/$r^{commit}"' '"refs/heads/$r^{commit}"'
mut F5 "a value starting with a dash is accepted" "t43" 'case "$2" in -*) printf' 'case "$2" in --never-*) printf'
mut F5b "ls-remote loses the -- before the URL" "t52" 'ls-remote --exit-code -- "$1"' 'ls-remote --exit-code "$1"'
mut F6 "--force-update overrides the ahead / diverged guards" "t44" '{ [ "$FORCE_UPD" = 1 ] && [ "$ustate" = uptodate ]; }' '[ "$FORCE_UPD" = 1 ]'
mut F6b "a gitlink to a commit on no remote is staged" "t44" 'elif hs_on_remote; then git -C "$ROOT" add' 'elif true; then git -C "$ROOT" add'
mut F7 "carriers processed in list order (symlinks not last)" "t45" '  hs_order_carriers "$ROOT"
  for name in "${HS_ORDERED[@]}"; do
    [ -f "$SUB/$name" ] || { hs_say' '  for name in "${HS_CARRIERS[@]}"; do
    [ -f "$SUB/$name" ] || { hs_say'
mut F8 "a failed fresh --ref leaves the half-added submodule" "t46" '            if hs_rollback_add "$ROOT" "$SUBREL" "$gm_pre" "$mod_pre" "$dir_pre" "$par_pre"; then
              hs_err "ref' '            if :; then
              hs_err "ref'
mut F8b "the rollback removes a .gitmodules that already existed" "t46 t53" '  if [ "$gm_pre" = 0 ]; then
    # .gitmodules was created by this run' '  if true; then
    # .gitmodules was created by this run'
mut F10 "an existing manifest is reported valid without validation" "t47" 'if hs_in "$ROOT" hs_to 120 bash "$ver" --validate-file helix-deps.yaml </dev/null >/dev/null 2>&1; then MANIFEST="present-valid"' 'if true; then MANIFEST="present-valid"'
mut SG "TERM is not forwarded to the running child" "t51" '*) kill -TERM "$c" 2>/dev/null || true; wait "$c" 2>/dev/null || true ;; esac' '*) : ;; esac'
# ── review round 4: one mutant per fix (C1, I1-I4, m2, m4, n1) ──
mut N1 "C1: git submodule add is allowed over an existing path again (adopts it)" "t53" 'if [ -e "$ROOT/$SUBREL" ] || [ -L "$ROOT/$SUBREL" ]; then
        hs_err "$SUBREL already exists' 'if false; then
        hs_err "$SUBREL already exists'
mut N2 "C1: the rollback no longer checks that the path was created by this run" "t53b" 'if [ "$dir_pre" != 0 ] || [ -z "$rel" ]; then' 'if false; then'
mut N3 "I1: no identity gate after git submodule add" "t54" 'if ! hs_identity_refuse "$SUB" "$SUBREL" "cloned from' 'if false && ! hs_identity_refuse "$SUB" "$SUBREL" "cloned from'
mut N4 "I1: no identity gate after initialising a declared submodule" "t54" 'if hs_identity_refuse "$ROOT/$SUBREL" "$SUBREL" "initialised from its .gitmodules URL"; then' 'if true; then'
mut N5 "I1: no identity gate after the update step" "t59" 'if [ "$HS_DRY" != 1 ] && ! hs_identity_refuse "$SUB" "$SUBREL" "after the update step"; then return 3; fi' 'if false; then return 3; fi'
mut N6 "I2: a marker block counts as inheritance without looking inside" "t55" '  rng="$(hs_block_range "$f")" || return 1
  b="${rng% *}"; e="${rng#* }"' '  rng="$(hs_block_range "$f")" || return 1
  return 0
  b="${rng% *}"; e="${rng#* }"'
mut N7 "I2: a stale block is left behind (the new block is prepended above it)" "t55" 'sb="${rng% *}"; se="${rng#* }"; stale=1' 'sb="${rng% *}"; se="${rng#* }"; stale=0'
mut N8 "I3: an unregistered standalone clone gets its gitlink staged" "t56" 'if ! hs_registered "$ROOT" "$SUBREL"; then hs_say' 'if false; then hs_say'
mut N9 "n1: a tag is taken as served by the remote without asking the remote" "t56b t56c" '[ -n "$rs" ] && [ "$rs" = "$lc" ] && return 0' 'return 0'
mut N9b "n1: a same-named tag at ANOTHER commit on the remote counts as served" "t56c" '[ -n "$rs" ] && [ "$rs" = "$lc" ] && return 0' '[ -n "$rs" ] && return 0'
mut N10 "I4: the writer entry is run without --wait" "t57 t11" '--project "$root" --wait "$op" </dev/null || rc=$?' '--project "$root" "$op" </dev/null || rc=$?'
mut N11 "I4: lumen starts beside a detached codegraph indexer" "t57" 'elif hs_cg_busy "$ROOT"; then' 'elif false; then'
mut N12 "I4: a timed-out wait is reported as a plain failure, not as 'gave up waiting'" "t57" 'elif [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ]; then' 'elif false; then'
mut N13 "I4: 'finished' is claimed whatever the writer said" "t57" 'if [ "$rc" -eq 0 ]; then hs_ok "$label finished (the writer entry waited' 'if true; then hs_ok "$label finished (the writer entry waited'
mut N14 "m2: an interrupt leaves the carrier temp file" "t58" 'case "${HS_TMPFILE:-}" in ?*/.*.helix.??????) rm -f -- "${HS_TMPFILE:?}" ;; esac' ':'
mut N15 "m4: a failed git submodule add is not cleaned up" "t60" 'if hs_rollback_add "$ROOT" "$SUBREL" "$gm_pre" "$mod_pre" "$dir_pre" "$par_pre"; then hs_err "git submodule add failed; what' 'if :; then hs_err "git submodule add failed; what'
mut N16 "residual 1: an EMPTY directory is refused like a repository again (the false refusal returns)" "t61" 'if [ -L "$ROOT/$SUBREL" ] || { [ -e "$ROOT/$SUBREL" ] && ! hs_dir_is_empty "$ROOT/$SUBREL"; }; then' 'if [ -L "$ROOT/$SUBREL" ] || [ -e "$ROOT/$SUBREL" ]; then'
mut N17 "residual 1: the empty directory is taken as absent but not removed (the add then fails on it)" "t61" 'if rmdir -- "$ROOT/$SUBREL" 2>/dev/null; then' 'if true; then'
mut N18 "residual 2: the writer's --wait capability is assumed, not probed" "t62" 'if [ "$HS_CG_WAIT" = no ]; then' 'if false; then'
mut N19 "residual 2: exit 4 (stale lock) dropped from the enumerated list again" "t62" ', 4 stale lock present and not reaped (re-run with --reap-dead-lock)' ''
echo "mutants: killed $killed survived $surv"
[ "$surv" -eq 0 ] && { echo "MUTANTS: PASS"; exit 0; }
echo "MUTANTS: FAIL"; exit 1
