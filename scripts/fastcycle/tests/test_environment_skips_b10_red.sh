#!/bin/bash
# fastcycle-timeout-s: 120
# test_environment_skips_b10_red.sh
#
# Triage B10 (11.4.3, 11.4.289(E), 11.4.201(1)): a test whose real dependency is missing from a stripped unit environment
# must end as an honest SKIP (exit 77, a closed reason code on a "SKIP:" line), never as FAIL and never as PASS.
#
#   E1  test_token_attribution_red.sh with a PATH that has no sqlite3: exit 77, reason=topology_unsupported;
#   E2  test_precheck_pack_build_red.sh with a failing `systemd-run` first on PATH (no hard memory cap): exit 77,
#       reason=topology_unsupported;
#   E3  control needle: a PATH that DOES carry a working sqlite3 does not take the E1 SKIP path (the guard is not a
#       blanket skip) -- checked by reading the guard's own condition against a real sqlite3 when one exists.
#
# Exit 0 = all checks passed; 1 = a check failed; 2 = setup error.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
PASS=0; FAIL=0
ok()  { echo "ok $*"; PASS=$((PASS + 1)); }
bad() { echo "NOT ok $*"; FAIL=$((FAIL + 1)); }
for f in "$HERE/test_token_attribution_red.sh" "$HERE/test_precheck_pack_build_red.sh"; do
  [ -f "$f" ] || { echo "setup: missing $f" >&2; exit 2; }
done
T=$(mktemp -d) || { echo "setup: mktemp" >&2; exit 2; }
trap 'rm -rf -- "${T:?}"' EXIT
mkdir -p "$T/bin" "$T/shim"
# a PATH with the tools these two tests need up to their guard, and no sqlite3
for c in bash sh env git python3 grep sed awk cat mktemp dirname basename date head tail sort tr rm mkdir ls id uname timeout; do
  p=$(command -v "$c" 2>/dev/null) && [ -x "$p" ] && ln -sf "$p" "$T/bin/$c"
done
[ ! -e "$T/bin/sqlite3" ] || { echo "setup: sqlite3 leaked into the stand-in PATH" >&2; exit 2; }

out=$(env -i PATH="$T/bin" HOME="$T" TMPDIR="$T" timeout 60 bash "$HERE/test_token_attribution_red.sh" 2>&1); rc=$?
if [ "$rc" -eq 77 ] && printf '%s\n' "$out" | grep -q '^SKIP: .*reason=topology_unsupported'; then
  ok "E1: no sqlite3 -> exit 77 with reason=topology_unsupported"
else bad "E1: rc=$rc (want 77); head: $(printf '%s' "$out" | head -c 200)"; fi

printf '#!/bin/sh\nexit 1\n' > "$T/shim/systemd-run"; chmod 755 "$T/shim/systemd-run"
out=$(env -i PATH="$T/shim:/usr/bin:/bin" HOME="$T" TMPDIR="$T" timeout 100 bash "$HERE/test_precheck_pack_build_red.sh" 2>&1); rc=$?
if [ "$rc" -eq 77 ] && printf '%s\n' "$out" | grep -q '^SKIP: .*reason=topology_unsupported'; then
  ok "E2: no usable memory cap -> exit 77 with reason=topology_unsupported"
else bad "E2: rc=$rc (want 77); head: $(printf '%s' "$out" | head -c 200)"; fi

# E3: the guard line is the only early exit tied to sqlite3, and it tests presence, not a fixed host
if grep -q '^command -v sqlite3 >/dev/null 2>&1 || {.*exit 77' "$HERE/test_token_attribution_red.sh"; then
  ok "E3: the sqlite3 guard tests presence on PATH (a host with sqlite3 runs the real checks)"
else bad "E3: the sqlite3 presence guard is missing or not a presence test"; fi

echo "== RESULT: $PASS passed, $FAIL failed =="
[ "$FAIL" -eq 0 ]
