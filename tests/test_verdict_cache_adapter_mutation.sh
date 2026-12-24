#!/usr/bin/env bash
# tests/test_verdict_cache_adapter_mutation.sh -- paired mutations (section 1.1) of scripts/full_suite/verdict_cache_adapter.py and of
# its hook in scripts/full_suite/run_full_suite.py (CON-PENDING-CACHE-ADAPTER). Each mutant is applied ONCE to a COPY; the matching
# test (tests/test_verdict_cache_adapter.py via ADAPTER_PATH, or tests/test_run_full_suite_cache_adapter.sh via ENGINE_ROOT) must then
# FAIL. A mutant that survives is a FAIL of this test. The control run (no mutation) must pass first.
# EVIDENCE CLASS  gate-logic only (section 11.4.289). EXIT 0 every mutant killed, 1 a mutant survived or the control failed, 2 setup error.
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd) || exit 2
T=$(mktemp -d) || exit 2
: "${T:?}"
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
cleanup() { TMPDIR="$(dirname "$T")" safe_rm_rf "${T:?}" >/dev/null 2>&1; }
trap cleanup EXIT
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "ok   $1"; }
ko(){ fail=$((fail+1)); echo "FAIL $1"; }
E=$T/eng
mkdir -p "$E/scripts/fastcycle/gates" "$E/tests"
cp "$HERE/scripts/run_full_suite.sh" "$E/scripts/"
cp -r "$HERE/scripts/full_suite" "$E/scripts/full_suite"; rm -rf "$E/scripts/full_suite/__pycache__"
cp -r "$HERE/scripts/lib" "$E/scripts/lib"
cp "$HERE/scripts/fastcycle/gates/verdict_cache.py" "$E/scripts/fastcycle/gates/"
cp "$HERE/tests/test_verdict_cache_adapter.py" "$E/tests/"
ADP=$E/scripts/full_suite/verdict_cache_adapter.py; ENGPY=$E/scripts/full_suite/run_full_suite.py
mutate() { # file old new : replace exactly one occurrence
  python3 - "$1" "$2" "$3" <<'PY' || return 2
import sys
p,a,b=sys.argv[1:4]; s=open(p).read()
if s.count(a)!=1: sys.exit("mutation target count %d: %r" % (s.count(a), a))
open(p,"w").write(s.replace(a,b))
PY
}
# control
nice -n 15 env ADAPTER_PATH="$ADP" python3 -I "$E/tests/test_verdict_cache_adapter.py" >"$T/c1" 2>&1 && ok "control: unit tests pass on the unmutated copy" || { ko "control unit tests"; tail -5 "$T/c1"; exit 1; }
nice -n 15 env ENGINE_ROOT="$E" bash "$HERE/tests/test_run_full_suite_cache_adapter.sh" >"$T/c2" 2>&1 && ok "control: engine test passes on the unmutated copy" || { ko "control engine test"; tail -5 "$T/c2"; exit 1; }
orig_adp=$T/adp.orig; orig_eng=$T/eng.orig; cp "$ADP" "$orig_adp"; cp "$ENGPY" "$orig_eng"
unit_mut() { # name old new
  cp "$orig_adp" "$ADP"
  mutate "$ADP" "$2" "$3" || { ko "$1: mutation did not apply"; return; }
  if nice -n 15 env ADAPTER_PATH="$ADP" python3 -I "$E/tests/test_verdict_cache_adapter.py" >"$T/m" 2>&1; then ko "$1: SURVIVED"; else ok "$1: killed"; fi
  cp "$orig_adp" "$ADP"; }
eng_mut() { # name old new [old2 new2]
  cp "$orig_eng" "$ENGPY"
  mutate "$ENGPY" "$2" "$3" || { ko "$1: mutation did not apply"; return; }
  if [ $# -ge 5 ]; then mutate "$ENGPY" "$4" "$5" || { ko "$1: second mutation did not apply"; return; }; fi
  if nice -n 15 env ENGINE_ROOT="$E" bash "$HERE/tests/test_run_full_suite_cache_adapter.sh" >"$T/m" 2>&1; then ko "$1: SURVIVED"; else ok "$1: killed"; fi
  cp "$orig_eng" "$ENGPY"; }
unit_mut "M1 key ignores a declared input's content" 'obs.append({"path": os.path.normpath(rel), "sha256": _sha_path(full)})' 'obs.append({"path": os.path.normpath(rel), "sha256": "x"})'
unit_mut "M2 shadow can change the exit status" 'if self.mode == "verify" and (self.disagree' 'if (self.disagree'
unit_mut "M3 undeclared inputs are keyed instead of unknown" 'if not isinstance(ins, list):' 'ins = ins or []
            if False:'
unit_mut "M4 a SKIP is stored" 'STORED = ("PASS", "FAIL")' 'STORED = ("PASS", "FAIL", "SKIP", "ERROR")'
unit_mut "M5 chain link hash not checked" 'or _entry_hash(prev, e) != h:' ':'
unit_mut "M6 chain head not checked" 'if int(seq) != len(entries) or h != prev:' 'if False:'
unit_mut "M7 verify ignores a disagreement" 'if self.mode == "verify" and (self.disagree or self.errors' 'if self.mode == "verify" and (self.errors'
unit_mut "M8 tool version not part of the key" '"tool_versions": {runner: ver, "keyschema": "1"}' '"tool_versions": {runner: "x", "keyschema": "1"}'
unit_mut "M9 a tampered store still answers lookups" 'return self.latest.get(key) if self.ok else None' 'return self.latest.get(key)'
unit_mut "M10 a new file in a declared directory is invisible" 'h.update(os.path.relpath(fp, p).encode("utf-8", "surrogateescape") + b"\0")' 'pass'
unit_mut "M11 unknown tool version is keyed" 'if not ver:
            return None, "unknown:tool-version-unresolved"' 'ver = ver or "none"'
unit_mut "M12 a disagreement overwrites the cached entry" 'not (hit and rec["agree"] is False)' 'True'
eng_mut "M13 hook: verify failure not applied to the exit status" 'sys.exit(CACHE_AD.fail_rc(_rc) if CACHE_AD is not None else _rc)' 'sys.exit(_rc)'
eng_mut "M14 hook: after_unit never called" '            CACHE_AD.after_unit(u, verdict, reason, logsha)' '            pass'
eng_mut "M15 hook: --cache use accepted" 'if cache_mode not in ("off", "shadow", "verify"):' 'if cache_mode not in ("off", "shadow", "verify", "use"):'
eng_mut "M16 hook: off still writes (adapter loaded as shadow)" 'if mode == "off":
        class _Off:' 'if False:
        class _Off:' 'return mod.make_adapter(mode, root, cd, outdir)' 'return mod.make_adapter("shadow", root, cd, outdir)'
echo "passed=$pass failed=$fail"
[ "$fail" = 0 ]
