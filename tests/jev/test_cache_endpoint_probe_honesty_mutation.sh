#!/usr/bin/env bash
# test_cache_endpoint_probe_honesty_mutation.sh — paired 1.1 mutation test for
# test_cache_endpoint_probe_honesty.sh (anchor 1.1, 11.4.115(F), 11.4.201).
#
# The honesty test is only evidence if it FAILS when the behaviour it guards is removed. This runner runs it against
# the UNMUTATED bootstrap first (the control needle: it must PASS, so a later failure is attributable to the mutation
# and not to a broken harness), then applies one mutation at a time to scripts/jev/bootstrap.sh and requires a FAIL.
#
#   M1 cache-row-stamped     puts the generation timestamp back on an unprobed toolkit-cache row (the CON-507 defect)
#   M2 hosted-not-probed     puts the generation timestamp back on a hosted row no probe was attempted for
#   M3 always-null           over-fixes in the OTHER direction: no row ever carries a determination time, so a probe
#                            that really answered loses its timestamp (the test must not accept "always null")
#
# WHY IN PLACE: the bootstrap resolves its own directory and the repository root from its own location, so a copy
# cannot run the same way. The live file is therefore mutated and RESTORED around each case, with the restoration
# VERIFIED by sha256 after every case; a failed restore stops the run as HARNESS-BROKEN instead of leaving a mutated
# tree behind. Run it alone: two concurrent instances would race on the same file.
# shellcheck disable=SC2016  # the mutation anchors are SOURCE TEXT, so their $now/$r must stay literal, never expand
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
REAL="$REPO/scripts/jev/bootstrap.sh"
TEST="$HERE/test_cache_endpoint_probe_honesty.sh"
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
    printf 'ok   %-20s %s (%s)\n' "$id" "$what" "$want"
  else
    printf 'FAIL %-20s %s (wanted the test to %s, rc=%s)\n' "$id" "$what" "$want" "$rc"; FAIL=$((FAIL+1))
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

# ---- control: the unmutated bootstrap must PASS -----------------------------------------------
run_case; expect "$?" PASS control "unmutated bootstrap passes the honesty test"

# ---- M1: an unprobed cache row stamped with the generation time (the CON-507 defect) ----------
restore
mutate M1 'probed_at:(if .[3]=="null" then null else $now end)' 'probed_at:$now' || exit 1
run_case; expect "$?" FAIL M1 "an unprobed cache row carries no probe time"

# ---- M2: a hosted row no probe was attempted for, stamped with the generation time ------------
restore
mutate M2 'probed_at:(if $r=="null" then null else $now end),   # no probe attempted' 'probed_at:$now,   # no probe attempted' || exit 1
run_case; expect "$?" FAIL M2 "a not-probed hosted row carries no probe time"

# ---- M3: the opposite over-fix — nothing ever carries a determination time --------------------
restore
mutate M3 'probed_at:(if $r=="null" then null else $now end)} else . end)' 'probed_at:null} else . end)' || exit 1
run_case; expect "$?" FAIL M3 "a probed row KEEPS its determination time"

restore
[ "$BROKEN" = 0 ] || { printf '\nHARNESS-BROKEN: the live bootstrap was left mutated or unrestorable\n'; exit 2; }
if [ "$FAIL" -eq 0 ]; then printf '\n# all mutations were caught (%s)\n' "M1 M2 M3"; exit 0; fi
printf '\n# %s mutation(s) survived\n' "$FAIL"; exit 1
