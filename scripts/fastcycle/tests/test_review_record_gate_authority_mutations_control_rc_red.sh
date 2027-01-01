#!/usr/bin/env bash
# =============================================================================
# test_review_record_gate_authority_mutations_control_rc_red.sh -- RED-first
# guard for the runner test_review_record_gate_authority_mutations.sh: when the
# control ledger ($S/control.rc) is missing (a timeout kill deleted the scratch
# dir, or the control never ran), run_suites must REFUSE -- non-zero status and
# a clear message naming control.rc -- instead of reading an empty control
# status, declaring every suite "differs" and logging a bogus KILLED.
#
# Cases:
#   CR1  run_suites with no control.rc exits non-zero and names control.rc.
#   CR2  run_suites with no control.rc prints nothing on stdout (no bogus
#        "KILLED-by" text the caller would take for a kill).
#   CR3  control case: with a valid control.rc and an equal status run_suites
#        prints nothing and exits 0 (the refusal is not a blanket failure).
#   CR4  control case: a differing status is still reported (a kill still works).
#   CR5  the runner's main loop checks run_suites' exit status (the command
#        substitution would otherwise swallow the refusal).
#   CR6  a ZERO-BYTE control.rc is refused like a missing one.
#   CR7  a control.rc that lacks a suite's line is refused (no bogus KILLED).
#   CR8  END TO END: the real runner, stand-in suites, a control.rc that
#        vanishes mid-suite during one mutation -> the runner exits 2 and
#        logs the refusal (kills: main-loop exit 2 dropped, the status check
#        replaced by a constant false).
#   CR9  END TO END control: with the ledger intact the same runner exits 1
#        with SURVIVED (stand-ins never differ), not 2.
# The function under test is extracted verbatim from the live runner; the runner
# itself is never executed here (it takes about 15 minutes, 914 s measured).
# Exit: 0 all ok, 1 a case failed, 2 setup error.
# =============================================================================
# Inputs: the runner test_review_record_gate_authority_mutations.sh beside this file (its run_suites function is extracted, not executed).
# Outputs: one 'ok'/'NOT ok' line per case CR1..CR5 and a final '== all ok ==' / '== FAILED =='.
# Side-effects: a private mktemp scratch dir, removed on exit; nothing else is written.
# Dependencies: bash, awk, grep, coreutils.
# Cross-refs: section 11.4.201 (a guard must not guess on an unreadable control), section 11.4.224(A) (RED first), section 1.1.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
RUNNER="$HERE/test_review_record_gate_authority_mutations.sh"
[ -f "$RUNNER" ] || { echo "setup: runner missing" >&2; exit 2; }
W=$(mktemp -d) || exit 2
trap 'rm -rf "${W:?must be non-empty}"' EXIT INT TERM
FAIL=0
ok()  { echo "ok $1"; }
bad() { echo "NOT ok $1"; FAIL=1; }

awk '/^run_suites\(\)/{f=1} f{print} f&&/^}/{exit}' "$RUNNER" > "$W/fn.sh"
[ -s "$W/fn.sh" ] || { echo "setup: run_suites not found in runner" >&2; exit 2; }

mkdir -p "$W/mirror/tests"
printf '#!/bin/bash\nexit 0\n' > "$W/mirror/tests/t_fake.sh"

drive() { # drive S_DIR -> stdout/stderr/rc of run_suites in a clean subshell
  ( SUITES="t_fake.sh"; S="$1"; . "$W/fn.sh"; run_suites "$W/mirror" )
}

mkdir -p "$W/s_missing"
out=$(drive "$W/s_missing" 2>"$W/err1"); rc=$?
if [ "$rc" -ne 0 ] && grep -q 'control.rc' "$W/err1"; then ok "CR1 missing control.rc refused (rc $rc, names control.rc)"
else bad "CR1 missing control.rc not refused (rc $rc, stderr: $(head -c 200 "$W/err1"))"; fi
if [ -z "$out" ]; then ok "CR2 no bogus KILLED text on stdout"
else bad "CR2 stdout carried: $out"; fi

mkdir -p "$W/s_good"; echo "t_fake.sh 0" > "$W/s_good/control.rc"
out=$(drive "$W/s_good" 2>&1); rc=$?
if [ "$rc" -eq 0 ] && [ -z "$out" ]; then ok "CR3 equal status -> silent, rc 0"
else bad "CR3 rc $rc out: $out"; fi

mkdir -p "$W/s_diff"; echo "t_fake.sh 7" > "$W/s_diff/control.rc"
out=$(drive "$W/s_diff" 2>&1); rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q 't_fake.sh (rc 0, control 7)'; then ok "CR4 differing status still reported as a kill"
else bad "CR4 rc $rc out: $out"; fi

if grep -A2 'KILLER=\$(run_suites' "$RUNNER" | grep -q 'rc=\$?\|\$? -ne 0\|\$? -ge'; then ok "CR5 main loop checks run_suites status"
else bad "CR5 main loop ignores run_suites status"; fi

mkdir -p "$W/s_zero"; : > "$W/s_zero/control.rc"
out=$(drive "$W/s_zero" 2>"$W/err6"); rc=$?
if [ "$rc" -ne 0 ] && [ -z "$out" ] && grep -q "control.rc missing or empty" "$W/err6"; then ok "CR6 zero-byte control.rc refused by the ledger check itself (rc $rc)"
else bad "CR6 zero-byte control.rc not refused (rc $rc, out: $out)"; fi

mkdir -p "$W/s_lack"; echo "other.sh 0" > "$W/s_lack/control.rc"
out=$(drive "$W/s_lack" 2>"$W/err7"); rc=$?
if [ "$rc" -ne 0 ] && [ -z "$out" ] && grep -q 'no control status' "$W/err7"; then ok "CR7 control.rc without the suite's line refused (rc $rc)"
else bad "CR7 not refused (rc $rc, out: $out, stderr: $(head -c 200 "$W/err7"))"; fi

# CR8/CR9: the real runner in a scratch tree of stand-in suites.
FC=$(cd "$HERE/.." && pwd)
for f in "$FC/review/review_record.py" "$HERE/lib/review_record_genuine.sh"; do
  [ -f "$f" ] || { echo "setup: missing $f" >&2; exit 2; }
done
mkdir -p "$W/fc/review" "$W/fc/tests/lib" "$W/fc/tests/fixtures" "$W/tmp"
cp "$FC/review/review_record.py" "$W/fc/review/"
cp "$RUNNER" "$W/fc/tests/test_review_record_gate_authority_mutations.sh"
cp "$HERE/lib/review_record_genuine.sh" "$W/fc/tests/lib/"
cp -r "$HERE/fixtures/review_record" "$HERE/fixtures/review_record_finding_layer" "$W/fc/tests/fixtures/"
SUITES_LIST=$(sed -n 's/^SUITES="\(.*\)"$/\1/p' "$RUNNER")
FIRST=$(echo "$SUITES_LIST" | awk '{print $1}')
[ -n "$FIRST" ] || { echo "setup: cannot read SUITES" >&2; exit 2; }
cat > "$W/standin.tmpl" <<'EOT'
#!/bin/bash
# stand-in for __NAME__; FAKE_VANISH=1 makes the FIRST suite delete the control ledger when run in a mutant mirror
h=$(cd "$(dirname "$0")/.." && pwd)
case "$(basename "$h")" in
  m_*) if [ "${FAKE_VANISH:-}" = 1 ] && [ "__NAME__" = "__FIRST__" ]; then rm -f "$(dirname "$h")/control.rc"; fi ;;
esac
exit 0
EOT
for s in $SUITES_LIST; do
  sed -e "s/__NAME__/$s/g" -e "s/__FIRST__/$FIRST/g" "$W/standin.tmpl" > "$W/fc/tests/$s"
done
RN="$W/fc/tests/test_review_record_gate_authority_mutations.sh"
e8=$(FAKE_VANISH=1 TMPDIR="$W/tmp" bash "$RN" R7-M1 2>&1); r8=$?
if [ "$r8" -eq 2 ] && printf '%s\n' "$e8" | grep -q 'ERROR (run_suites refused' && ! printf '%s\n' "$e8" | grep -q 'KILLED by'; then ok "CR8 vanished control ledger mid-run: runner exits 2, refusal logged, no bogus kill"
else bad "CR8 rc $r8: $(printf '%s\n' "$e8" | tail -4 | tr '\n' '|')"; fi
e9=$(TMPDIR="$W/tmp" bash "$RN" R7-M1 2>&1); r9=$?
if [ "$r9" -eq 1 ] && printf '%s\n' "$e9" | grep -q 'SURVIVED every suite'; then ok "CR9 control: intact ledger -> SURVIVED, exit 1 (not 2)"
else bad "CR9 rc $r9: $(printf '%s\n' "$e9" | tail -4 | tr '\n' '|')"; fi

[ "$FAIL" -eq 0 ] && { echo "== all ok =="; exit 0; }
echo "== FAILED =="; exit 1
