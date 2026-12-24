#!/usr/bin/env bash
# scripts/label-sync/prove_prompt_delta_mutations.sh
#
# Purpose : §1.1 paired-mutation proof for WP6 (delta-only label context). Copies
#           the label-sync tree, the labeler and the suite into a SCRATCH root,
#           applies ONE mutant per copy and REQUIRES
#           scripts/hooks/test_label_sync_prompt_delta.sh to FAIL; the unmutated
#           control MUST pass. A surviving mutant = a behaviour the suite does
#           not guard.
# Usage   : bash scripts/label-sync/prove_prompt_delta_mutations.sh [--list]
# Inputs  : the tree this script lives in (read-only); needs go (labelctl build,
#           once) unless LS_TEST_BIN points at a built labelctl dir.
# Outputs : one line per mutant: KILLED / SURVIVED / NOT-APPLIED, then a summary.
# Exit    : 0 all killed and control green | 1 a survivor or control failed |
#           2 environment / a mutation did not apply (never a pass).
# Side-effects: a mktemp dir (removed by the trap); the real tree is never edited.
# Deps    : bash, jq, python3, go (unless LS_TEST_BIN), git.
# Cross-refs: §1.1, §11.4.208, §11.4.210, §11.4.18, docs/label-sync/HOOKS.md.
# Classification: universal (§11.4.17).
set -uo pipefail
SELF="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
CROOT="$(cd "$SELF/../.." && pwd)"
MUTANTS="always_emit never_emit_once_recorded skip_ledger_write shared_state_across_sessions session_start_no_record prompt_no_record session_start_keeps_record symlink_check_removed umask_022 unreadable_suppresses failed_write_keeps_record session_end_keeps_record mv_without_T"
[ "${1:-}" = "--list" ] && { printf '%s\n' $MUTANTS; exit 0; }
command -v python3 >/dev/null && command -v jq >/dev/null || { echo "ENV: python3 and jq required" >&2; exit 2; }
W="$(mktemp -d "${TMPDIR:-/tmp}/ls_deltamut.XXXXXX")"
trap 'rm -rf "${W:?}"' EXIT
BIN="${LS_TEST_BIN:-}"
if [ -z "$BIN" ]; then
  BIN="$W/bin"
  LABEL_SYNC_BIN="$BIN" LABEL_SYNC_NO_BUILD= nice -n 15 bash "$SELF/labelctl.sh" --build >/dev/null 2>"$W/build.err" \
    || { echo "ENV: build failed: $(tail -2 "$W/build.err")" >&2; exit 2; }
fi
mkcopy() { # name -> scratch root path on stdout
  local r="$W/$1"; mkdir -p "$r/scripts/hooks" "$r/scripts/multitrack"
  cp -a "$CROOT/scripts/label-sync" "$r/scripts/" && cp "$CROOT/scripts/hooks/test_label_sync_prompt_delta.sh" "$r/scripts/hooks/" \
    && cp "$CROOT/scripts/multitrack/track_branch_label.sh" "$r/scripts/multitrack/" || return 1
  printf '%s' "$r"
}
mutate() { # root file old new ; exit 0 applied
  python3 - "$@" <<'P'
import sys
r,f,o,n=sys.argv[1:5]; p=r+"/"+f; s=open(p).read()
if o not in s: sys.exit(3)
open(p,"w").write(s.replace(o,n,1))
P
}
runsuite() { LS_TEST_BIN="$BIN" nice -n 15 bash "$1/scripts/hooks/test_label_sync_prompt_delta.sh" >"$W/out.txt" 2>&1; }
H=scripts/label-sync/hooks
rc=0; killed=0; total=0
r="$(mkcopy control)" || { echo "ENV: copy failed" >&2; exit 2; }
if runsuite "$r"; then echo "CONTROL  green"; else echo "CONTROL  FAILED (unmutated suite not green)"; tail -5 "$W/out.txt"; exit 1; fi
for m in $MUTANTS; do
  total=$((total+1)); r="$(mkcopy "$m")" || { echo "ENV: copy failed" >&2; exit 2; }
  case "$m" in
    always_emit) mutate "$r" $H/label-sync-prompt.sh '  ls_ctx_changed "$eff" || return 0' '  true' ;;
    never_emit_once_recorded) mutate "$r" $H/label-sync-lib.sh '  [ "$last" = "$1" ] && return 1
  return 0' '  return 1' ;;
    skip_ledger_write) mutate "$r" $H/label-sync-prompt.sh '      rha_append "$LS_SID" "$LS_PROMPT" "$track" "$alias" "$model" "$effort" "$LS_CWD" >/dev/null' '      :' ;;
    shared_state_across_sessions) mutate "$r" $H/label-sync-lib.sh 'f="$LS_HOOKSTATE/lastctx/$LS_SID"' 'f="$LS_HOOKSTATE/lastctx/shared"' \
      && mutate "$r" $H/label-sync-lib.sh 'f="$d/$LS_SID"' 'f="$d/shared"' ;;
    session_start_no_record) mutate "$r" $H/label-sync-session-start.sh '  ls_ctx_record "$lbl"' '  :' ;;
    prompt_no_record) mutate "$r" $H/label-sync-prompt.sh '  ls_ctx_record "$eff"' '  :' ;;
    session_start_keeps_record) mutate "$r" $H/label-sync-session-start.sh '  ls_valid_id "${LS_SID:-}" && rm -f -- "${LS_HOOKSTATE:?}/lastctx/$LS_SID" 2>/dev/null' '  :' ;;
    symlink_check_removed) mutate "$r" $H/label-sync-lib.sh '[ -f "$f" ] && [ ! -L "$f" ] || return 0' '[ -f "$f" ] || return 0' ;;
    umask_022) mutate "$r" $H/label-sync-lib.sh "( umask 077; printf '%s\\n' \"\$1\" >\"\$t\" )" "( umask 022; printf '%s\\n' \"\$1\" >\"\$t\" )" ;;
    unreadable_suppresses) mutate "$r" $H/label-sync-lib.sh '  IFS= read -r last <"$f" 2>/dev/null || return 0' '  IFS= read -r last <"$f" 2>/dev/null || return 1' ;;
    failed_write_keeps_record) mutate "$r" $H/label-sync-lib.sh '    rm -f -- "$f" 2>/dev/null || { [ -f "$f" ] && [ ! -L "$f" ] && : >"$f"; } 2>/dev/null' '    :' ;;
    session_end_keeps_record) mutate "$r" $H/label-sync-session-end.sh ' "$LS_HOOKSTATE/lastctx/$LS_SID"' '' ;;
    mv_without_T) mutate "$r" $H/label-sync-lib.sh 'mv -fT --' 'mv -f --' ;;
  esac
  mrc=$?
  if [ "$mrc" -ne 0 ]; then echo "NOT-APPLIED  $m"; rc=2; continue; fi
  if runsuite "$r"; then echo "SURVIVED  $m"; [ "$rc" -eq 0 ] && rc=1
  else echo "KILLED    $m ($(grep -c '^FAIL' "$W/out.txt") failing assertions)"; killed=$((killed+1)); fi
done
echo "prompt-delta mutations: $killed/$total killed"
exit "$rc"
