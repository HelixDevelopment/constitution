#!/usr/bin/env bash
# tests/test_sweep_base_cache.sh -- self-test of scripts/sweep_base_cache.sh (CON-PENDING-CYCLE-TIME).
# CLASS: gate-logic UNIT test (section 11.4.289(C)(2)): the sweep is replaced by a stub that writes a
# sweep-shaped JSON artifact, because the cache logic (hit / miss / stale / mismatch / dirty / key) is what
# is under test; it proves nothing about the real sweep. Oracle: SPECIFIED (the contract in the script header).
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
S=${SBC_SCRIPT:-$HERE/scripts/sweep_base_cache.sh}
T=$(mktemp -d "${TMPDIR:-/tmp}/sbc.XXXXXX") || exit 2
: "${T:?}"
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
cleanup() { TMPDIR="$(dirname "$T")" safe_rm_rf "${T:?}" >/dev/null 2>&1; }
trap cleanup EXIT
fail=0
chk(){ if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (want '$3' got '$2')"; fail=1; fi; }
has(){ if grep -q -- "$2" "$3"; then echo "ok   $1"; else echo "FAIL $1 (no /$2/)"; fail=1; fi; }
R="$T/repo"; mkdir -p "$R"; git init -q "$R"; git -C "$R" -c user.email=a@b -c user.name=t commit -q --allow-empty -m one
C="$T/cache"
COMMIT=$(git -C "$R" rev-parse HEAD)
# stub sweep: counts its own invocations; result from $STUB_RESULT; writes the artifact to --json-out
cat > "$T/stub.sh" <<'STUB'
#!/usr/bin/env bash
out=""; root=""
while [ $# -gt 0 ]; do case "$1" in --json-out) out="$2"; shift 2;; --root) root="$2"; shift 2;; *) shift;; esac; done
echo x >> "$STUB_COUNT"
head=$(git -C "$root" rev-parse --short=12 HEAD)
printf '{\n  "schema": "constitution.rules_sweep.v1",\n  "anchor": "11.4.32",\n  "root": "r",\n  "head": "%s",\n  "registry": "x",\n  "result": "%s",\n  "counts": {"checks": 1, "pass": 1, "fail": 0, "blind": 0, "skip": 0, "timeout": 0, "store_fail": 0},\n  "checks": [\n    {"id":"A","rule":"r","kind":"gate","verdict":"PASS","rc":0,"detail":""}\n  ]\n}\n' "$head" "${STUB_RESULT:-PASS}" > "$out"
case "${STUB_RESULT:-PASS}" in PASS) exit 0;; FAIL) exit 1;; *) exit 2;; esac
STUB
chmod +x "$T/stub.sh"; export STUB_COUNT="$T/count"; : > "$STUB_COUNT"
run(){ SWEEP_BASE_CACHE_SWEEP="$T/stub.sh" bash "$S" run --root "$R" --cache-dir "$C" "$@"; }
n(){ wc -l < "$STUB_COUNT" | tr -d ' '; }
run >"$T/1.log" 2>&1; chk "1 miss computes, rc 0" "$?" "0"; has "1 says MISS" 'SWEEP-BASE-CACHE|MISS' "$T/1.log"; chk "1 sweep ran once" "$(n)" "1"
run >"$T/2.log" 2>&1; chk "2 hit rc 0" "$?" "0"; has "2 says HIT" 'SWEEP-BASE-CACHE|HIT' "$T/2.log"; chk "2 sweep NOT re-run" "$(n)" "1"
# 3 a FAIL base result is cached and replayed as rc 1 (the cache never turns a FAIL into PASS)
git -C "$R" -c user.email=a@b -c user.name=t commit -q --allow-empty -m two
STUB_RESULT=FAIL run >"$T/3.log" 2>&1; chk "3 miss new commit, rc 1" "$?" "1"
run >"$T/3b.log" 2>&1; chk "3b hit replays FAIL as rc 1" "$?" "1"; has "3b HIT" 'SWEEP-BASE-CACHE|HIT' "$T/3b.log"; chk "3b not re-run" "$(n)" "2"
# 4 BLIND result is never cached
git -C "$R" -c user.email=a@b -c user.name=t commit -q --allow-empty -m three
STUB_RESULT=BLIND run >"$T/4.log" 2>&1; chk "4 BLIND rc 2" "$?" "2"
STUB_RESULT=PASS run >"$T/4b.log" 2>&1; has "4b BLIND was not cached (MISS again)" 'SWEEP-BASE-CACHE|MISS' "$T/4b.log"
# 5 mismatch: tamper with the stored record -> BLIND, never used, sweep not re-run
c3=$(git -C "$R" rev-parse HEAD); before=$(n)
f=$(ls "$C"/*"$c3"*.json | head -1); sed -i 's/"result": "PASS"/"result": "FAIL"/' "$f"
run >"$T/5.log" 2>&1; chk "5 tampered record -> rc 2" "$?" "2"; has "5 BLIND named" 'SWEEP-BASE-CACHE|BLIND' "$T/5.log"; chk "5 not re-run" "$(n)" "$before"
# 6 stale -> recompute
git -C "$R" -c user.email=a@b -c user.name=t commit -q --allow-empty -m five; run >/dev/null 2>&1; sleep 2
SWEEP_BASE_CACHE_SWEEP="$T/stub.sh" bash "$S" run --root "$R" --cache-dir "$C" --max-age-hours 0 >"$T/6.log" 2>&1; has "6 STALE then recompute" 'SWEEP-BASE-CACHE|STALE' "$T/6.log"
# 7 dirty tree -> BLIND (the key would not describe the tree swept)
echo d > "$R/dirty.txt"; run >"$T/7.log" 2>&1; chk "7 dirty tree -> rc 2" "$?" "2"; has "7 names the tree" 'not equal to commit' "$T/7.log"; rm -f "$R/dirty.txt"
# 8 lookup never runs the sweep; miss -> rc 3
git -C "$R" -c user.email=a@b -c user.name=t commit -q --allow-empty -m four; before=$(n)
SWEEP_BASE_CACHE_SWEEP="$T/stub.sh" bash "$S" lookup --root "$R" --cache-dir "$C" >"$T/8.log" 2>&1; chk "8 lookup miss rc 3" "$?" "3"; chk "8 sweep not run" "$(n)" "$before"
# 9 cache dir inside the repository is refused
run --cache-dir "$R/cache" >"$T/9.log" 2>&1; chk "9 cache inside repo -> rc 2" "$?" "2"
exit "$fail"
