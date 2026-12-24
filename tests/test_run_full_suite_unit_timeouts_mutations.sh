#!/usr/bin/env bash
# tests/test_run_full_suite_unit_timeouts_mutations.sh -- paired mutation test (section 1.1) for the per-unit timeout
# table of scripts/full_suite/run_full_suite.py (config/full_suite_unit_timeouts.tsv), run through
# tests/test_run_full_suite_unit_timeouts.sh (selected with FSR_RUNNER).
#
# Each mutant is ONE exact text replacement in a COPY of the runner tree (scripts/run_full_suite.sh,
# scripts/full_suite/, scripts/lib/). The replaced text must occur exactly once (a stale mutant fails the test). A
# mutant counts as killed only when ALL hold: the mutated engine compiles (py_compile, so a syntax error is never a
# kill), the suite exits non-zero, and its log has a line that starts with `FAIL ` (a crash or a missing tool is not
# a kill). The control (unmutated copy) must pass, and the NO-OP mutant (a comment appended to the engine) must also
# pass: it must NOT be killed, which proves the harness does not kill on any change of the file.
# ENV  RFS_UT_MUT_JOBS  parallel mutants (default 2)   RFS_UT_MUT_ONLY  comma separated ids
# EXIT 0 every mutant killed as declared and both controls pass; 1 otherwise; 2 setup error.
# EVIDENCE CLASS  gate-logic only (section 11.4.289).
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 2
root=$(cd "$here/.." && pwd) || exit 2
suite=$here/test_run_full_suite_unit_timeouts.sh
[ -f "$suite" ] && [ -f "$root/scripts/full_suite/run_full_suite.py" ] || { echo "setup: suite or engine missing" >&2; exit 2; }
# shellcheck source=../scripts/lib/safe_rm.sh
. "$root/scripts/lib/safe_rm.sh" || exit 2
tmp=$(mktemp -d) || exit 2
cleanup() { local st=$?; if ! safe_rm_rf "${tmp:?}"; then echo "CLEANUP REFUSED: $tmp" >&2; exit 2; fi; exit "$st"; }
trap cleanup EXIT
jobs=${RFS_UT_MUT_JOBS:-2}
case "$jobs" in ''|*[!0-9]*|0) echo "setup: RFS_UT_MUT_JOBS must be a positive integer" >&2; exit 2 ;; esac

# id | expected (killed|survives) | old ||| new     (old and new are split at the first "|||")
mutants=(
  'UT1 the table is never applied|killed|    return max(t, table.get(u["path"], 0))|||    return t'
  'UT2 a row applies to every unit|killed|    return max(t, table.get(u["path"], 0))|||    return max(t, max(table.values(), default=0))'
  'UT3 a row replaces the default (it can lower it)|killed|    return max(t, table.get(u["path"], 0))|||    return table.get(u["path"], t)'
  'UT4 a row for a path that is not an entry row is accepted|killed|        if c[0] not in entries:|||        if False:'
  'UT5 a duplicate path is accepted|killed|        if c[0] in table:|||        if False:'
  'UT6 the seconds cap is dropped|killed| or int(c[1]) > UNIT_TIMEOUT_MAX:|||:'
  'UT7 table problems are not reported (verify and run accept a bad table)|killed|    probs = probs + tprobs|||    probs = probs'
  'UT8 the evidence column is not required|killed|        if len(c) != 3 or not c[0] or not c[2].strip():\n            probs.append(\n|||        if len(c) != 3 or not c[0]:\n            probs.append(\n'
  'UT9 the run_all.sh / Go 2x default is dropped (reviewer RM1)|killed|        tmo * 2|||        tmo'
  'UT10 a row is matched by basename and leaks to a same-named unit in another directory (reviewer RM2)|killed|    return max(t, table.get(u["path"], 0))|||    return max(t, max([v for k, v in table.items() if os.path.basename(k) == os.path.basename(u["path"])], default=0))'
  'UT11 a governance-line error on the table is swallowed (reviewer RM3)|killed|        return table, [f"unit-timeouts: {e}"]|||        return table, []'
  'UT12 a dangling symlink or directory at the table path reads as absent|killed|    table, probs = {}, []\n    if not os.path.lexists(path):|||    table, probs = {}, []\n    if not os.path.isfile(path):'
  'UT13 the NOTE with count and maximum is not printed|killed|    if unit_tmo and not tprobs:|||    if False:'
  # host-limit: test-fixture label text and the value 86400 inside the expected-output pattern of the test, not a limit
  'UT14 the seconds cap is raised back to 86400|killed|UNIT_TIMEOUT_MAX = 14400|||UNIT_TIMEOUT_MAX = 86400'
  'UT15 an unreadable table is not caught (PermissionError escapes)|killed|    except (GovLineError, OSError) as e:\n        return table, [f"unit-timeouts|||    except GovLineError as e:\n        return table, [f"unit-timeouts'
  'UT16 the cap check accepts less than the cap (rejects exactly 14400) (reviewer RN2)|killed| or int(c[1]) > UNIT_TIMEOUT_MAX:|||  or int(c[1]) >= UNIT_TIMEOUT_MAX:'
  'UT17 the NOTE prints the minimum instead of the maximum (reviewer RN3)|killed|maximum {max(unit_tmo.values())} s|||maximum {min(unit_tmo.values())} s'
  'UT18 the Go half of the 2x default is removed (reviewer RN4)|killed|        if u["runner"] in ("go-test",) or u["path"].endswith("run_all.sh")|||        if u["path"].endswith("run_all.sh")'
  'UT0 no-op: a comment appended to the engine (must NOT be killed)|survives|    return max(t, table.get(u["path"], 0))|||    return max(t, table.get(u["path"], 0))  # no-op'
)

mkcopy() { # mkcopy <dest-root> : the runner tree
  mkdir -p "$1/scripts" || return 1
  cp "$root/scripts/run_full_suite.sh" "$1/scripts/" && cp -R "$root/scripts/full_suite" "$1/scripts/full_suite" && cp -R "$root/scripts/lib" "$1/scripts/lib"
}
apply() { # apply <engine> <old> <new>: exactly one occurrence
  python3 -I - "$1" "$2" "$3" <<'PY'
import sys
p, old, new = sys.argv[1:4]
old, new = old.replace("\\n", "\n"), new.replace("\\n", "\n")  # a literal backslash-n in a table row means a line break (anchors that must be unique among the twin table readers)
s = open(p).read()
n = s.count(old)
if n != 1:
    sys.stderr.write("stale mutant: %d matches for %r\n" % (n, old[:70])); sys.exit(1)
open(p, "w").write(s.replace(old, new))
PY
}
one_mutant() {
  local i=$1 m id rest want old new d a pc fl verdict
  m=${mutants[$i]}; id=${m%% *}
  rest=${m#*|}; want=${rest%%|*}; rest=${rest#*|}; old=${rest%%|||*}; new=${rest#*|||}
  d=$tmp/m$i; mkcopy "$d" || { echo "FAIL $id: no copy"; return; }
  if ! apply "$d/scripts/full_suite/run_full_suite.py" "$old" "$new" 2>"$d/err"; then echo "FAIL $id: $(cat "$d/err")"; return; fi
  python3 -I -m py_compile "$d/scripts/full_suite/run_full_suite.py" 2>"$d/pc" && pc=ok || pc=BROKEN
  FSR_RUNNER=$d/scripts/run_full_suite.sh bash "$suite" >"$d/log" 2>&1; a=$?
  grep -q '^FAIL ' "$d/log" && fl=yes || fl=no
  verdict=PASS
  if [ "$pc" != ok ]; then verdict=FAIL
  elif [ "$want" = killed ] && { [ "$a" = 0 ] || [ "$fl" != yes ]; }; then verdict=FAIL
  elif [ "$want" = survives ] && [ "$a" != 0 ]; then verdict=FAIL; fi
  echo "$verdict $id: compiles=$pc suite-rc=$a fail-line=$fl (expected $want) first-failure=$(grep -m1 '^FAIL' "$d/log" | cut -c6-80)"
}
fail=0
mkcopy "$tmp/ctl" || exit 2
FSR_RUNNER=$tmp/ctl/scripts/run_full_suite.sh bash "$suite" >"$tmp/ctl.log" 2>&1; a=$?
if [ "$a" = 0 ]; then echo "PASS control: the unmutated runner copy passes the suite"; else echo "FAIL control: suite rc=$a: $(grep -m1 '^FAIL' "$tmp/ctl.log")"; fail=1; fi
sel=()
for i in "${!mutants[@]}"; do
  id=${mutants[$i]%% *}
  if [ -n "${RFS_UT_MUT_ONLY:-}" ]; then case ",$RFS_UT_MUT_ONLY," in *",$id,"*) ;; *) continue ;; esac; fi
  sel+=("$i")
done
export -f one_mutant mkcopy apply
export tmp root suite
printf '%s\n' "${mutants[@]}" >"$tmp/mutants.txt"
printf '%s\n' "${sel[@]}" | xargs -P "$jobs" -I{} bash -c 'mapfile -t mutants <"$tmp/mutants.txt"; one_mutant "$1" >"$tmp/v$1"' _ {}
for i in "${sel[@]}"; do
  if [ -f "$tmp/v$i" ]; then cat "$tmp/v$i"; grep -q '^PASS' "$tmp/v$i" || fail=1
  else echo "FAIL ${mutants[$i]%% *}: no verdict"; fail=1; fi
done
echo "RESULT: mutants=${#sel[@]} $([ "$fail" = 0 ] && echo 'all as declared' || echo 'FAILED')"
[ "$fail" = 0 ]
