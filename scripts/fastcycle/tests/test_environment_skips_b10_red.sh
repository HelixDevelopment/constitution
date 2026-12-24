#!/bin/bash
# fastcycle-timeout-s: 600
# test_environment_skips_b10_red.sh
#
# Triage B10 (11.4.3, 11.4.289(E), 11.4.201(1)): a test whose real dependency is missing from a stripped unit environment
# must end as an honest SKIP (exit 77 with a closed reason code on a "SKIP:" line), never as FAIL and never as PASS, AND the
# skip must be conditional: with the dependency present the test must go past the guard (positive control; an unconditional
# `exit 77` or a probe replaced by `true` is killed).
#
#   E1  token_attribution with a PATH that has no sqlite3: exit 77, reason=topology_unsupported;
#   E2  the six precheck tests (pack_build, shellcheck, multi_slice_sibling_search_r5, sibling_blast_radius, slicer, slicer_c2a_mutants) with a
#       failing `systemd-run` first on PATH (no hard memory cap): exit 77, reason=topology_unsupported;
#   P1  positive controls: with a stub sqlite3 (token) or a working pass-through systemd-run (the six), the test is still
#       running or ends with another status after 20 s -- it never takes the guard's SKIP;
#   S1  test_run_all.sh starts under bash, and its sigint-reset prelude (extracted from the real file) makes a member started
#       by run_all.sh -- a background job, SIGINT ignored on entry -- keep SIGINT unignored for its own background children.
#
# Exit 0 = all checks passed; 1 = a check failed; 2 = setup error.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SCDIR_EXTRA=""; _sc=$(command -v shellcheck 2>/dev/null) && SCDIR_EXTRA=":$(dirname "$_sc")"  # shellcheck stays reachable under env -i
PASS=0; FAIL=0
ok()  { echo "ok $*"; PASS=$((PASS + 1)); }
bad() { echo "NOT ok $*"; FAIL=$((FAIL + 1)); }
TOK="$HERE/test_token_attribution_red.sh"
PRE="test_precheck_pack_build_red test_precheck_shellcheck_red test_precheck_pack_multi_slice_sibling_search_r5_regression test_precheck_sibling_blast_radius_honest_verdict_red test_precheck_slicer_red test_precheck_slicer_c2a_mutants"
for f in "$TOK" "$HERE/test_run_all.sh" "$HERE/run_all.sh"; do [ -f "$f" ] || { echo "setup: missing $f" >&2; exit 2; }; done
for n in $PRE; do [ -f "$HERE/$n.sh" ] || { echo "setup: missing $n.sh" >&2; exit 2; }; done
T=$(mktemp -d) || { echo "setup: mktemp" >&2; exit 2; }
trap 'rm -rf -- "${T:?}"' EXIT
mkdir -p "$T/bin" "$T/shimfail" "$T/shimok" "$T/stub"
for c in bash sh env git python3 grep sed awk cat mktemp dirname basename date head tail sort tr rm mkdir ls id uname timeout setsid ps; do
  p=$(command -v "$c" 2>/dev/null) && [ -x "$p" ] && ln -sf "$p" "$T/bin/$c"
done
[ ! -e "$T/bin/sqlite3" ] || { echo "setup: sqlite3 leaked into the stand-in PATH" >&2; exit 2; }
printf '#!/bin/sh\nexit 1\n' > "$T/shimfail/systemd-run"
printf '#!/bin/sh\nwhile [ "$#" -gt 0 ] && [ "$1" != "--" ]; do shift; done\nshift\nexec "$@"\n' > "$T/shimok/systemd-run"
printf '#!/bin/sh\nexit 0\n' > "$T/stub/sqlite3"
chmod 755 "$T/shimfail/systemd-run" "$T/shimok/systemd-run" "$T/stub/sqlite3"
skipped() { [ "$1" -eq 77 ] && printf '%s\n' "$2" | grep -q '^SKIP: .*reason=topology_unsupported'; }

out=$(env -i PATH="$T/bin" HOME="$T" TMPDIR="$T" bash "$TOK" 2>&1); rc=$?
if skipped "$rc" "$out"; then ok "E1: no sqlite3 -> exit 77 with reason=topology_unsupported"
else bad "E1: rc=$rc (want 77); head: $(printf '%s' "$out" | head -c 200)"; fi

for n in $PRE; do
  out=$(env -i PATH="$T/shimfail:/usr/bin:/bin$SCDIR_EXTRA" HOME="$T" TMPDIR="$T" bash "$HERE/$n.sh" 2>&1); rc=$?
  if skipped "$rc" "$out"; then ok "E2 $n: no usable memory cap -> exit 77, reason=topology_unsupported"
  else bad "E2 $n: rc=$rc (want 77); tail: $(printf '%s' "$out" | tail -c 200)"; fi
done

# positive controls: a bounded run (20 s) must NOT end in the guard's SKIP
pc() { # pc LABEL PATHPREFIX FILE
  out=$(env -i PATH="$2:/usr/bin:/bin$SCDIR_EXTRA" HOME="$T" TMPDIR="$T" timeout 20 bash "$3" 2>&1); rc=$?  # host-limit: test-fixture positive-control bound so a long real run is cut, not awaited
  if skipped "$rc" "$out"; then bad "P1 $1: the guard skipped although its dependency is present (unconditional skip)"
  else ok "P1 $1: with the dependency present the test went past the guard (rc=$rc)"; fi
}
pc token "$T/stub" "$TOK"
for n in $PRE; do pc "$n" "$T/shimok" "$HERE/$n.sh"; done

# S1: the shebang run_all.sh will honour, and the behaviour that shebang gives with no controlling terminal
first=$(head -n 1 "$HERE/test_run_all.sh")
case "$first" in *bash*) ok "S1a: test_run_all.sh starts under bash ($first)" ;; *) bad "S1a: test_run_all.sh first line is '$first' (dash refuses job control without a tty)" ;; esac
mkdir -p "$T/sh1"
{ printf '%s\n' "$first"
  sed -n '/sigint-reset prelude begin/,/sigint-reset prelude end/p' "$HERE/test_run_all.sh"
  printf 'set -m\nsleep 4 &\np=$!\nv=$(awk '"'"'/^SigIgn/{print $2}'"'"' /proc/$p/status)\nkill "$p" 2>/dev/null\n[ $((0x$v & 2)) -eq 0 ]\n'; } > "$T/sh1/test_sigint.sh"
grep -q 'sigint-reset prelude end' "$T/sh1/test_sigint.sh" || { bad "S1b: the prelude markers are missing from test_run_all.sh"; }
chmod 755 "$T/sh1/test_sigint.sh"
out=$(setsid -w sh "$HERE/run_all.sh" "$T/sh1" </dev/null 2>&1); rc=$?
if [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -q '^PASS test_sigint.sh'; then ok "S1b: a member started by run_all.sh (SIGINT ignored on entry) with that first line and prelude keeps SIGINT unignored for a background child"
else bad "S1b: rc=$rc; $(printf '%s' "$out" | tail -c 200)"; fi

# U: unit checks of the shared helper fixtures/memory_cap_probe.sh (each in its own subshell, MC_OK forced; no systemd involved)
PROBE="$HERE/fixtures/memory_cap_probe.sh"
ucheck() { # ucheck LABEL WANT_RC WANT_RESULT_OR_- SNIPPET : run SNIPPET in a subshell that sourced the probe; compare exit status and MC_RESULT
  _o=$(sh -c '. "$1"; '"$4"'; echo "RES=$MC_RESULT"' _ "$PROBE" 2>&1); _rc=$?
  _want_rc=$2
  if [ "$_want_rc" = "-" ]; then _rc_ok=1; else [ "$_rc" -eq "$_want_rc" ] && _rc_ok=1 || _rc_ok=0; fi
  if [ "$3" = "-" ]; then _res_ok=1; else printf '%s\n' "$_o" | grep -qx "RES=$3" && _res_ok=1 || _res_ok=0; fi
  if [ "$_rc_ok" -eq 1 ] && [ "$_res_ok" -eq 1 ]; then ok "U $1"; else bad "U $1: rc=$_rc want $_want_rc; $(printf '%s' "$_o" | tail -c 160)"; fi
}
ucheck "finish: a real FAIL beats a skipped leg (exit 1)" 1 - 'MC_SKIPS=2; mc_finish_exit 1'
ucheck "finish: skips and no FAIL -> 77" 77 - 'MC_SKIPS=1; mc_finish_exit 0'
ucheck "finish: no skips and no FAIL -> 0" 0 - 'MC_SKIPS=0; mc_finish_exit 0'
ucheck "relax: cap missing and all_pass False -> only the token is relaxed, verdicts kept" - 'True PASS FAIL' 'MC_OK=0; mc_relax_all_pass x "False PASS FAIL"'
ucheck "relax: cap present -> nothing relaxed" - 'False PASS FAIL' 'MC_OK=1; mc_relax_all_pass x "False PASS FAIL"'
ucheck "relax: all_pass already True -> no skip recorded" 0 - 'MC_OK=0; mc_relax_all_pass x "True PASS"; mc_finish_exit 0'
ucheck "relax: a relaxed leg is recorded, so the file ends 77" 77 - 'MC_OK=0; mc_relax_all_pass x "False PASS"; mc_finish_exit 0'
echo '{"errors":[{"file":"<memory-cap>"}]}' > "$T/capjson"; echo '{"errors":[{"file":"a.sh"}]}' > "$T/otherjson"
ucheck "relax: pack wrote its <memory-cap> row -> relaxed" - 'True PASS' "MC_OK=0; mc_relax_all_pass x 'False PASS' '$T/capjson'"
ucheck "relax: all_pass False for ANOTHER reason (no <memory-cap> row) -> not relaxed" - 'False PASS' "MC_OK=0; mc_relax_all_pass x 'False PASS' '$T/otherjson'"

echo "== RESULT: $PASS passed, $FAIL failed =="
[ "$FAIL" -eq 0 ]
