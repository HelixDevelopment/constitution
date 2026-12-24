#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# Paired §1.1 mutation test for CM-TRACKER-SYNC-IDEMPOTENT.
# The CONDITION mutated is the renderer's DETERMINISM, via stub renderers under a temp
# root (the real renderer and DB are never modified; the tracked binary's checksum is
# asserted unchanged).
#   M1  stub renderer appends a timestamp        -> gate MUST FAIL (nondeterministic)
#   M2  stub renderer emits zero bytes           -> gate MUST FAIL (two identical EMPTY
#                                                   files are not "deterministic"; this
#                                                   is the §11.4.201(6) false-null trap)
#   M3  stub renderer exits non-zero             -> gate MUST FAIL (not BLIND, not PASS)
#   M4  a DIFFERENT ambient WI_BIN outside test mode must be IGNORED, so the gate cannot
#       be pointed at a stub to make itself pass -> gate MUST still use the real renderer
#   G1  the real renderer/DB                     -> gate MUST PASS (control needle: the
#                                                   renderer really rendered bytes)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="$HERE/cm_tracker_sync_idempotent.sh"
ROOT="$(git -C "$HERE" rev-parse --show-toplevel 2>/dev/null || (cd "$HERE/../.." && pwd))"
REALBIN="$ROOT/scripts/workable-items/workable-items"
T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
# The real renderer is a gitignored build product (scripts/workable-items/.gitignore), so a fresh clone does not hold it.
# Build it through the sanctioned path (go build of ./cmd/workable-items, module cache only, no network) when it is absent.
# When it cannot be built on this host (no go toolchain, or the module cache is empty) the honest outcome is a SKIP with a
# closed reason (exit 77, section 11.4.3), never a stub standing in for the renderer (section 11.4.289) and never a PASS.
if [ ! -x "$REALBIN" ]; then
  if command -v go >/dev/null 2>&1 && ( cd "$ROOT/scripts/workable-items" && GOPROXY=off go build -o "$REALBIN" ./cmd/workable-items ) >"$T/build.log" 2>&1 && [ -x "$REALBIN" ]; then
    echo "mutation test: built real renderer via go build ($REALBIN)"
  else
    rm -f "$REALBIN" 2>/dev/null
    echo "mutation test: SKIP topology_unsupported (real renderer absent and not buildable on this host; go=$(command -v go >/dev/null 2>&1 && echo present || echo absent))"
    exit 77
  fi
fi
command -v sqlite3 >/dev/null 2>&1 || { echo "mutation test: SKIP topology_unsupported (sqlite3 not found on this host)"; exit 77; }
sum0="$(sha256sum "$REALBIN" | cut -d' ' -f1)"
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "META OK:   $1"; }
bad() { fail=$((fail+1)); echo "META FAIL: $1"; }

DB="$T/fixture.db"
sqlite3 "$DB" "create table items(atm_id text primary key, current_location text); insert into items values('X-001','Issues');" >/dev/null
stub() { # name body
  local p="$T/$1.sh"; printf '#!/usr/bin/env bash\n%s\n' "$2" > "$p"; chmod +x "$p"; printf '%s' "$p"
}
# Renders a plausible file pair, honouring the --out-issues / --out-fixed argv the gate uses.
STUB_COMMON='out_i=""; out_f=""; while [ $# -gt 0 ]; do case "$1" in --out-issues) out_i="$2"; shift 2;; --out-fixed) out_f="$2"; shift 2;; *) shift;; esac; done'

S1="$(stub m1 "$STUB_COMMON
printf '# Issues %s\\n' \"\$(date +%s%N)\" > \"\$out_i\"; printf '# Fixed\\n' > \"\$out_f\"")"
S2="$(stub m2 "$STUB_COMMON
: > \"\$out_i\"; : > \"\$out_f\"")"
S3="$(stub m3 'exit 7')"

run() { HELIX_TEST_MODE=1 WI_BIN="$1" WI_DB="$DB" bash "$GATE" >/dev/null 2>&1; echo $?; }

[ "$(run "$S1")" -eq 0 ] && bad "M1 nondeterministic renderer still PASSes" || ok "M1 nondeterministic renderer FAILs"
[ "$(run "$S2")" -eq 0 ] && bad "M2 empty render still PASSes (identical-empty read as deterministic)" || ok "M2 empty render FAILs"
[ "$(run "$S3")" -eq 0 ] && bad "M3 failing renderer still PASSes" || ok "M3 failing renderer FAILs"

# M4: same stub, but WITHOUT the test switch -> the gate must ignore WI_BIN and use the
# real renderer, which passes. A gate that honoured it anyway would FAIL here.
if HELIX_TEST_MODE=0 WI_BIN="$S1" WI_DB="$DB" bash "$GATE" >/dev/null 2>&1; then
  ok "M4 ambient WI_BIN ignored outside test mode (gate ran the real renderer)"
else
  bad "M4 an ambient WI_BIN changed the verdict without the test switch"
fi

bash "$GATE" >/dev/null 2>&1 && ok "G1 real renderer PASSes (control needle: bytes were rendered)" || bad "G1 real renderer does not PASS"

[ "$(sha256sum "$REALBIN" | cut -d' ' -f1)" = "$sum0" ] && ok "tracked renderer byte-identical after the run" || bad "tracked renderer changed"
echo "mutation test: ok=$pass fail=$fail"
[ "$fail" -eq 0 ] && echo "META PASS: CM-TRACKER-SYNC-IDEMPOTENT is a genuine (non-bluff) gate"
[ "$fail" -eq 0 ]
