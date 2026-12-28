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
mutant unlisted-variable-allowed 'any(m not in SAFE_VARS for m in VAR_NAME.findall(str(a)))' 'False'
mutant underscore-variable-safe 'HOME PWD OLDPWD USER' '_ HOME PWD OLDPWD USER'
mutant secret-path-allowed 'if secret_word(a):' 'if False:'
mutant proc-path-allowed '(?:^|/)proc(?:/|$)|' ''
mutant path-not-collapsed $'    t = re.sub(r"/(?:\\./)+", "/", re.sub(r"/{2,}", "/", str(w)))' '    t = str(w)'
mutant dotfile-glob-allowed $'    return base.startswith(".") and re.search(r"[*?\\[]", base) is not None' '    return False'
mutant version-word-any-tool 'or (args[0] == "version" and verb in ("go", "cargo"))' 'or args[0] == "version"'
mutant version-tool-any-argument 'return (True, "") if v_version(verb, args) else' 'return (True, "") if True else'
mutant gate-script-with-arguments 'if verb != "bash" and args:' 'if False:'
mutant gate-script-after-cd 'if cd_seen:' 'if False:'
mutant printf-takes-variable 'readlink cd md5sum' 'readlink cd printf test [ md5sum'
mutant dev-tcp-redirect 'and not target.startswith("/dev/") and not secret_word(target)' ''
mutant option-value-may-look-like-option 'return not v.startswith("-") or' 'return True or'
mutant ps-environment-word 'r"[auxfwlj]{1,6}"' 'r"[auxefwlj]{1,6}"'
mutant grep-recursive 'GREP_SHORT = "EFGPivwxcLloqshHaIUzZTbnV"' 'GREP_SHORT = "rREFGPivwxcLloqshHaIUzZTbnV"'
mutant rg-hidden 'RG_LONG = {"files": None,' 'RG_LONG = {"hidden": None, "files": None,'
mutant ro-option-names-a-host 'RO_WORD = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_./:@-]{0,100}")' 'RO_WORD = re.compile(r"-{0,2}[A-Za-z0-9_][A-Za-z0-9_./:@=-]{0,100}")'
mutant touch-allowed '"command": v_command,' '"command": v_command, "touch": v_true,'
# the twelve table mutants the round-1 reviewer of PR 161 found surviving (adopted; each must now fail the suite)
mutant git-branch-name-creates $'        return p is not None and (not p or any(a in ("-l", "--list") for a in rest))\n    if sub == "describe"' $'        return p is not None\n    if sub == "describe"'
mutant git-tag-name-creates $'        return p is not None and (not p or any(a in ("-l", "--list") for a in rest))\n    if sub == "merge-base"' $'        return p is not None\n    if sub == "merge-base"'
mutant awk-getline-allowed 'SYMTAB|PROCINFO|system|getline|' 'SYMTAB|PROCINFO|system|'
mutant awk-symtab-allowed 'AWK_BAD = re.compile(r"SYMTAB|PROCINFO|system' 'AWK_BAD = re.compile(r"system'
mutant jq-env-allowed 'return re.search(r"(?<!\w)(?:env|ENV|input_filename)(?!\w)", pos[0]) is None' 'return True'
mutant gh-jq-env-allowed 'if any(re.search(r"(?<!\w)(?:env|ENV|input_filename)(?!\w)", x) for x in rest):' 'if False:'
mutant gh-pr-merge-allowed '"pr": {"view", "list", "status", "checks", "diff"}' '"pr": {"view", "list", "status", "checks", "diff", "merge"}'
mutant git-config-any-argument 'return len(rest) == 2 and rest[0] in ("--get", "--get-all") and' 'return True or'
mutant git-remote-any-subcommand 'return not rest                   #' 'return True                   #'
mutant git-stash-any-subcommand 'return rest == ["list"]' 'return True'
mutant git-log-output-option '"ignore-blank-lines": None,' '"ignore-blank-lines": None, "output": "arg",'
mutant uniq-input-and-output 'short_arg="fsw", pos_max=1)' 'short_arg="fsw", pos_max=2)'
mutant git-diff-ext-diff '"no-ext-diff": None,' '"no-ext-diff": None, "ext-diff": None,'
mutant sed-subst-execute-flag '[gpiI0-9]{0,4}' '[gpiIe0-9]{0,4}'
mutant sed-subst-write-flag '[gpiI0-9]{0,4}' '[gpiIw0-9]{0,4}'
mutant variable-argument-anywhere 'if verb not in OPTION_SAFE:' 'if False:'
mutant find-delete-allowed '"-nouser": 0, "-nogroup": 0}' '"-nouser": 0, "-nogroup": 0, "-delete": 0}'
mutant redirect-any-file '        return target in ("/dev/null", "/dev/stderr", "/dev/stdout")' '        return True'
mutant backtick-in-double-quotes 'elif body[k] in "`\\":' 'elif body[k] in "\\":'
mutant comment-swallows-rest 'i = n if j < 0 else j' 'i = n'
mutant brace-expansion-allowed '_@%+=:,./~*?[]^!-")' '_@%+=:,./~*?[]^{}!-")'
mutant sed-in-place-allowed 'return False                  # -i, -f' 'i += 1; continue'
mutant option-safe-includes-find 'type which seq sleep".split())' 'type which seq sleep find sed git".split())'
mutant dollar-expansion-allowed 'raise Reject("unsupported", "expansion other than a plain variable")' 'buf.append(c); have = True; i += 1; continue'
echo "mutants: killed/other $pass, failed $fail"
[ "$fail" = 0 ] && exit 0 || exit 1
