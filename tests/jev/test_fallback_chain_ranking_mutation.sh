#!/usr/bin/env bash
# test_fallback_chain_ranking_mutation.sh — paired 1.1 mutation test for test_fallback_chain_ranking.sh.
#
# test_fallback_chain_ranking.sh is only evidence if it FAILS when the behaviour it guards is removed (anchor 1.1,
# 11.4.115(F), 11.4.201). This runner runs the ranking test against the UNMUTATED bootstrap first (the control
# needle: it must PASS, so a later failure is attributable to the mutation and not to a broken harness), then applies
# one mutation at a time to scripts/jev/bootstrap.sh and requires the test to FAIL.
#
#   M1 unprobed-refresh      drops `env CMA_JEV_LIVE=1` from the sync-jev call: the CON-643 regression itself
#   M2 failed-sync-aborts    turns a failed refresh into a silent non-log instead of "keep the cache and log it"
#
# WHY IN PLACE: the bootstrap resolves its own directory and the repository root from its own location, so a copy
# cannot run the same way (measured: a copy outside scripts/jev fails immediately). The live file is therefore
# mutated and RESTORED around each case, with the restoration VERIFIED by sha256 after every case; a failed restore
# stops the run as HARNESS-BROKEN instead of leaving a mutated tree behind. Run it alone: two concurrent instances
# would race on the same file.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
REAL="$REPO/scripts/jev/bootstrap.sh"
TEST="$HERE/test_fallback_chain_ranking.sh"
WORK="$(mktemp -d)"
ORIG_SUM="$(sha256sum "$REAL" | cut -d' ' -f1)"
cp -- "$REAL" "$WORK/orig.sh"
FAIL=0
BROKEN=0

restore() {
  cp -- "$WORK/orig.sh" "$REAL"
  local now; now="$(sha256sum "$REAL" | cut -d' ' -f1)"
  [ "$now" = "$ORIG_SUM" ] || { printf 'HARNESS-BROKEN: %s was NOT restored (sha %s != %s)\n' "$REAL" "$now" "$ORIG_SUM"; BROKEN=1; }
}
trap 'restore; rm -rf -- "${WORK:?must be non-empty}"' EXIT

run_case() { bash "$TEST" > "$WORK/out.log" 2>&1; }
expect() { # expect <rc> <PASS|FAIL> <id> <what>
  local rc="$1" want="$2" id="$3" what="$4"
  if { [ "$want" = PASS ] && [ "$rc" = 0 ]; } || { [ "$want" = FAIL ] && [ "$rc" != 0 ]; }; then
    printf 'ok   %-22s %s (%s)\n' "$id" "$what" "$want"
  else
    printf 'FAIL %-22s %s (wanted the test to %s, rc=%s)\n' "$id" "$what" "$want" "$rc"; FAIL=$((FAIL+1))
    sed -n '1,40p' "$WORK/out.log"
  fi
}

mutate() { # mutate <id> <anchor> <replacement>  (the anchor must occur EXACTLY once)
  local id="$1" anchor="$2" repl="$3" n
  n="$(grep -cF -- "$anchor" "$REAL" || true)"
  [ "$n" = "1" ] || { printf 'HARNESS-BROKEN: anchor for %s occurs %s times\n' "$id" "$n"; BROKEN=1; return 1; }
  python3 - "$REAL" "$anchor" "$repl" <<'PY'
import sys
path, anchor, repl = sys.argv[1], sys.argv[2], sys.argv[3]
text = open(path).read()
assert text.count(anchor) == 1, "anchor must be unique"
open(path, "w").write(text.replace(anchor, repl, 1))
PY
}

# ---- control: the unmutated bootstrap must PASS ---------------------------------------------------------------
run_case; expect "$?" PASS control "unmutated bootstrap passes the ranking test"

# ---- M1: the CON-643 flag removed -----------------------------------------------------------------------------
mutate unprobed-refresh 'env CMA_JEV_LIVE=1 "$TOOLKIT_BIN" sync-jev --quiet' '"$TOOLKIT_BIN" sync-jev --quiet' \
  && { run_case; expect "$?" FAIL unprobed-refresh "the measured-refresh assertion catches it"; }
restore

# ---- M2: a failed refresh aborts the run instead of degrading -------------------------------------------------
mutate failed-sync-aborts 'sync-jev --quiet || log "" "  claude-providers sync-jev (live probe) failed or was skipped; using the existing cache (if any)"' 'sync-jev --quiet || { echo "sync-jev failed" >&2; exit 9; }' \
  && { run_case; expect "$?" FAIL failed-sync-aborts "the degradation assertion catches it"; }
restore

if [ "$BROKEN" -ne 0 ]; then
  printf '# %s: HARNESS-BROKEN (a mutation could not be applied or the tree was not restored)\n' "$(basename "$0")"
  exit 2
fi
[ "$FAIL" -eq 0 ] || { printf '# %s: failures=%d\n' "$(basename "$0")" "$FAIL"; exit 1; }
printf '# %s: control passed, every mutation killed\n' "$(basename "$0")"
