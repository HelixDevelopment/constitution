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
mutant version-word-any-tool 'return len(args) == 1 and args[0] in ("--version", "--help")' 'return len(args) == 1 and args[0] in ("--version", "--help", "version")'
mutant version-tool-any-argument 'return (True, "") if v_version(verb, args) else' 'return (True, "") if True else'
mutant gate-script-with-arguments 'if verb != "bash" and args:' 'if False:'
mutant gate-script-after-cd 'if cd_seen:' 'if False:'
mutant printf-takes-variable 'readlink cd md5sum' 'readlink cd printf test [ md5sum'
mutant dev-tcp-redirect 'and not target.startswith("/dev/") and not secret_word(target)' ''
mutant option-value-may-look-like-option 'return not v.startswith("-") or' 'return True or'
mutant ps-environment-word 'PS_ARGS = frozenset(["aux",' 'PS_ARGS = frozenset(["-auxe", "aux",'
mutant ps-any-argument 'return len(args) == 0 or (len(args) == 1 and args[0] in PS_ARGS)' 'return True'
mutant grep-recursive 'GREP_SHORT = "EFGPivwxcLloqshHaIUzZTbnV"' 'GREP_SHORT = "rREFGPivwxcLloqshHaIUzZTbnV"'
mutant rg-hidden 'RG_LONG = {"files": None,' 'RG_LONG = {"hidden": None, "files": None,'
mutant ro-option-names-a-host 'RO_WORD = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_./:@-]{0,100}")' 'RO_WORD = re.compile(r"-{0,2}[A-Za-z0-9_][A-Za-z0-9_./:@=-]{0,100}")'
mutant touch-allowed '"command": v_command,' '"command": v_command, "touch": v_true,'
# the twelve table mutants the round-1 reviewer of PR 161 found surviving (adopted; each must now fail the suite)
mutant git-branch-name-creates $'        return p is not None and (not p or any(a in ("-l", "--list") for a in rest))\n    if sub == "describe"' $'        return p is not None\n    if sub == "describe"'
mutant git-tag-name-creates $'        return p is not None and (not p or any(a in ("-l", "--list") for a in rest))\n    if sub == "merge-base"' $'        return p is not None\n    if sub == "merge-base"'
mutant awk-getline-allowed 'AWK_PROG.fullmatch(args[i]) is None' 'False'
mutant awk-flag-operand-allowed 'and not x.startswith("-") and' 'and'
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
mutant sed-in-place-allowed $'return False                  # -i, -f, -z? --in-place, --file, -s? (unlisted)' 'i += 1; continue'
mutant option-safe-includes-find 'type which seq sleep".split())' 'type which seq sleep find sed git".split())'
# round 3 (PR 161 review round 2: classes, not instances)
mutant printf-v-allowed 'if not args or args[0].startswith("-"):' 'if not args:'
mutant printf-any-conversion 'return PRINTF_SPEC.sub("", args[0]).count("%") == 0' 'return True'
mutant awk-absolute-operand-allowed 'not x.startswith("/") and "inet" not in x and' ''
mutant git-any-placeholder 'if any("%" in x for x in rest):' 'if False:'
mutant test-v-allowed '"-f", "-d", "-e", "-r", "-w"' '"-v", "-f", "-d", "-e", "-r", "-w"'
mutant systemctl-stop-allowed '"status", "is-active", "is-enabled", "list-units"' '"stop", "status", "is-active", "is-enabled", "list-units"'
mutant gh-run-delete-allowed '"run": {"list", "view"}' '"run": {"list", "view", "delete"}'
mutant hostname-any-argument 'return not args or (len(args) == 1 and args[0] in ("-s", "-f", "-i", "-I"))' 'return True'
mutant gate-dotdot-allowed 'scripts/gates/[a-z0-9_]{1,80}' 'scripts/gates/[a-z0-9_./]{1,80}'
mutant version-any-long-option 'return len(args) == 1 and args[0] in ("--version", "--help")' 'return len(args) == 1 and args[0].startswith("--")'
mutant git-paginate-allowed '"--no-pager", "-P",' '"--no-pager", "--paginate", "-P",'
mutant cat-file-textconv-allowed 'return scan(rest, short="ptse") is not None' 'return scan(rest, short="ptse", longs={"textconv": None}) is not None'
mutant diff-l-allowed 'short="uqbBwicsEyaTt", short_arg="UC"' 'short="uqbBwicsEyaTtl", short_arg="UC"'
mutant find-unlisted-option-allowed 'k = FIND_ARITY.get(a)' 'k = FIND_ARITY.get(a, 0)'
mutant git-for-each-ref-sort-allowed 'longs={"format": "arg", "count": "num"' 'longs={"format": "arg", "sort": "arg", "count": "num"'
mutant git-branch-sort-allowed '"no-contains": "opt", "format": "arg",
                 "points-at": "arg"})' '"no-contains": "opt", "format": "arg", "sort": "arg",
                 "points-at": "arg"})'
mutant git-tag-sort-allowed '"points-at": "arg", "format": "arg"})' '"sort": "arg", "points-at": "arg", "format": "arg"})'
mutant npm-version-allowed 'python python3 node cargo' 'python python3 node npm cargo'
mutant docker-top-allowed '"docker": {"ps", "images", "version", "info", "port", "history"}' '"docker": {"ps", "images", "version", "info", "top", "port", "history"}'
mutant git-percent-first-argument-only 'if any("%" in x for x in rest):' 'if rest and "%" in rest[0]:'
mutant printf-exact-v-only 'if not args or args[0].startswith("-"):' 'if not args or args[0] == "-v":'
mutant glob-mixes-variable 'if isinstance(a, Pat) and "$" in str(a):' 'if False:'
mutant glob-operand-any-verb 'if isinstance(a, Pat) and verb not in GLOB_SAFE:' 'if False:'
mutant glob-safe-includes-uniq 'GLOB_SAFE = frozenset("echo ls wc du stat".split())' 'GLOB_SAFE = frozenset("echo ls wc du stat uniq sort cat grep".split())'
mutant tilde-not-glob 'or (c == "~" and not have)' ''
mutant bracket-not-glob 'if c in "*?[" or' 'if c in "*?" or'
mutant date-numeric-operand 'all(x in DATE_OPTS or x.startswith("+") for x in args) and' 'True and'
mutant pip-outdated-allowed '"-l", "--latest", "--user"' '"-l", "--latest", "--outdated", "--user"'
mutant npx-version-allowed 'VERSION_TOOLS = frozenset("python python3 node cargo' 'VERSION_TOOLS = frozenset("python python3 node npx cargo'
mutant go-version-allowed 'VERSION_TOOLS = frozenset("python python3 node cargo' 'VERSION_TOOLS = frozenset("python python3 node go cargo'
mutant git-show-signature-allowed '"stdin": None, "source": None, "check": None,' '"stdin": None, "source": None, "show-signature": None, "check": None,'
mutant file-decompress-allowed 'scan(args, short="bhiLs", pos_min=1)' 'scan(args, short="bhiLsz", pos_min=1)'
mutant diff-recursive-allowed 'short="uqbBwicsEyaTt", short_arg="UC"' 'short="uqrNbBwicsEyaTt", short_arg="UC"'
mutant dollar-expansion-allowed 'raise Reject("unsupported", "expansion other than a plain variable")' 'buf.append(c); have = True; i += 1; continue'
# the default-size (300 run) real-program check must by itself kill each of these table mutants (PR 161 round-2 review, N9). Not in this list,
# with the reason: ro-option-names-a-host needs a network namespace to be run (docker/systemctl/pip/gh are skipped without one) and is killed
# by the cases only on a host where `unshare -rn` is denied; sed-subst-write-flag has no observable effect in real sed (`s/a/b/w` without a
# file name is an error, and the newline form is refused by the program regex either way), so only the cases kill it; ps-any-argument (`ps -auxe`) and date-numeric-operand
# (`date 01010000` fails with EPERM for a non-root user) have no observable EFFECT: the first is an information leak into the output, the second
# needs root, so the real-program check cannot see them and only the known-answer cases kill them.
rpk=0; rpf=0
rpmutant() { # name old new : killed when shell_allow_realprog.py (default 300) exits non-zero on the mutated copy
  local n="$1" o="$2" w="$3" f="$T/r_$1.py"
  if [ "${#only[@]}" -gt 0 ]; then local hit=0 x; for x in "${only[@]}"; do [ "$x" = "rp:$n" ] && hit=1; done; [ "$hit" = 1 ] || return 0; fi
  python3 -I - "$SRC" "$f" "$o" "$w" <<'PY'
import sys
s = open(sys.argv[1]).read()
if s.count(sys.argv[3]) != 1:
    sys.stderr.write("pattern count %d\n" % s.count(sys.argv[3])); sys.exit(3)
open(sys.argv[2], "w").write(s.replace(sys.argv[3], sys.argv[4]))
PY
  [ $? = 0 ] || { rpf=$((rpf+1)); echo "FAIL rp:$n: pattern not found exactly once"; return 0; }
  if SHELL_ALLOW="$f" nice -n 15 python3 -I "$H/shell_allow_realprog.py" 300 >"$T/rp.out" 2>&1; then rpf=$((rpf+1)); echo "SURVIVED rp:$n (real-program check, 300 runs)"; else rpk=$((rpk+1)); echo "KILLED   rp:$n (real-program check, 300 runs)"; fi; }
if [ "${RP_MUTANTS:-1}" = 1 ]; then
rpmutant git-branch-name-creates $'        return p is not None and (not p or any(a in ("-l", "--list") for a in rest))\n    if sub == "describe"' $'        return p is not None\n    if sub == "describe"'
rpmutant git-tag-name-creates $'        return p is not None and (not p or any(a in ("-l", "--list") for a in rest))\n    if sub == "merge-base"' $'        return p is not None\n    if sub == "merge-base"'
rpmutant awk-any-program 'AWK_PROG.fullmatch(args[i]) is None' 'False'
rpmutant git-config-any-argument 'return len(rest) == 2 and rest[0] in ("--get", "--get-all") and' 'return True or'
rpmutant git-remote-any-subcommand 'return not rest                   #' 'return True                   #'
rpmutant git-stash-any-subcommand 'return rest == ["list"]' 'return True'
rpmutant git-log-output-option '"ignore-blank-lines": None,' '"ignore-blank-lines": None, "output": "arg",'
rpmutant uniq-input-and-output 'short_arg="fsw", pos_max=1)' 'short_arg="fsw", pos_max=2)'
rpmutant git-diff-ext-diff '"no-ext-diff": None,' '"no-ext-diff": None, "ext-diff": None,'
rpmutant sed-subst-execute-flag '[gpiI0-9]{0,4}' '[gpiIe0-9]{0,4}'
rpmutant find-delete-allowed '"-nouser": 0, "-nogroup": 0}' '"-nouser": 0, "-nogroup": 0, "-delete": 0}'
rpmutant redirect-any-file '        return target in ("/dev/null", "/dev/stderr", "/dev/stdout")' '        return True'
rpmutant touch-allowed '"command": v_command,' '"command": v_command, "touch": v_true,'
rpmutant printf-any-conversion 'return PRINTF_SPEC.sub("", args[0]).count("%") == 0' 'return True'
rpmutant glob-operand-any-verb 'if isinstance(a, Pat) and verb not in GLOB_SAFE:' 'if False:'
rpmutant go-version-allowed 'VERSION_TOOLS = frozenset("python python3 node cargo' 'VERSION_TOOLS = frozenset("python python3 node go cargo'
fi
echo "mutants: killed/other $pass, failed $fail; real-program-killed $rpk, failed $rpf"
fail=$((fail+rpf))
[ "$fail" = 0 ] && exit 0 || exit 1
