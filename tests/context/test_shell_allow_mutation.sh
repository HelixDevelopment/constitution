#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# test_shell_allow_mutation.sh - §1.1 paired mutations of scripts/context/shell_allow.py (the allow-list classifier).
# Purpose : prove that every safety-relevant rule of the classifier is load-bearing: each mutant weakens ONE rule in a scratch copy and
#           tests/context/shell_allow_cases.py (known-answer cases) or the safe-text fuzz must then fail (KILLED); a mutant that
#           passes both SURVIVED and fails this test. The unmutated copy must pass both (control).
# Usage   : bash tests/context/test_shell_allow_mutation.sh [mutant-name ...]   (no names = all; one mutant takes about 3 s)
# Output  : one KILLED/SURVIVED line per mutant and a summary; exit 0 only when the control passes and every mutant is killed.
# Side-effects: writes only inside a mktemp -d directory it removes; fake HOME.
set -uo pipefail
H="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; REAL="$(cd "$H/../.." && pwd)"
T="$(mktemp -d)"; : "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
export HOME="$T/home"; mkdir -p "$HOME"
SRC="$REAL/scripts/context/shell_allow.py"
only=("$@"); pass=0; fail=0
runboth() { # copy -> 0 when cases AND fuzz pass
  SHELL_ALLOW="$1" nice -n 15 python3 -I "$H/shell_allow_cases.py" >"$T/c.out" 2>&1 || return 1
  SHELL_ALLOW="$1" FUZZ_N=2500 nice -n 15 python3 -I "$H/shell_allow_fuzz.py" >"$T/f.out" 2>&1 || return 1
  return 0; }
cp "$SRC" "$T/control.py"
if runboth "$T/control.py"; then pass=$((pass+1)); echo "ok   control (unmutated copy passes cases and fuzz)"; else fail=$((fail+1)); echo "FAIL control"; tail -5 "$T/c.out" "$T/f.out"; fi
mutant() { # name old new
  local n="$1" o="$2" w="$3" f="$T/m_$1.py"
  if [ "${#only[@]}" -gt 0 ]; then local hit=0 x; for x in "${only[@]}"; do [ "$x" = "$n" ] && hit=1; done; [ "$hit" = 1 ] || return 0; fi
  python3 -I - "$SRC" "$f" "$o" "$w" <<'PY'
import sys
s = open(sys.argv[1]).read()
if s.count(sys.argv[3]) != 1:
    sys.stderr.write("pattern count %d\n" % s.count(sys.argv[3])); sys.exit(3)
open(sys.argv[2], "w").write(s.replace(sys.argv[3], sys.argv[4]))
PY
  local rc=$?
  if [ "$rc" != 0 ]; then fail=$((fail+1)); echo "FAIL $n: mutation pattern not found exactly once"; return 0; fi
  if runboth "$f"; then fail=$((fail+1)); echo "SURVIVED $n"; else pass=$((pass+1)); echo "KILLED   $n"; fi; }
# Recorded equivalent (tried, survives by design): removing the prefix-assignment check (the verb lookup rejects `x=1` anyway) and letting `<(` through
# the tokenizer (the next character, a parenthesis, is rejected anyway). Both are defence in depth, not load-bearing.
mutant variable-argument-anywhere 'if verb not in OPTION_SAFE:' 'if False:'
mutant find-delete-allowed '"-nouser": 0, "-nogroup": 0}' '"-nouser": 0, "-nogroup": 0, "-delete": 0}'
mutant redirect-any-file '        return target in ("/dev/null", "/dev/stderr", "/dev/stdout")' '        return True'
mutant backtick-in-double-quotes 'elif body[k] in "`\\":' 'elif body[k] in "\\":'
mutant secret-variable-allowed 'if isinstance(a, Exp) and SECRET_VAR.search(str(a)):' 'if False:'
mutant secret-path-allowed 'if SECRET_PATH.search(str(a)):' 'if False:'
mutant version-tool-any-argument 'return (True, "") if v_version(args) else' 'return (True, "") if True else'
mutant gate-script-with-arguments 'return (True, "") if not args else (False, "gate script with arguments")' 'return (True, "")'
mutant comment-swallows-rest 'i = n if j < 0 else j' 'i = n'
mutant brace-expansion-allowed '_@%+=:,./~*?[]^!-")' '_@%+=:,./~*?[]^{}!-")'
mutant sed-in-place-allowed 'return False                  # -i, -f' 'i += 1; continue'
mutant option-safe-includes-find 'type which seq sleep".split())' 'type which seq sleep find sed git".split())'
mutant fetch-refspec-with-colon 'r"[A-Za-z0-9_./*-]{1,100}", x) for x in p[1:])' 'r"[A-Za-z0-9_./*:+-]{1,100}", x) for x in p[1:])'
mutant dollar-expansion-allowed 'raise Reject("unsupported", "expansion other than a plain variable")' 'buf.append(c); have = True; i += 1; continue'
echo "mutants: killed/other $pass, failed $fail"
[ "$fail" = 0 ] && exit 0 || exit 1
