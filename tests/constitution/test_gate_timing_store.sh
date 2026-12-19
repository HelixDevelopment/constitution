#!/usr/bin/env bash
# tests/constitution/test_gate_timing_store.sh — behaviour suite for the per-gate
# timing store and the hang-class guard of scripts/verify-all-constitution-rules.sh
# (Roadmap-Item CON-PENDING-GATE-TIMING-STORE).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Drives the REAL sweep runner (no mocks) over fixture registries whose runners are
# real scripts: one fast, one failing, one that hangs, one that leaves a background
# grandchild holding the capture pipe (the §11.4.201(12) I7 class), and checks:
#   T1 a JSONL record per check (id, kind, tier, verdict, rc, wall_ms, timeout_s);
#      the store is append-only across runs
#   T2 a hanging gate yields an explicit TIMEOUT verdict, exit 1, bounded wall time, never PASS
#   T3 a gate whose background grandchild holds stdout does not stall the sweep
#   T4 an unwritable store is BLIND (exit 2), never PASS; `--timing-store off` is explicit
#   T5 the report script lists the slowest N and per-tier totals; absent store is exit 2
#   T6 --timeout input class: every non-whole-number shape is a usage error (exit 4), never PASS
#   T7 default store lives OUTSIDE the swept root; read-only root and no state dir stay PASS
#   T8 tier honesty (own entry row only), JSON escaping, store field exactness
#   T9 builtin path: hang -> TIMEOUT, stdin is /dev/null, TERM-ignoring -> killed after the grace
#   T10 report fail-closed on every malformed shape; worst verdict; T11 inner-124 / SIGKILL are FAIL
#   T12 GNU timeout and uutils timeout behave alike; T13 concurrent sweeps on one store
#   T14 declared-count PASS (unterminated last row, empty column); T15 lost record outranks SKIP
#   T16 report rejects unknown verdicts; T17 escape cap; T18 TIMEOUT reaps the check's process group
#   (TERM-ignoring grandchild); T20 declared count not numeric -> BLIND; T19 reap_group never signals pgid <= 1 / own group / non-numbers
#
# ── Usage / Inputs / Outputs ─────────────────────────────────────────────────
#   bash tests/constitution/test_gate_timing_store.sh        (no inputs)
#   One [ok]/[FAIL] line per case + `RESULT tests=N failures=N`.
#   SWEEP_UNDER_TEST / REPORT_UNDER_TEST: path overrides used only by the paired
#   mutation test to replay a mutant copy (the copy carries scripts/lib and scripts/gates).
# ── Side-effects ─────────────────────────────────────────────────────────────
#   mktemp fixtures only, removed on exit (guarded delete); every run uses a fake HOME inside the
#   fixture so no per-user state is written. Leftover `sleep` grandchildren
#   of T3 end by themselves within 6 s.
# ── Dependencies / Exit codes ────────────────────────────────────────────────
#   bash 4+, coreutils, python3. 0 all passed, 1 a case failed.
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.201(7)(12), §11.4.273, §11.4.224(A), docs/guides/shell_instrument_footguns.md I7,
#   docs/findings/agent_type_label_gate_hang.md, guide: docs/scripts/gate_timing_store.md
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SWEEP="${SWEEP_UNDER_TEST:-$ROOT/scripts/verify-all-constitution-rules.sh}"
REPORT="${REPORT_UNDER_TEST:-$ROOT/scripts/gates/gate_timing_report.sh}"

pass=0; fail=0; total=0
ok()  { pass=$((pass + 1)); total=$((total + 1)); printf '[ok]   %s\n' "$1"; }
bad() { fail=$((fail + 1)); total=$((total + 1)); printf '[FAIL] %s\n' "$1"; }
expect_eq() { if [ "$2" = "$3" ]; then ok "$1 (= $2)"; else bad "$1: expected [$3], got [$2]"; fi; }

[ -f "$SWEEP" ] || { printf '[FAIL] sweep missing at %s\n' "$SWEEP"; exit 1; }
tmpd="$(mktemp -d)" || { printf '[FAIL] mktemp failed\n'; exit 1; }
[ -n "$tmpd" ] && [ -d "$tmpd" ] || { printf '[FAIL] mktemp gave no dir\n'; exit 1; }
trap 'rm -rf -- "${tmpd:?}"' EXIT
mkdir -p "$tmpd/home"
export HOME="$tmpd/home"; unset XDG_STATE_HOME    # fake HOME for every run (never the operator's)
SWEEP_DIR="$(cd "$(dirname "$SWEEP")" && pwd)"

mk() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$tmpd/$1"; }
mk fast.sh   'printf "PASS fast\n"; exit 0'
mk failing.sh 'printf "FAIL: boom\n"; exit 1'
mk hang.sh   'sleep 20; exit 0'
# grandchild inherits the capture fd and outlives the gate; the gate itself exits 0 at once
mk pipehold.sh '( sleep 6 ) & printf "PASS pipehold\n"; exit 0'

reg() { # <file> id:runner[:args] ...
    local f="$1"; shift
    printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\n' > "$f"
    local spec
    for spec in "$@"; do
        printf '%s\t§test\tgate\t%s\t-\tfixture\t-\n' "${spec%%:*}" "${spec#*:}" >> "$f"
    done
}
reg "$tmpd/r1.tsv" "ZZ-FAST:$tmpd/fast.sh" "ZZ-FAILING:$tmpd/failing.sh"
reg "$tmpd/r-hang.tsv" "ZZ-HANG:$tmpd/hang.sh"
reg "$tmpd/r-pipe.tsv" "ZZ-PIPE:$tmpd/pipehold.sh"
STORE="$tmpd/store/gate_timing.jsonl"

run() { # <registry> [extra...] -> OUT, RC, WALL (seconds)
    local t0 t1
    t0=$(date +%s)
    OUT="$(bash "$SWEEP" --root "$ROOT" --registry "$1" --quiet "${@:2}" 2>&1 </dev/null)"; RC=$?
    t1=$(date +%s); WALL=$((t1 - t0))
}
run_dfl() { # like run, but the sweep starts with SIGINT/SIGQUIT at their defaults (a nohup/background launcher would
    # hand them down ignored, and signals ignored at shell entry cannot be reset by `trap -`)
    OUT="$(python3 -I -c 'import signal,subprocess,sys
signal.signal(signal.SIGINT, signal.SIG_DFL); signal.signal(signal.SIGQUIT, signal.SIG_DFL)
r=subprocess.run(["bash",sys.argv[1],"--root",sys.argv[2],"--registry",sys.argv[3],"--quiet"]+sys.argv[4:],stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
sys.stdout.write(r.stdout.decode()); sys.exit(r.returncode)' "${DFL_SWEEP:-$SWEEP}" "${DFL_ROOT:-$ROOT}" "$1" "${@:2}")"; RC=$?
}
jq_py() { python3 -I -c "$1" "$STORE"; }

# ── T1 ────────────────────────────────────────────────────────────────────
run "$tmpd/r1.tsv" --timing-store "$STORE"
expect_eq "T1 two-check sweep exit (FAIL from ZZ-FAILING)" "$RC" "1"
n1="$(wc -l < "$STORE" 2>/dev/null || echo 0)"
expect_eq "T1 one JSONL line per check" "$n1" "2"
chk="$(jq_py '
import json,sys
rows=[json.loads(l) for l in open(sys.argv[1])]
need={"ts","check_id","kind","runner","tier","verdict","rc","wall_ms","timeout_s"}
ok=all(need<=set(r) for r in rows)
m={r["check_id"]:r for r in rows}
ok=ok and m["ZZ-FAST"]["verdict"]=="PASS" and m["ZZ-FAST"]["rc"]==0 and m["ZZ-FAILING"]["verdict"]=="FAIL" and m["ZZ-FAILING"]["rc"]==1
ok=ok and all(isinstance(r["wall_ms"],int) and r["wall_ms"]>=0 for r in rows) and m["ZZ-FAST"]["kind"]=="gate"
print("good" if ok else "bad")' 2>&1)"
expect_eq "T1 records carry the required fields with the right verdict/rc" "$chk" "good"
run "$tmpd/r1.tsv" --timing-store "$STORE"
expect_eq "T1 second run appends (4 lines, none rewritten)" "$(wc -l < "$STORE")" "4"

# ── T2 ────────────────────────────────────────────────────────────────────
rm -f -- "${STORE:?}"
run "$tmpd/r-hang.tsv" --timeout 1 --timing-store "$STORE"
expect_eq "T2 hanging gate -> sweep exit 1 (never 0)" "$RC" "1"
case "$OUT" in *'ZZ-HANG|TIMEOUT|'*) ok "T2 machine line says TIMEOUT" ;; *) bad "T2 no TIMEOUT machine line: $(printf '%s' "$OUT" | head -3)" ;; esac
case "$OUT" in *'SWEEP-RESULT|FAIL|'*'|timeout=1'*) ok "T2 SWEEP-RESULT FAIL with timeout=1" ;; *) bad "T2 SWEEP-RESULT wrong: $(printf '%s' "$OUT" | grep SWEEP-RESULT)" ;; esac
if [ "$WALL" -le 10 ]; then ok "T2 bounded wall time (${WALL}s <= 10s)"; else bad "T2 wall ${WALL}s, the timeout did not bound the run"; fi
v="$(jq_py 'import json,sys;print(json.loads(open(sys.argv[1]).readline())["verdict"])' 2>&1)"
expect_eq "T2 stored verdict" "$v" "TIMEOUT"

# T2b: a TERM-ignoring gate is killed after the grace period and is still TIMEOUT (rc 137 + elapsed budget)
mk termproof.sh 'trap "" TERM; sleep 20; exit 0'
reg "$tmpd/r-term.tsv" "ZZ-TERM:$tmpd/termproof.sh"
rm -f -- "${STORE:?}"
run "$tmpd/r-term.tsv" --timeout 1 --timing-store "$STORE"
expect_eq "T2b TERM-ignoring gate -> exit 1" "$RC" "1"
case "$OUT" in *'ZZ-TERM|TIMEOUT|'*) ok "T2b killed gate reads TIMEOUT, not FAIL" ;; *) bad "T2b wrong verdict: $(printf '%s' "$OUT" | grep 'ZZ-TERM' | head -1)" ;; esac
if [ "$WALL" -le 12 ]; then ok "T2b bounded (${WALL}s <= 12s)"; else bad "T2b wall ${WALL}s"; fi

# ── T3 ────────────────────────────────────────────────────────────────────
rm -f -- "${STORE:?}"
run "$tmpd/r-pipe.tsv" --timeout 30 --timing-store "$STORE"
expect_eq "T3 pipe-holding grandchild: sweep exit 0 (the gate passed)" "$RC" "0"
if [ "$WALL" -le 4 ]; then ok "T3 did not wait for the grandchild (${WALL}s <= 4s)"; else bad "T3 sweep stalled ${WALL}s on the inherited capture fd (I7 class)"; fi

# ── T4 ────────────────────────────────────────────────────────────────────
: > "$tmpd/afile"
run "$tmpd/r1.tsv" --timing-store "$tmpd/afile/sub/store.jsonl"
expect_eq "T4 unwritable store -> BLIND exit 2" "$RC" "2"
case "$OUT" in *'SWEEP-RESULT|PASS'*) bad "T4 reported PASS with a dead store" ;; *) ok "T4 no PASS result with a dead store" ;; esac
run "$tmpd/r1.tsv" --timing-store off
expect_eq "T4 explicit off: sweep proceeds (FAIL from ZZ-FAILING)" "$RC" "1"

# T4b: the store vanishes AFTER the probe (a gate replaces its directory with a file) -> the lost record is BLIND
mk sabotage.sh 'rm -rf -- "${SABDIR:?}"; : > "$SABDIR"; printf "PASS sabotage\n"; exit 0'
reg "$tmpd/r-sab.tsv" "ZZ-SAB:$tmpd/sabotage.sh"
mkdir -p "$tmpd/sab"
SABDIR="$tmpd/sab" run "$tmpd/r-sab.tsv" --timing-store "$tmpd/sab/s.jsonl"
expect_eq "T4b mid-run store loss -> BLIND exit 2, not PASS" "$RC" "2"
case "$OUT" in *'store_fail=1'*) ok "T4b store_fail=1 reported" ;; *) bad "T4b store_fail not reported: $(printf '%s' "$OUT" | grep SWEEP-RESULT)" ;; esac

# ── T5 ────────────────────────────────────────────────────────────────────
rm -f -- "${STORE:?}"
run "$tmpd/r1.tsv" --timing-store "$STORE"
run "$tmpd/r-hang.tsv" --timeout 1 --timing-store "$STORE"
rep="$(bash "$REPORT" --store "$STORE" --top 2 2>&1)"; rrc=$?
expect_eq "T5 report exit on a populated store" "$rrc" "0"
case "$rep" in *ZZ-HANG*) ok "T5 slowest list names the hanging gate" ;; *) bad "T5 slowest list misses ZZ-HANG: $rep" ;; esac
case "$rep" in *TIMEOUT*) ok "T5 report shows the TIMEOUT count" ;; *) bad "T5 report hides TIMEOUT" ;; esac
case "$rep" in *untiered*) ok "T5 per-tier totals present" ;; *) bad "T5 no per-tier totals: $rep" ;; esac
first="$(printf '%s\n' "$rep" | awk '/^SLOWEST\|/{print $0; exit}' | cut -d'|' -f3)"
expect_eq "T5 the slowest entry is first" "$first" "ZZ-HANG"
bash "$REPORT" --store "$tmpd/none.jsonl" >/dev/null 2>&1; expect_eq "T5 absent store -> exit 2 (not an empty success)" "$?" "2"
: > "$tmpd/empty.jsonl"; bash "$REPORT" --store "$tmpd/empty.jsonl" >/dev/null 2>&1; expect_eq "T5 empty store -> exit 2" "$?" "2"

# ── T6: the --timeout input class (C1/I1/M5) ──────────────────────────────
mk termproof2.sh 'trap "" TERM; sleep 20; exit 0'
reg "$tmpd/r-c1.tsv" "ZZ-TERM:$tmpd/termproof2.sh" "ZZ-FAILING:$tmpd/failing.sh"
for v in 1.5 08 1e2 "" -1 0 99999999 "1 " 2s 0x10 +3; do
    run "$tmpd/r-c1.tsv" --timeout "$v" --timing-store off
    expect_eq "T6 --timeout [$v] is a usage error (exit 4)" "$RC" "4"
    case "$OUT" in *'SWEEP|'*|*'SWEEP-RESULT|PASS'*) bad "T6 [$v] ran checks / reported PASS: $(printf '%s' "$OUT" | head -2)" ;; *) ok "T6 [$v] ran no check" ;; esac
done
rm -f -- "${STORE:?}"
reg "$tmpd/r-ok.tsv" "ZZ-FAST:$tmpd/fast.sh"
run "$tmpd/r-ok.tsv" --timeout 77 --timing-store "$STORE"
expect_eq "T6 a plain integer is accepted (exit 0)" "$RC" "0"
expect_eq "T6 stored timeout_s equals the given value" "$(jq_py 'import json,sys;print(json.loads(open(sys.argv[1]).readline())["timeout_s"])')" "77"

# ── T7: default store location and read-only roots (I2) ─────────────────────
mkdir -p "$tmpd/ro_root"; chmod 555 "$tmpd/ro_root"
HOME="$tmpd/home7" ; mkdir -p "$HOME"
REPROOT="$(cd "$(dirname "$REPORT")/../.." && pwd)"   # the report derives its default store from ITS root
OUT="$(bash "$SWEEP" --root "$REPROOT" --registry "$tmpd/r-ok.tsv" --quiet 2>&1 </dev/null)"; RC=$?
expect_eq "T7 default store: PASS exit 0" "$RC" "0"
nf="$(find "$HOME/.local/state/helix-constitution/gate_timing" -name '*.jsonl' 2>/dev/null | wc -l)"
expect_eq "T7 one default store file under the per-user state dir" "$nf" "1"
[ -e "$REPROOT/.gate_timing" ] && bad "T7 the swept root gained .gate_timing/" || ok "T7 nothing written inside the swept root"
if [ "$(id -u)" -ne 0 ]; then
    OUT="$(bash "$SWEEP" --root "$tmpd/ro_root" --registry "$tmpd/r-ok.tsv" --quiet 2>&1 </dev/null)"; RC=$?
    expect_eq "T7 read-only root with the default store: still PASS, not BLIND" "$RC" "0"
    [ -z "$(ls -A "$tmpd/ro_root")" ] && ok "T7 the read-only root stayed empty" || bad "T7 something was written into the read-only root"
else ok "T7 read-only root case skipped (running as root; honest SKIP)"; fi
chmod 755 "$tmpd/ro_root"
HOME=/nonexistent_home_for_test
run "$tmpd/r-ok.tsv"
expect_eq "T7 no usable state dir: store off, verdict unaffected (exit 0)" "$RC" "0"
case "$OUT" in *'timing store off'*) ok "T7 the NOTE says the store is off" ;; *) bad "T7 no NOTE about the off store: $OUT" ;; esac
HOME="$tmpd/home"
rep="$(HOME="$tmpd/home7" bash "$REPORT" 2>&1)"; expect_eq "T7 report with no --store finds the default store" "$?" "0"
case "$rep" in *'REPORT|records=1|'*) ok "T7 report read the default store" ;; *) bad "T7 report output: $rep" ;; esac

# ── T8: tier honesty, escaping, fields (I9, M4) ─────────────────────────────
mkdir -p "$tmpd/tr/config" "$tmpd/tr/gates"
printf '#!/usr/bin/env bash\necho PASS\n' > "$tmpd/tr/gates/own.sh"; cp "$tmpd/tr/gates/own.sh" "$tmpd/tr/gates/paired_only.sh"; cp "$tmpd/tr/gates/own.sh" "$tmpd/tr/gates/excl.sh"
cp "$tmpd/tr/gates/own.sh" "$tmpd/tr/gates/q\"b\\s.sh"
printf 'gates/own.sh\tsh\tentry\theavy\tbash\t-\tauto\ngates/paired_test.sh\tsh\tentry\theavy\tbash\t-\tauto\ngates/excl.sh\tsh\texcluded\t-\t-\t-\treason\n' > "$tmpd/tr/config/full_suite_manifest.tsv"
printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\nZZ-OWN\tx\tgate\tgates/own.sh\t-\tn\t-\nZZ-PAIRED\tx\tgate\tgates/paired_only.sh\tgates/paired_test.sh\tn\t-\nZZ-EXCL\tx\tgate\tgates/excl.sh\t-\tn\t-\nZZ-QUOTE\tx\tgate\tgates/q"b\\s.sh\t-\tn\t-\n' > "$tmpd/tr.tsv"
rm -f -- "${STORE:?}"
OUT="$(bash "$SWEEP" --root "$tmpd/tr" --registry "$tmpd/tr.tsv" --quiet --timing-store "$STORE" 2>&1 </dev/null)"; RC=$?
expect_eq "T8 four fixture gates pass" "$RC" "0"
tiers="$(jq_py 'import json,sys
m={json.loads(l)["check_id"]:json.loads(l) for l in open(sys.argv[1])}
print(m["ZZ-OWN"]["tier"],m["ZZ-PAIRED"]["tier"],m["ZZ-EXCL"]["tier"],m["ZZ-QUOTE"]["runner"])' 2>&1)"
expect_eq "T8 own entry row -> heavy; paired test's tier NOT borrowed; excluded '-' -> untiered; quote/backslash survive escaping" "$tiers" 'heavy untiered untiered gates/q"b\s.sh'
esc="$(bash -c '. "$1"; printf "{\"a\":\"%s\"}" "$(gts_json_escape "$2")"' _ "$SWEEP_DIR/lib/gate_timing_store.sh" $'t\tab\x01"q\\' | python3 -I -c 'import json,sys;print(json.loads(sys.stdin.read())["a"].encode("unicode_escape").decode())')"
expect_eq "T8 control characters are escaped, not deleted" "$esc" 't\tab\x01"q\\'
bash -c '. "$1"; gts_append /dev/null a b c d e 1.5 2 3 h' _ "$SWEEP_DIR/lib/gate_timing_store.sh" 2>/dev/null; expect_eq "T8 gts_append refuses non-numeric rc (no printf guess)" "$?" "1"

# ── T9: builtin path (RM01, RM02, RM11) via a copied runner + stub audits library ──
mkdir -p "$tmpd/bi/scripts/lib" "$tmpd/bi/config"
cp "$SWEEP" "$tmpd/bi/scripts/"; cp "$SWEEP_DIR/lib/gate_timing_store.sh" "$tmpd/bi/scripts/lib/"
cat > "$tmpd/bi/scripts/lib/constitution_rule_audits.sh" <<'STUB'
#!/usr/bin/env bash
case "${1:-}" in
    hang)    sleep 20; exit 0 ;;
    termproof) trap '' TERM; sleep 20; exit 0 ;;
    readstdin) cat >/dev/null; echo "PASS readstdin ended"; exit 0 ;;
    sigmask) m="$(awk '/^SigIgn/{print $2}' /proc/$$/status)"; if [ $(( 0x$m & 2 )) -eq 0 ]; then echo "PASS INT not ignored"; exit 0; else echo "FAIL INT ignored"; exit 1; fi ;;
    *)       echo "PASS $1"; exit 0 ;;
esac
STUB
bsweep="$tmpd/bi/scripts/verify-all-constitution-rules.sh"
printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\nBI-HANG\t§t\tbuiltin\thang\t-\tn\t-\n' > "$tmpd/bi-hang.tsv"
printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\nBI-TERM\t§t\tbuiltin\ttermproof\t-\tn\t-\n' > "$tmpd/bi-term.tsv"
t0=$(date +%s); OUT="$(bash "$bsweep" --root "$tmpd/bi" --registry "$tmpd/bi-hang.tsv" --quiet --timeout 1 --timing-store off 2>&1 </dev/null)"; RC=$?; WALL=$(( $(date +%s) - t0 ))
expect_eq "T9 hanging builtin -> exit 1" "$RC" "1"
case "$OUT" in *'BI-HANG|TIMEOUT|'*) ok "T9 hanging builtin reads TIMEOUT" ;; *) bad "T9 builtin verdict: $(printf '%s' "$OUT" | head -2)" ;; esac
[ "$WALL" -le 10 ] && ok "T9 builtin hang bounded (${WALL}s)" || bad "T9 builtin hang took ${WALL}s"
t0=$(date +%s); OUT="$(bash "$bsweep" --root "$tmpd/bi" --registry "$tmpd/bi-term.tsv" --quiet --timeout 1 --timing-store off 2>&1 </dev/null)"; RC=$?; WALL=$(( $(date +%s) - t0 ))
case "$OUT" in *'BI-TERM|TIMEOUT|'*) ok "T9 TERM-ignoring builtin killed after the grace period -> TIMEOUT" ;; *) bad "T9 TERM-proof builtin: $(printf '%s' "$OUT" | head -2)" ;; esac
[ "$WALL" -le 12 ] && ok "T9 TERM-proof builtin bounded (${WALL}s)" || bad "T9 TERM-proof builtin took ${WALL}s (kill-after missing?)"
# stdin: the registry loop reads the registry on its stdin, so a check that inherits it and reads
# stdin swallows the remaining rows (RM02/RM03). Both kinds must keep every later row running.
printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\nBI-STDIN\t§t\tbuiltin\treadstdin\t-\tn\t-\nBI-NEXT\t§t\tbuiltin\tnext\t-\tn\t-\n' > "$tmpd/bi-stdin.tsv"
OUT="$(bash "$bsweep" --root "$tmpd/bi" --registry "$tmpd/bi-stdin.tsv" --quiet --timing-store off 2>&1 </dev/null)"; RC=$?
case "$OUT" in *'SWEEP|BI-NEXT|PASS|'*) ok "T9 a builtin reading stdin did not swallow the next registry row" ;; *) bad "T9 builtin swallowed the registry: $(printf '%s' "$OUT" | head -3)" ;; esac
expect_eq "T9 both builtin rows ran: exit 0" "$RC" "0"
mk stdinreader.sh 'cat >/dev/null; echo "PASS stdin ended"; exit 0'
reg "$tmpd/r-stdin.tsv" "ZZ-STDIN:$tmpd/stdinreader.sh" "ZZ-FAST:$tmpd/fast.sh"
run "$tmpd/r-stdin.tsv" --timing-store off
case "$OUT" in *'SWEEP|ZZ-FAST|PASS|'*) ok "T9 a gate reading stdin did not swallow the next registry row" ;; *) bad "T9 gate swallowed the registry: $(printf '%s' "$OUT" | head -3)" ;; esac
expect_eq "T9 both gate rows ran: exit 0" "$RC" "0"

# ── T10: report fail-closed (I6) and worst verdict (RM08/RM10) ──────────────
good='{"ts":"t","check_id":"A","kind":"gate","runner":"r","tier":"untiered","verdict":"PASS","rc":0,"wall_ms":5,"timeout_s":9,"head":"h"}'
slow='{"ts":"t","check_id":"B","kind":"gate","runner":"r","tier":"heavy","verdict":"TIMEOUT","rc":124,"wall_ms":900000,"timeout_s":900,"head":"h"}'
rcase() { # <label> <printf-format-of-file>
    printf "$2" "${@:3}" > "$tmpd/m.jsonl"
    rep="$(bash "$REPORT" --store "$tmpd/m.jsonl" 2>&1)"; rrc=$?
    expect_eq "T10 $1 -> exit 2 (BLIND)" "$rrc" "2"
    case "$rep" in *SLOWEST*) bad "T10 $1 still ranked records: $rep" ;; *) ok "T10 $1 ranked nothing" ;; esac
}
rcase "truncated TIMEOUT line" '%s\n%s' "$good" "${slow:0:60}"; 
printf '%s\n%s' "$good" "${slow:0:60}" > "$tmpd/m.jsonl"; rep="$(bash "$REPORT" --store "$tmpd/m.jsonl" 2>&1)"
case "$rep" in *'BAD|line=2|'*) ok "T10 the malformed line is named" ;; *) bad "T10 no BAD line: $rep" ;; esac
rcase "invalid UTF-8" '%s\n\377\376\n' "$good"
rcase "null verdict" '%s\n{"check_id":"X","tier":"t","verdict":null,"wall_ms":1}\n' "$good"
rcase "scalar JSON line" '%s\n5\n' "$good"
rcase "boolean wall_ms" '%s\n{"check_id":"X","tier":"t","verdict":"PASS","wall_ms":true}\n' "$good"
rcase "unhashable check_id" '%s\n{"check_id":["a"],"tier":"t","verdict":"PASS","wall_ms":1}\n' "$good"
rcase "negative wall_ms" '%s\n{"check_id":"X","tier":"t","verdict":"PASS","wall_ms":-3}\n' "$good"
good2='{"ts":"t","check_id":"A","kind":"gate","runner":"r","tier":"untiered","verdict":"PASS","rc":0,"wall_ms":7,"timeout_s":9,"head":"h"}'
printf '%s\n%s\n%s\n' "$good" "$slow" "$good2" > "$tmpd/m.jsonl"
rep="$(bash "$REPORT" --store "$tmpd/m.jsonl" 2>&1)"; rrc=$?
expect_eq "T10 a fully valid store reports (exit 0)" "$rrc" "0"
good3='{"ts":"t","check_id":"A","kind":"gate","runner":"r","tier":"untiered","verdict":"TIMEOUT","rc":124,"wall_ms":9,"timeout_s":9,"head":"h"}'
printf '%s\n%s\n' "$good" "$good3" > "$tmpd/m.jsonl"
w="$(bash "$REPORT" --store "$tmpd/m.jsonl" 2>&1 | awk -F'|' '/^SLOWEST\|/{print $7}')"
expect_eq "T10 worst verdict of an id is the worst, not the best" "$w" "TIMEOUT"
sort_ok="$(printf '%s\n%s\n' "$good" "$slow" > "$tmpd/m.jsonl"; bash "$REPORT" --store "$tmpd/m.jsonl" 2>&1 | awk -F'|' '/^SLOWEST\|1\|/{print $3}')"
expect_eq "T10 slowest first" "$sort_ok" "B"

# ── T11: 124/137 only count as TIMEOUT when the budget really elapsed (M1, RM07) ──
mk inner124.sh 'timeout 0.2 sleep 5; exit $?'
mk selfkill.sh 'kill -KILL $$'
reg "$tmpd/r-i124.tsv" "ZZ-INNER:$tmpd/inner124.sh" ; reg "$tmpd/r-sk.tsv" "ZZ-SELFKILL:$tmpd/selfkill.sh"
run "$tmpd/r-i124.tsv" --timeout 30 --timing-store off
case "$OUT" in *'ZZ-INNER|FAIL|'*) ok "T11 a gate's own inner timeout (124 after 0.2 s) is FAIL, not TIMEOUT" ;; *) bad "T11 inner 124: $(printf '%s' "$OUT" | head -2)" ;; esac
run "$tmpd/r-sk.tsv" --timeout 30 --timing-store off
case "$OUT" in *'ZZ-SELFKILL|FAIL|137'*) ok "T11 a SIGKILLed gate (137 at once) is FAIL, not TIMEOUT" ;; *) bad "T11 self-kill: $(printf '%s' "$OUT" | head -2)" ;; esac

# ── T11b: FAIL outranks a lost record (RM04) ────────────────────────────────
mkdir -p "$tmpd/sab2"
reg "$tmpd/r-sab2.tsv" "ZZ-SAB:$tmpd/sabotage.sh" "ZZ-FAILING:$tmpd/failing.sh"
SABDIR="$tmpd/sab2" run "$tmpd/r-sab2.tsv" --timing-store "$tmpd/sab2/s.jsonl"
expect_eq "T11b a FAIL plus a lost record is FAIL (exit 1), not BLIND" "$RC" "1"

# ── T12: GNU timeout vs uutils (the host default may be either) ─────────────
gt="$(command -v gnutimeout 2>/dev/null || true)"
if [ -n "$gt" ] && [ -x "$gt" ]; then
    mkdir -p "$tmpd/gnubin"; ln -sf "$gt" "$tmpd/gnubin/timeout"
    "$tmpd/gnubin/timeout" --version 2>&1 | head -1 | grep -q 'GNU coreutils' && gnu=1 || gnu=0
    if [ "$gnu" -eq 1 ]; then
        PATH="$tmpd/gnubin:$PATH" run "$tmpd/r-hang.tsv" --timeout 1 --timing-store off
        case "$OUT" in *'ZZ-HANG|TIMEOUT|'*) ok "T12 GNU timeout: hang -> TIMEOUT" ;; *) bad "T12 GNU hang: $(printf '%s' "$OUT" | head -2)" ;; esac
        PATH="$tmpd/gnubin:$PATH" run "$tmpd/r-term.tsv" --timeout 1 --timing-store off
        case "$OUT" in *'ZZ-TERM|TIMEOUT|'*) ok "T12 GNU timeout: TERM-ignoring -> TIMEOUT" ;; *) bad "T12 GNU term: $(printf '%s' "$OUT" | head -2)" ;; esac
    else ok "T12 SKIPPED (gnutimeout is not GNU coreutils here; honest SKIP, not a pass of the GNU path)"; fi
else ok "T12 SKIPPED (no gnutimeout on this host; honest SKIP, not a pass of the GNU path)"; fi

# ── T13: concurrent sweeps on one store, no torn or lost record ─────────────
{ printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\n'; i=0; while [ $i -lt 20 ]; do printf 'ZZ-C%02d\t§t\tgate\t%s\t-\tn\t-\n' "$i" "$tmpd/fast.sh"; i=$((i + 1)); done; } > "$tmpd/r-many.tsv"
rm -f -- "${STORE:?}"
pids=""; for k in 1 2 3 4; do bash "$SWEEP" --root "$ROOT" --registry "$tmpd/r-many.tsv" --quiet --timing-store "$STORE" >/dev/null 2>&1 </dev/null & pids="$pids $!"; done
for pp in $pids; do wait "$pp"; done
expect_eq "T13 4 sweeps x 20 checks = 80 lines" "$(wc -l < "$STORE")" "80"
expect_eq "T13 every line is valid JSON" "$(python3 -I -c 'import json,sys;print(sum(1 for l in open(sys.argv[1]) if json.loads(l)))' "$STORE" 2>&1)" "80"

# ── T14: PASS needs every declared check to have run (GT-B1: RV01, RV02) ────
hdr14='check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\n'
{ printf "$hdr14"; printf 'ZZ-A\t§t\tgate\t%s\t-\tn\t-\n' "$tmpd/fast.sh"; printf 'ZZ-B\t§t\tgate\t%s\t-\tn\t-' "$tmpd/failing.sh"; } > "$tmpd/r-nonl.tsv"
run "$tmpd/r-nonl.tsv" --timing-store off
expect_eq "T14 unterminated last row (a FAILING gate) is RUN -> FAIL exit 1, never PASS" "$RC" "1"
case "$OUT" in *'SWEEP|ZZ-B|FAIL|'*) ok "T14 the unterminated last row ran and failed" ;; *) bad "T14 ZZ-B did not run: $(printf '%s' "$OUT" | head -3)" ;; esac
{ printf "$hdr14"; printf 'ZZ-A\t§t\tgate\t%s\t-\tn\t-\n' "$tmpd/fast.sh"; printf 'ZZ-E\t\tgate\t%s\t-\tn\t-\n' "$tmpd/failing.sh"; } > "$tmpd/r-emptycol.tsv"
run "$tmpd/r-emptycol.tsv" --timing-store off
expect_eq "T14 a row with an empty column (fields shift) -> BLIND exit 2, not PASS" "$RC" "2"

# T14b: two malformations that used to cancel out in a count comparison (round-2 GT-R2-1, RV3)
mkf() { printf '#!/usr/bin/env bash\necho "%s"; exit %s\n' "$2" "$3" > "$tmpd/$1"; }
{ printf "$hdr14"; printf 'ZZ-A\t§t\tgate\t\t%s\t-\tn\t-\n' "$tmpd/fast.sh"; printf 'ZZ-B\t§t\tgate\t%s\t-\tn\t-' "$tmpd/failing.sh"; } > "$tmpd/r-comp.tsv"
run "$tmpd/r-comp.tsv" --timing-store off
if [ "$RC" -ne 0 ] && case "$OUT" in *'SWEEP-RESULT|PASS'*) false ;; *) true ;; esac; then ok "T14b empty runner + unterminated FAILING row: not PASS (rc $RC)"; else bad "T14b compensating rows read as PASS: $(printf '%s' "$OUT" | head -3)"; fi
case "$OUT" in *'SWEEP|ZZ-B|FAIL|'*) ok "T14b the FAILING gate ran" ;; *) bad "T14b ZZ-B never ran" ;; esac
{ printf "$hdr14"; printf '\tZZ-C\tgate\tgate\t%s\t-\tn\t-\n' "$tmpd/fast.sh"; printf 'ZZ-B\t§t\tgate\t%s\t-\tn\t-' "$tmpd/failing.sh"; } > "$tmpd/r-comp2.tsv"
run "$tmpd/r-comp2.tsv" --timing-store off
if [ "$RC" -ne 0 ] && case "$OUT" in *'SWEEP-RESULT|PASS'*) false ;; *) true ;; esac; then ok "T14b shifted leading column + unterminated FAILING row: not PASS (rc $RC)"; else bad "T14b r-comp2 read as PASS: $(printf '%s' "$OUT" | head -3)"; fi
{ printf "$hdr14"; printf 'ZZ-A\t§t\tgate\t%s\t-\tn\t-\n' "$tmpd/fast.sh"; printf 'ZZ-R\t§t\tgate\t\t-\tn\t-\n'; } > "$tmpd/r-emptyrunner.tsv"
run "$tmpd/r-emptyrunner.tsv" --timing-store off
expect_eq "T14b a terminated registry with one empty-runner row -> BLIND exit 2, not PASS" "$RC" "2"
case "$OUT" in *'SWEEP|ZZ-R|BLIND|2|malformed registry row'*) ok "T14b the empty-runner row is reported as a malformed row" ;; *) bad "T14b no malformed-row line: $(printf '%s' "$OUT" | head -4)" ;; esac

# ── T15: a lost record outranks SKIP (GT-B1: RV04) ─────────────────────────
mkdir -p "$tmpd/sab3"
mk skip3.sh 'echo "SKIP c"; exit 3'
reg "$tmpd/r-sab3.tsv" "ZZ-SAB:$tmpd/sabotage.sh" "ZZ-SKIP:$tmpd/skip3.sh"
SABDIR="$tmpd/sab3" run "$tmpd/r-sab3.tsv" --timing-store "$tmpd/sab3/s.jsonl"
expect_eq "T15 SKIP plus a lost record -> BLIND exit 2 (not PARTIAL-SKIP 4)" "$RC" "2"

# ── T16: report refuses verdicts outside the closed set (GT-B6) ─────────────
printf '%s\n{"check_id":"U","tier":"t","verdict":"BOGUS","wall_ms":5}\n' "$good" > "$tmpd/m.jsonl"
rep="$(bash "$REPORT" --store "$tmpd/m.jsonl" 2>&1)"; rrc=$?
expect_eq "T16 an unknown verdict -> exit 2" "$rrc" "2"
case "$rep" in *'BAD|line=2|'*) ok "T16 the bad line is named" ;; *) bad "T16 no BAD line: $rep" ;; esac

# ── T17: the escape length cap (GT-B5: RV07) ────────────────────────────────
long="$(printf 'L%.0s' $(seq 1 300))"
bash -c '. "$1"; gts_append "$2" "$3" gate r untiered PASS 0 1 600 h' _ "$SWEEP_DIR/lib/gate_timing_store.sh" "$tmpd/len.jsonl" "$long"
expect_eq "T17 a 300-character id is stored capped at 200" "$(python3 -I -c 'import json,sys; print(len(json.loads(open(sys.argv[1]).readline())["check_id"]))' "$tmpd/len.jsonl")" "200"

# ── T18: a TIMEOUT kills what the check left in its process group (GT-B3) ────
# the gate exits on TERM, its background child ignores TERM; timeout(1) returns when the gate is gone
mk survivor.sh '( trap "" TERM; exec sleep 40 ) & echo $! > "${PIDF:?}"; sleep 40'
reg "$tmpd/r-surv.tsv" "ZZ-SURV:$tmpd/survivor.sh"
export PIDF="$tmpd/surv.pid"; rm -f -- "${PIDF:?}"
run "$tmpd/r-surv.tsv" --timeout 1 --timing-store off
spid="$(cat "$PIDF" 2>/dev/null)"
case "$OUT" in *'ZZ-SURV|TIMEOUT|'*) ok "T18 the gate reads TIMEOUT" ;; *) bad "T18 verdict: $(printf '%s' "$OUT" | head -2)" ;; esac
case "$OUT" in *'NOTE ZZ-SURV exceeded 1s'*) ok "T18 a NOTE names the timed-out check" ;; *) bad "T18 no NOTE: $(printf '%s' "$OUT" | head -3)" ;; esac
sleep 1
if [ -n "$spid" ] && [ "$spid" -gt 1 ] 2>/dev/null; then
    if kill -0 "$spid" 2>/dev/null; then bad "T18 the TERM-ignoring grandchild ($spid) survived the sweep"; kill -KILL "$spid" 2>/dev/null; else ok "T18 the TERM-ignoring grandchild was killed"; fi
else bad "T18 no grandchild pid recorded ($spid)"; fi
unset PIDF

# ── T19: reap_group never signals pgid <= 1, the sweep's own group, or non-numbers (§11.4.263) ──
fn="$(sed -n '/^reap_group() {/,/^}/p' "$SWEEP")"
[ -n "$fn" ] || bad "T19 reap_group not found in the sweep"
rg_calls() { # <pgid> <self-pgid> -> prints the kill calls made
    bash -c 'calls=""; kill() { printf "%s " "$*"; }; SELF_PGID="$2"; '"$fn"'; reap_group "$1"; echo "rc=$?"' _ "$1" "$2"
}
for bad_id in "" 0 1 abc -5 "1 2" 4242; do
    r="$(rg_calls "$bad_id" 4242)"
    case "$r" in *KILL*) bad "T19 reap_group [$bad_id] signalled: $r" ;; *) ok "T19 reap_group [$bad_id] sends no signal" ;; esac
done
r="$(rg_calls 999999 4242)"
case "$r" in *'-KILL -- -999999'*) ok "T19 a valid foreign pgid is signalled (positive control)" ;; *) bad "T19 positive control failed: $r" ;; esac
r="$(rg_calls 999999 "")"
case "$r" in *KILL*) bad "T19 unknown own pgid still signalled: $r" ;; *) ok "T19 unknown own pgid -> no signal" ;; esac

# ── T20: a declared count that cannot be computed is BLIND (GT-B1 numeric guard) ─
# fault injection: an awk wrapper that answers garbage for the declared-count call only (-v only=...)
mkdir -p "$tmpd/awkbin"; realawk="$(command -v awk)"
printf '#!/bin/bash\ncase "$*" in *"only="*) echo garbage; exit 0 ;; esac\nexec %s "$@"\n' "$realawk" > "$tmpd/awkbin/awk"; chmod +x "$tmpd/awkbin/awk"
PATH="$tmpd/awkbin:$PATH" run "$tmpd/r-ok.tsv" --timing-store off
expect_eq "T20 a non-numeric declared count -> BLIND exit 2, not PASS" "$RC" "2"
case "$OUT" in *'declared check count could not be computed'*) ok "T20 the message names the cause" ;; *) bad "T20 message: $(printf '%s' "$OUT" | head -3)" ;; esac

mk skip3b.sh 'echo "SKIP c"; exit 3'
{ printf "$hdr14"; printf 'ZZ-S\t§t\tgate\t%s\t-\tn\t-\n' "$tmpd/skip3b.sh"; printf 'ZZ-R\t§t\tgate\t\t-\tn\t-\n'; } > "$tmpd/r-skipbad.tsv"
run "$tmpd/r-skipbad.tsv" --timing-store off
expect_eq "T14b a SKIP plus a malformed row -> BLIND exit 2, not PARTIAL-SKIP 4" "$RC" "2"

# ── T14c: the loop and the declared set disagree (a check that edits the registry snapshot) ──
# Fault injection: a check finds the sweep's snapshot (same TMPDIR) and (1) appends a further row = MORE ran
# than declared, (2) rewrites a later row's id in place = same count, different ids. Both must be BLIND.
mk cmore.sh 'for f in "${TMPDIR:?}"/tmp.*/registry.snap; do [ -f "$f" ] && [ ! -e "$f.done" ] && : > "$f.done" && printf "OK\037ZZ-X\037§t\037gate\037%s\037-\037n\037-\037.\n" "'"$tmpd"'/fast.sh" >> "$f"; done; echo "PASS ok"; exit 0'
reg "$tmpd/r-more.tsv" "ZZ-A:$tmpd/cmore.sh" "ZZ-B:$tmpd/fast.sh"
TMPDIR="$tmpd" run "$tmpd/r-more.tsv" --timing-store off
expect_eq "T14c more checks ran than declared -> BLIND exit 2" "$RC" "2"
case "$OUT" in *'the ids that ran differ'*) bad "T14c count mismatch reported as an id mismatch" ;; *'3 check(s) ran of 2 declared'*) ok "T14c the count mismatch is named (and is not the id-set message)" ;; *) bad "T14c message: $(printf '%s' "$OUT" | tail -4 | tr '\n' ' ')" ;; esac
mk cswap.sh 'for f in "${TMPDIR:?}"/tmp.*/registry.snap; do [ -f "$f" ] && python3 -I -c "import sys; p=sys.argv[1]; b=open(p,\"rb\").read(); open(p,\"wb\").write(b.replace(b\"ZZ-B\",b\"ZZ-Q\"))" "$f"; done; echo "PASS ok"; exit 0'
reg "$tmpd/r-swap.tsv" "ZZ-A:$tmpd/cswap.sh" "ZZ-B:$tmpd/fast.sh"
TMPDIR="$tmpd" run "$tmpd/r-swap.tsv" --timing-store off
expect_eq "T14c same count but different ids -> BLIND exit 2" "$RC" "2"
case "$OUT" in *'the ids that ran differ from the declared ids'*) ok "T14c the id mismatch is named" ;; *) bad "T14c id message: $(printf '%s' "$OUT" | tail -4 | tr '\n' ' ')" ;; esac

# ── T21: checks must not start with SIGINT ignored (GT-R2-2) ─────────────────
mk sigign.sh 'python3 -I -c "import subprocess,signal,sys; p=subprocess.Popen([\"sleep\",\"5\"]); p.send_signal(signal.SIGINT); sys.exit(0 if p.wait()==-signal.SIGINT else 1)"; r=$?; [ "$r" -eq 0 ] && echo "PASS child took SIGINT" || echo "FAIL child ignored SIGINT"; exit "$r"'
reg "$tmpd/r-sigign.tsv" "ZZ-SIGIGN:$tmpd/sigign.sh"
run_dfl "$tmpd/r-sigign.tsv" --timing-store off
expect_eq "T21 a gate that SIGINTs its own child PASSes (as on main)" "$RC" "0"
mk sigmask.sh 'm="$(awk "/^SigIgn/{print \$2}" /proc/$$/status)"; if [ $(( 0x$m & 2 )) -eq 0 ]; then echo "PASS INT not ignored ($m)"; exit 0; else echo "FAIL INT ignored ($m)"; exit 1; fi'
reg "$tmpd/r-sigmask.tsv" "ZZ-SIGMASK:$tmpd/sigmask.sh"
run_dfl "$tmpd/r-sigmask.tsv" --timing-store off
expect_eq "T21 the check's SigIgn mask does not include SIGINT" "$RC" "0"

# ── T22: INT and TERM to the sweep reap the running check and exit 130 (GT-R2-4) ──
mk longcheck.sh 'echo $$ > "${PIDF:?}"; sleep 60; exit 0'
reg "$tmpd/r-long.tsv" "ZZ-LONG:$tmpd/longcheck.sh"
for sig in INT TERM; do
    export PIDF="$tmpd/long.pid"; rm -f -- "${PIDF:?}"
    res="$(python3 -I - "$SWEEP" "$ROOT" "$tmpd/r-long.tsv" "$sig" "$PIDF" <<'PY'
import os, signal, subprocess, sys, time
sweep, root, reg, sig, pidf = sys.argv[1:6]
p = subprocess.Popen(["bash", sweep, "--root", root, "--registry", reg, "--quiet", "--timing-store", "off"],
                     stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                     preexec_fn=lambda: signal.signal(signal.SIGINT, signal.SIG_DFL))
for _ in range(100):
    if os.path.exists(pidf) and open(pidf).read().strip(): break
    time.sleep(0.1)
cpid = int(open(pidf).read().strip()) if os.path.exists(pidf) else 0
time.sleep(0.5)
p.send_signal(getattr(signal, "SIG" + sig))
try:
    rc = p.wait(timeout=20)
except subprocess.TimeoutExpired:
    p.kill(); rc = -999
time.sleep(1)
alive = 1
try:
    os.kill(cpid, 0)
except OSError:
    alive = 0
if alive and cpid > 1:
    os.kill(cpid, 9)
print("rc=%d check_alive=%d" % (rc, alive))
PY
)"
    expect_eq "T22 $sig to the sweep: exit 130, the check is gone" "$res" "rc=130 check_alive=0"
done
unset PIDF

# ── T23: a cut-short registry snapshot is never a PASS (GT-R3-1) ──────────────
# 16 passing rows whose snapshot records are exactly 64 bytes, then one FAILING row; the sweep runs under
# `ulimit -f 1` (the snapshot is cut at 1024 bytes). The failing row must not be lost into a PASS.
printf '#!/usr/bin/env bash\necho "PASS fast"; exit 0\n' > "$tmpd/f.sh"; printf '#!/usr/bin/env bash\necho "FAIL: failing"; exit 1\n' > "$tmpd/x.sh"
{ printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\n'
  for i in $(seq -w 1 16); do printf 'P%s%s\t§t\tgate\t%s\t-\tn\t-\n' "$i" "$(printf 'p%.0s' $(seq 1 35))" "f.sh"; done
  printf 'ZZ-LAST%s\t§t\tgate\t%s\t-\tn\t-\n' "$(printf 'q%.0s' $(seq 1 24))" "x.sh"; } > "$tmpd/r-trunc.tsv"
for n in 1 2 3; do
    OUT="$( ( ulimit -f 1; bash "$SWEEP" --root "$tmpd" --registry "$tmpd/r-trunc.tsv" --quiet --timing-store off 2>&1 </dev/null ) )"; RC=$?
    if [ "$RC" -ne 0 ] && case "$OUT" in *'SWEEP-RESULT|PASS'*) false ;; *) true ;; esac; then ok "T23 snapshot cut by ulimit -f 1 is not PASS (run $n, rc $RC)"; else bad "T23 truncated snapshot read as PASS (run $n): $(printf '%s' "$OUT" | tail -2)"; fi
done
# an awk that exits 2 after one row (fault injection; the registry's last row fails)
printf '#!/bin/bash\ncase "$*" in *"only="*) %s "$@" | head -n 1; exit 2 ;; esac\nexec %s "$@"\n' "$realawk" "$realawk" > "$tmpd/awkbin/awk"; chmod +x "$tmpd/awkbin/awk"
reg "$tmpd/r-awk2.tsv" "ZZ-A:$tmpd/fast.sh" "ZZ-B:$tmpd/failing.sh"
PATH="$tmpd/awkbin:$PATH" run "$tmpd/r-awk2.tsv" --timing-store off
expect_eq "T23 an awk that fails partway -> BLIND exit 2, not PASS" "$RC" "2"

# an awk that exits 0 but loses the end marker of the last record (a cut inside the record)
printf '#!/bin/bash\ncase "$*" in *"only="*) %s "$@" | sed '"'"'$ s/\x1f\.$//'"'"'; exit 0 ;; esac\nexec %s "$@"\n' "$realawk" "$realawk" > "$tmpd/awkbin/awk"; chmod +x "$tmpd/awkbin/awk"
PATH="$tmpd/awkbin:$PATH" run "$tmpd/r-awk2.tsv" --timing-store off
expect_eq "T23 a snapshot record without its end marker -> BLIND exit 2 (the cut record is not run)" "$RC" "2"
case "$OUT" in *'SWEEP|ZZ-B|FAIL|'*) bad "T23 the cut record was run" ;; *) ok "T23 the cut record did not run" ;; esac

# ── T24: environment must not steer the sweep (GT-R3-2) ──────────────────────
# a sentinel in its own session; LAST_PGID exported with its pgid; TERM shortly after start. It must survive.
mk longcheck2.sh 'sleep 30; exit 0'
reg "$tmpd/r-long2.tsv" "ZZ-LONG2:$tmpd/longcheck2.sh"
res24="$(python3 -I - "$SWEEP" "$ROOT" "$tmpd/r-long2.tsv" <<'PY'
import os, signal, subprocess, sys, time
sweep, root, reg = sys.argv[1:4]
out = []
for delay in (0.02, 0.03, 0.02, 0.03, 0.025):
    s = subprocess.Popen(["sleep", "40"], start_new_session=True)
    env = dict(os.environ, LAST_PGID=str(s.pid))
    p = subprocess.Popen(["bash", sweep, "--root", root, "--registry", reg, "--quiet", "--timing-store", "off"], env=env,
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         preexec_fn=lambda: signal.signal(signal.SIGINT, signal.SIG_DFL))
    # signal the moment the sweep has installed its TERM handler (SigCgt bit 14), before its first check starts
    t_end = time.time() + 10
    while time.time() < t_end:
        try:
            m = [l for l in open("/proc/%d/status" % p.pid) if l.startswith("SigCgt")][0].split()[1]
        except Exception:
            m = "0"
        if int(m, 16) & 0x4000: break
        time.sleep(0.001)
    time.sleep(delay / 10)
    p.send_signal(signal.SIGTERM)
    try: p.wait(timeout=20)
    except subprocess.TimeoutExpired: p.kill(); p.wait()
    time.sleep(0.3)
    out.append("alive" if s.poll() is None else "KILLED")
    if s.poll() is None: s.kill(); s.wait()
print(" ".join(out))
PY
)"
expect_eq "T24 an inherited LAST_PGID is never signalled (5 runs)" "$res24" "alive alive alive alive alive"
mk okq.sh 'echo "PASS q"; exit 0'
reg "$tmpd/r-lo.tsv" "ZZ-LO:$tmpd/okq.sh"
OUT="$(LIST_ONLY=1 bash "$SWEEP" --root "$ROOT" --registry "$tmpd/r-lo.tsv" --quiet --timing-store off 2>&1 </dev/null)"; RC=$?
case "$OUT" in *'SWEEP|ZZ-LO|PASS|'*) ok "T24 an exported LIST_ONLY=1 does not skip the checks" ;; *) bad "T24 LIST_ONLY steered the sweep: $(printf '%s' "$OUT" | head -3)" ;; esac
# --list still works
OUT="$(bash "$SWEEP" --root "$ROOT" --registry "$tmpd/r-lo.tsv" --list 2>&1 </dev/null)"
expect_eq "T24 --list still lists the ids" "$OUT" "ZZ-LO"

# ── T25: reviewer mutants RV8 / RV9 (GT-R3-3) ──────────────────────────────────
# RV8: the builtin path starts checks with SIGINT at its default too
printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\nBI-SIG\t§t\tbuiltin\tsigmask\t-\tn\t-\n' > "$tmpd/bi-sig.tsv"
DFL_SWEEP="$bsweep" DFL_ROOT="$tmpd/bi" run_dfl "$tmpd/bi-sig.tsv" --timing-store off
expect_eq "T25 builtin check does not start with SIGINT ignored" "$RC" "0"
# RV9: --only must not hide a malformed row with an empty id (it cannot be matched by id)
{ printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\n'; printf 'ZZ-A\t§t\tgate\t%s\t-\tn\t-\n' "$tmpd/fast.sh"; printf '\t§t\tgate\t%s\t-\tn\t-\n' "$tmpd/fast.sh"; } > "$tmpd/r-onlybad.tsv"
run "$tmpd/r-onlybad.tsv" --only ZZ-A --timing-store off
expect_eq "T25 --only plus a malformed empty-id row -> BLIND exit 2" "$RC" "2"

printf '\nRESULT tests=%d failures=%d\n' "$total" "$fail"
[ "$fail" -eq 0 ] || exit 1
exit 0

