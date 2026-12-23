#!/usr/bin/env bash
# tests/test_full_suite_env_passthrough.sh -- the operator-declared environment passthrough of scripts/run_full_suite.sh
# (config/full_suite_env_passthrough.tsv, --env-passthrough FILE; CON-PENDING-OPERATOR-DECISIONS-1223).
#
# Oracle strategy: SPECIFIED (the file format and the fail-closed rules in the engine header comment and the runner guide) +
# DERIVED (the unit itself reports what it sees: `command -v` of a probe tool, the value of a probe variable). Every case builds
# a synthetic git root under mktemp and runs the real runner against it. Negative controls: the same unit WITHOUT the row must
# not see the tool or the variable. Paired mutations: tests/test_full_suite_env_passthrough_mutations.sh (FSR_RUNNER selects
# the runner under test). Every failing check prints a line that starts with `FAIL `. EVIDENCE CLASS gate-logic (section 11.4.289).
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
R=${FSR_RUNNER:-$HERE/scripts/run_full_suite.sh}
ENGINE="$(cd "$(dirname "$R")" && pwd)/full_suite/run_full_suite.py"
T=$(mktemp -d "${TMPDIR:-/tmp}/rfs_envpt.XXXXXX") || exit 2
: "${T:?}"
export FULL_SUITE_TMPDIR="$T"
. "$HERE/scripts/lib/safe_rm.sh" || exit 2
cleanup() { TMPDIR="$(dirname "$T")" safe_rm_rf "${T:?}" >/dev/null 2>&1; }
trap cleanup EXIT
pass=0; fail=0
PT_TMO=20  # host-limit: test-fixture per-unit timer of tiny synthetic units (they finish in well under a second; not a host capacity limit)
ok(){ pass=$((pass+1)); echo "ok   $1"; }
ko(){ fail=$((fail+1)); echo "FAIL $1"; }
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else ko "$1 (want '$3' got '$2')"; fi; }
has(){ if grep -qE -- "$2" "$3" 2>/dev/null; then ok "$1"; else ko "$1 (no /$2/ in $3)"; fi; }
hasnt(){ if grep -qE -- "$2" "$3" 2>/dev/null; then ko "$1 (unexpected /$2/ in $3)"; else ok "$1"; fi; }
gitc(){ git -C "$1" -c user.email=a@b -c user.name=t "${@:2}"; }
mkroot(){ mkdir -p "$1/tests/a" "$1/config"
  printf 'ceiling=2\nadopted_rows=2\n' > "$1/config/full_suite_excluded_ratchet_baseline.txt"
  git init -q "$1" && gitc "$1" add -A && gitc "$1" commit -q -m init; }
sut(){ local f="$1/$2"; mkdir -p "$(dirname "$f")"; shift 2; { echo '#!/usr/bin/env bash'; printf '%s\n' "$@"; } > "$f"; }
gen(){ bash "$R" --root "$1" --generate-manifest --write >/dev/null 2>&1; gitc "$1" add -A; gitc "$1" commit -q -m manifest; }
run(){ local r=$1 o=$2; shift 2; bash "$R" --root "$r" --out "$o" "$@" >"$o.log" 2>&1; RC=$?; }
verdict(){ python3 -I -c 'import json,sys
v=""
for l in open(sys.argv[1]+"/results.jsonl"):
    o=json.loads(l)
    if o.get("path")==sys.argv[2]: v=str(o.get("verdict"))
print(v)' "$1" "$2" 2>/dev/null; }
pt(){ local f="$1/config/full_suite_env_passthrough.tsv"; shift; : > "$f"; local l; for l in "$@"; do printf '%s\n' "${l//|/$'\t'}" >> "$f"; done; }

# fixture: a probe tool in a directory that is NOT on the caller PATH; a unit that needs the tool and a probe variable
mkdir -p "$T/pbin"; printf '#!/bin/sh\necho probe\n' > "$T/pbin/fsr_pt_tool"; chmod +x "$T/pbin/fsr_pt_tool"
B="$T/b"; mkroot "$B"
sut "$B" tests/a/test_tool.sh 'command -v fsr_pt_tool >/dev/null || { echo "tool not on PATH"; exit 1; }' 'echo "passed=1 failed=0"'
sut "$B" tests/a/test_var.sh '[ "${FSR_PT_VAR:-}" = vvv ] || { echo "var not passed"; exit 1; }' 'echo "passed=1 failed=0"'
sut "$B" tests/a/test_nosecret.sh '[ -z "${FSR_PT_VAR+x}" ] || { echo "leak"; exit 1; }' 'echo "passed=1 failed=0"'
gen "$B"

# 1 negative control: no passthrough file -> nothing passes
FSR_PT_VAR=vvv run "$B" "$T/o_none" --include-heavy --timeout "$PT_TMO"
chk "no file: the probe tool is not on the unit PATH" "$(verdict "$T/o_none" tests/a/test_tool.sh)" "FAIL"
chk "no file: the probe variable does not reach the unit" "$(verdict "$T/o_none" tests/a/test_var.sh)" "FAIL"
hasnt "no file: no passthrough line in the run output" 'env passthrough:' "$T/o_none.log"

# 2 default file: var + tool via searchdir
pt "$B" '# probe' 'var|FSR_PT_VAR' 'tool|fsr_pt_tool' "searchdir|$T/pbin"
FSR_PT_VAR=vvv run "$B" "$T/o_def" --include-heavy --timeout "$PT_TMO"
chk "default file: the tool found through a searchdir reaches the unit PATH" "$(verdict "$T/o_def" tests/a/test_tool.sh)" "PASS"
chk "default file: the named variable reaches the unit" "$(verdict "$T/o_def" tests/a/test_var.sh)" "PASS"
has "the run output names the variable that was set" 'env passthrough: vars=FSR_PT_VAR vars_unset=-' "$T/o_def.log"
hasnt "the variable VALUE is never logged" 'vvv' "$T/o_def.log"
# an unset variable and a missing tool are reported, never an error
pt "$B" 'var|FSR_PT_VAR' 'tool|fsr_pt_no_such_tool'
run "$B" "$T/o_miss" --include-heavy --timeout "$PT_TMO"
has "a tool that is not found is reported" 'tools_not_found=fsr_pt_no_such_tool' "$T/o_miss.log"
chk "an unset passthrough variable is not an error (the unit sees none)" "$(verdict "$T/o_miss" tests/a/test_nosecret.sh)" "PASS"

# 3 explicit file via --env-passthrough (not the default path)
rm -f "$B/config/full_suite_env_passthrough.tsv"
printf 'var\tFSR_PT_VAR\n' > "$T/explicit.tsv"
FSR_PT_VAR=vvv run "$B" "$T/o_exp" --include-heavy --timeout "$PT_TMO" --env-passthrough "$T/explicit.tsv"
chk "--env-passthrough FILE: the variable reaches the unit" "$(verdict "$T/o_exp" tests/a/test_var.sh)" "PASS"
run "$B" "$T/o_nofile" --include-heavy --timeout "$PT_TMO" --env-passthrough "$T/absent.tsv"
chk "--env-passthrough with a missing file stops the run (exit 2)" "$RC" "2"

# 4 fail closed
bad(){ # $1 label $2 exit want, rest: rows
  local l=$1 w=$2; shift 2; printf '%s\n' "$@" | sed 's/|/\t/' > "$T/bad.tsv"
  run "$B" "$T/o_bad" --include-heavy --timeout "$PT_TMO" --env-passthrough "$T/bad.tsv"
  chk "$l" "$RC" "$w"; }
bad "unknown kind is refused" 2 'what|X'
bad "a secret-looking variable (TOKEN) is refused" 2 'var|MY_API_TOKEN'
bad "a secret-looking variable (KEY, lower case) is refused" 2 'var|my_ssh_key'
bad "a secret-looking variable (SECRET) is refused" 2 'var|APP_SECRET_VALUE'
bad "a secret-looking variable (PASSWORD) is refused" 2 'var|DB_PASSWORD'
bad "a bad variable name is refused" 2 'var|1BAD'
bad "a relative searchdir is refused" 2 'searchdir|relative/dir'
bad "a searchdir with .. is refused" 2 'searchdir|/usr/../tmp'
bad "a duplicate row is refused" 2 'var|FSR_PT_VAR' 'var|FSR_PT_VAR'
bad "a tool name with a slash is refused" 2 'tool|../evil'
printf 'var\tFSR_PT_VAR\textra\n' > "$T/bad.tsv"
run "$B" "$T/o_bad" --include-heavy --timeout "$PT_TMO" --env-passthrough "$T/bad.tsv"; chk "a row with three columns is refused" "$RC" "2"
run "$B" "$T/o_bad2" --include-heavy --timeout "$PT_TMO" --env-extra MY_API_TOKEN; chk "--env-extra with a secret-looking name is refused" "$RC" "2"
has "the refusal names the deny pattern" 'deny pattern' "$T/o_bad2.log"

# 5 the shipped file parses and holds exactly the declared names
python3 -I - "$ENGINE" "$HERE/config/full_suite_env_passthrough.tsv" <<'PY' >"$T/shipped.out" 2>&1
import importlib.util, sys
spec = importlib.util.spec_from_file_location("fsr", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
v, t, d = m.load_env_passthrough(sys.argv[2])
print("vars", ",".join(v)); print("tools", ",".join(t)); print("searchdirs", len(d))
PY
has "the shipped file lists PUPPETEER_CACHE_DIR and nothing session-bus related" '^vars PUPPETEER_CACHE_DIR$' "$T/shipped.out"
hasnt "the shipped file does not pass the session bus or runtime dir" 'XDG_RUNTIME_DIR|DBUS' "$T/shipped.out"
has "the shipped file lists sqlite3 and mmdc" '^tools sqlite3,mmdc$' "$T/shipped.out"

# 6 reported names: only variables actually set are logged as passed (F5)
pt "$B" 'var|FSR_PT_VAR'
run "$B" "$T/o_unsetlog" --include-heavy --timeout "$PT_TMO"
has "an unset variable is reported as unset, not as passed" 'env passthrough: vars=- vars_unset=FSR_PT_VAR' "$T/o_unsetlog.log"

# 7 one refusal case per deny word, per whole-word, per exact name (F2, F3)
for w in TOKEN KEY SECRET PASSWORD PASSWD PASSPHRASE PASSFILE CREDENTIAL COOKIE BEARER AUTH; do
  bad "deny substring $w (lower case, embedded) is refused" 2 "var|my_$(echo "$w" | tr A-Z a-z)_x"; done
for w in PAT PWD PW PASS DSN URL URI CERT SESSION; do bad "deny whole word $w is refused" 2 "var|MY_${w}"; done
for w in PATH HOME TMPDIR LD_PRELOAD LD_LIBRARY_PATH BASH_ENV ENV PYTHONPATH PYTHONSTARTUP NODE_OPTIONS IFS SHELLOPTS PS4; do bad "exact name $w is refused" 2 "var|$w"; done
bad "DBUS_SESSION_BUS_ADDRESS is refused" 2 'var|DBUS_SESSION_BUS_ADDRESS'
bad "a searchdir containing a colon is refused" 2 'searchdir|/usr/bin:relative'
# negative controls: look-alikes that are not deny words pass the parser
printf 'var\tXDG_RUNTIME_DIR\nvar\tFSR_PATHOLOGY\nvar\tPUPPETEER_CACHE_DIR\n' > "$T/ok.tsv"
run "$B" "$T/o_okn" --include-heavy --timeout "$PT_TMO" --env-passthrough "$T/ok.tsv"; chk "look-alike names (XDG_RUNTIME_DIR, PATHOLOGY) are accepted (opt-in route; any code but the refusal 2)" "$([ "$RC" -ne 2 ] && echo ok || echo refused)" "ok"
printf 'var\tFSR_PT_VAR\n\377\376bad\n' > "$T/utf.tsv"
run "$B" "$T/o_utf" --include-heavy --timeout "$PT_TMO" --env-passthrough "$T/utf.tsv"; chk "a non-UTF-8 file stops the run with exit 2" "$RC" "2"
has "the non-UTF-8 refusal says so" 'not valid UTF-8' "$T/o_utf.log"

# 8 PATH handling and search order, through the engine functions (F6, F7)
python3 -I - "$ENGINE" "$T" <<'PY' >"$T/fn.out" 2>&1
import importlib.util, os, sys, tempfile
spec = importlib.util.spec_from_file_location("fsr", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
T = sys.argv[2]
def mk(d, name, exe=True):
    os.makedirs(d, exist_ok=True); f = os.path.join(d, name); open(f, "w").write("#!/bin/sh\n"); os.chmod(f, 0o755 if exe else 0o644)
A, B2, C, D = (os.path.join(T, x) for x in ("dA", "dB", "dC", "dD"))
mk(A, "t1"); mk(B2, "t1"); mk(B2, "t2"); mk(C, "t3"); mk(C, "t4"); mk(D, "noexec", exe=False)
# executable check: a non-executable file is not a tool
d, miss = m.resolve_tool_dirs(["noexec"], [D], "/usr/bin")
print("noexec", d, miss)
# caller PATH wins over searchdirs: t1 is on the caller PATH (A) and in B2: B2 not added
d, miss = m.resolve_tool_dirs(["t1"], [B2], A)
print("precedence", d, miss)
# only the directories that hold a found tool are added, searchdirs with nothing needed are not
d, miss = m.resolve_tool_dirs(["t2"], [C, B2, D], "/usr/bin")
print("onlyfound", d == [B2], miss)
# dedupe: two tools in one directory add it once; a directory already on PATH is not added
d, miss = m.resolve_tool_dirs(["t3", "t4"], [C], "/usr/bin")
print("dedupe", d == [C])
d, miss = m.resolve_tool_dirs(["t3"], [C], C)
print("onpath", d)
# unit PATH: appended AFTER the caller PATH (never prepended), no duplicates; empty PATH is treated as unset
for k in ("PATH",):
    os.environ[k] = "/usr/bin:/bin"
m.PASSTHROUGH_PATH[:] = [C, "/bin"]
env = m.unit_env(os.path.join(T, "h1"), "tok", "bash", [], None, None)
print("order", env["PATH"])
os.environ["PATH"] = ""
env = m.unit_env(os.path.join(T, "h2"), "tok", "bash", [], None, None)
print("emptypath", env["PATH"])
PY
has "a non-executable file is not found as a tool" "^noexec \[\] \['noexec'\]$" "$T/fn.out"
has "the caller PATH wins over a searchdir holding the same tool" "^precedence \[\] \[\]$" "$T/fn.out"
has "only directories that hold a needed tool are added" '^onlyfound True \[\]$' "$T/fn.out"
has "two tools in one directory add it once" '^dedupe True$' "$T/fn.out"
has "a directory already on the caller PATH is not added" "^onpath \[\]$" "$T/fn.out"
has "tool directories are APPENDED to the unit PATH, deduplicated" "^order /usr/bin:/bin:$T/dC$" "$T/fn.out"
has "an empty caller PATH gives the default PATH plus the directories, no leading empty entry" "^emptypath /usr/local/bin:/usr/bin:/bin:$T/dC$" "$T/fn.out"

# 9 the passthrough file is part of the resume key (F11): a PASS recorded WITH the file is not resumed in a run WITHOUT it
printf 'var\tFSR_PT_VAR\n' > "$T/rk.tsv"
rm -f "$B/config/full_suite_env_passthrough.tsv"
FSR_PT_VAR=vvv run "$B" "$T/o_rk" --include-heavy --timeout "$PT_TMO" --env-passthrough "$T/rk.tsv"
chk "resume key: first run with the file passes" "$(verdict "$T/o_rk" tests/a/test_var.sh)" "PASS"
FSR_PT_VAR=vvv run "$B" "$T/o_rk" --include-heavy --timeout "$PT_TMO"
chk "resume key: a later run without the file does not reuse the PASS" "$(verdict "$T/o_rk" tests/a/test_var.sh)" "FAIL"

# 10 N1: a rejected cell or value is never echoed (it may hold a secret)
FAKE=FAKEVALUE123
badlog(){ # badlog <label> <file-row-text> : exit 2 and the fake value absent from the log
  printf '%b\n' "$2" > "$T/echo.tsv"
  run "$B" "$T/o_echo" --include-heavy --timeout "$PT_TMO" --env-passthrough "$T/echo.tsv"
  chk "$1: refused (exit 2)" "$RC" "2"; hasnt "$1: the rejected value is not echoed" "$FAKE" "$T/o_echo.log"; }
badlog "a var cell that holds NAME=value" "var\\tMY_NAME=$FAKE"
badlog "a var cell that holds a value with a space" "var\\tMY NAME $FAKE"
badlog "an unknown kind that is a value" "$FAKE\\tX"
badlog "a tool cell that holds a value" "tool\\t$FAKE/x y"
badlog "a three column row with a value" "var\\tFSR_PT_VAR\\t$FAKE"
run "$B" "$T/o_echo2" --include-heavy --timeout "$PT_TMO" --env-extra "GITHUB_TOKEN=$FAKE"
chk "--env-extra NAME=value: refused (exit 2)" "$RC" "2"; hasnt "--env-extra NAME=value: the value is not echoed" "$FAKE" "$T/o_echo2.log"
run "$B" "$T/o_echo3" --include-heavy --timeout "$PT_TMO" --env-extra "FSR_OK_NAME=$FAKE"
chk "--env-extra with a harmless name and a value: refused (exit 2)" "$RC" "2"; hasnt "--env-extra with a harmless name and a value: the value is not echoed" "$FAKE" "$T/o_echo3.log"

# 11 N2: whole words and exact names are matched case-insensitively
for n in my_pat my_pwd db_url my_dsn my_session my_cert path home ld_preload tmpdir pythonpath ps4 ifs; do bad "lower case $n is refused" 2 "var|$n"; done
bad "mixed case My_Pat is refused" 2 'var|My_Pat'

# 12 N3: the resume key holds the resolved directories, the file bytes, and the search finds every tool
mkdir -p "$T/k1" "$T/k2"
mkctr(){ # mkctr <relpath> <counter-file> : a unit that records each run and fails from the second run on
  sut "$B" "$1" "echo x >> '$2'" "[ \"\$(wc -l < '$2')\" -lt 2 ] || { echo 'ran again'; exit 1; }" 'echo "passed=1 failed=0"'; }
safe_rm_rf "$B/tests/a"; mkdir -p "$B/tests/a"; mkctr tests/a/test_ctr_dirs.sh "$T/ctr_dirs"; mkctr tests/a/test_ctr_bytes.sh "$T/ctr_bytes"; gen "$B"
rm -f "$B/config/full_suite_env_passthrough.tsv" "$T/ctr_dirs" "$T/ctr_bytes"
printf '#!/bin/sh\necho 2\n' > "$T/k2/fsr_pt_k"; chmod +x "$T/k2/fsr_pt_k"
printf 'tool\tfsr_pt_k\nsearchdir\t%s\nsearchdir\t%s\n' "$T/k1" "$T/k2" > "$T/rk2.tsv"
run "$B" "$T/o_rd" --include-heavy --timeout "$PT_TMO" --only tests/a/test_ctr_dirs.sh --env-passthrough "$T/rk2.tsv"
chk "resolved dirs: first run passes" "$(verdict "$T/o_rd" tests/a/test_ctr_dirs.sh)" "PASS"
rm -f "$T/k2/fsr_pt_k"; printf '#!/bin/sh\necho 1\n' > "$T/k1/fsr_pt_k"; chmod +x "$T/k1/fsr_pt_k"
run "$B" "$T/o_rd" --include-heavy --timeout "$PT_TMO" --only tests/a/test_ctr_dirs.sh --env-passthrough "$T/rk2.tsv"
chk "resolved dirs: same file bytes, other resolved directory -> the unit runs again (not resumed)" "$(verdict "$T/o_rd" tests/a/test_ctr_dirs.sh)" "FAIL"
printf 'var\tFSR_PT_VAR\n' > "$T/rb.tsv"
run "$B" "$T/o_rb" --include-heavy --timeout "$PT_TMO" --only tests/a/test_ctr_bytes.sh --env-passthrough "$T/rb.tsv"
chk "file bytes: first run passes" "$(verdict "$T/o_rb" tests/a/test_ctr_bytes.sh)" "PASS"
printf 'var\tFSR_PT_VAR\n# one more comment line, same variables, same directories\n' > "$T/rb.tsv"
run "$B" "$T/o_rb" --include-heavy --timeout "$PT_TMO" --only tests/a/test_ctr_bytes.sh --env-passthrough "$T/rb.tsv"
chk "file bytes: other bytes, same names and dirs -> the unit runs again (not resumed)" "$(verdict "$T/o_rb" tests/a/test_ctr_bytes.sh)" "FAIL"
# the search continues after the first directory that is added
mkdir -p "$T/s1" "$T/s2"; printf '#!/bin/sh\n:\n' > "$T/s1/fsr_pt_s1"; printf '#!/bin/sh\n:\n' > "$T/s2/fsr_pt_s2"; chmod +x "$T/s1/fsr_pt_s1" "$T/s2/fsr_pt_s2"
safe_rm_rf "$B/tests/a"; mkdir -p "$B/tests/a"; sut "$B" tests/a/test_two.sh 'command -v fsr_pt_s1 >/dev/null && command -v fsr_pt_s2 >/dev/null || { echo "a tool is missing"; exit 1; }' 'echo "passed=1 failed=0"'; gen "$B"
printf 'tool\tfsr_pt_s1\ntool\tfsr_pt_s2\nsearchdir\t%s\nsearchdir\t%s\n' "$T/s1" "$T/s2" > "$T/two.tsv"
run "$B" "$T/o_two" --include-heavy --timeout "$PT_TMO" --env-passthrough "$T/two.tsv"
chk "two tools in two searchdirs: both reach the unit PATH" "$(verdict "$T/o_two" tests/a/test_two.sh)" "PASS"
has "two tools in two searchdirs: tool_dirs=2" 'tool_dirs=2 ' "$T/o_two.log"

# 13 R2 (review round 3): `--env-extra=NAME=value` and `--env-extra FOO value` must not print the value; R6/S2: a bad searchdir cell is not echoed
run "$B" "$T/o_echo4" --include-heavy --timeout "$PT_TMO" "--env-extra=GITHUB_TOKEN=$FAKE"
chk "--env-extra=NAME=value: refused (exit 2)" "$RC" "2"; hasnt "--env-extra=NAME=value: the value is not echoed" "$FAKE" "$T/o_echo4.log"
has "--env-extra=NAME=value: the option part before the = is named" 'unknown arg: --env-extra' "$T/o_echo4.log"
hasnt "--env-extra=NAME=value: the secret-looking name after the = is not echoed either" 'GITHUB_TOKEN' "$T/o_echo4.log"
run "$B" "$T/o_echo5" --include-heavy --timeout "$PT_TMO" --env-extra FSR_OK_NAME "$FAKE"
chk "--env-extra NAME value (positional value): refused (exit 2)" "$RC" "2"; hasnt "--env-extra NAME value: the positional value is not echoed" "$FAKE" "$T/o_echo5.log"
run "$B" "$T/o_echo6" --include-heavy --timeout "$PT_TMO" "$FAKE"
chk "a lone positional word: refused (exit 2)" "$RC" "2"; hasnt "a lone positional word is not echoed" "$FAKE" "$T/o_echo6.log"
badlog "a relative searchdir that holds a value" "searchdir\\t$FAKE/rel"
badlog "a searchdir with .. that holds a value" "searchdir\\t/$FAKE/../x"
badlog "a searchdir with a colon that holds a value" "searchdir\\t/$FAKE:x"

# 14 R6/S6: the resume key holds the file BYTES, not the file length (same length, other bytes -> the unit runs again)
safe_rm_rf "$B/tests/a"; mkdir -p "$B/tests/a"; mkctr tests/a/test_ctr_len.sh "$T/ctr_len"; gen "$B"
rm -f "$T/ctr_len"
printf 'var\tFSR_PT_VAR\n# aaaaaaaa\n' > "$T/rl.tsv"
run "$B" "$T/o_rl" --include-heavy --timeout "$PT_TMO" --only tests/a/test_ctr_len.sh --env-passthrough "$T/rl.tsv"
chk "file bytes (same length): first run passes" "$(verdict "$T/o_rl" tests/a/test_ctr_len.sh)" "PASS"
printf 'var\tFSR_PT_VAR\n# bbbbbbbb\n' > "$T/rl.tsv"
run "$B" "$T/o_rl" --include-heavy --timeout "$PT_TMO" --only tests/a/test_ctr_len.sh --env-passthrough "$T/rl.tsv"
chk "file bytes: other bytes, SAME length -> the unit runs again (not resumed)" "$(verdict "$T/o_rl" tests/a/test_ctr_len.sh)" "FAIL"

# 15 B2 / F1 (review of PR 118): a word that starts with `-` can be a value; only a KNOWN option is ever named; a refused secret name never prints a value
run "$B" "$T/o_echo7" --include-heavy --timeout "$PT_TMO" --env-extra FSR_OK_NAME "-$FAKE"
chk "--env-extra NAME -VALUE: refused (exit 2)" "$RC" "2"; hasnt "--env-extra NAME -VALUE: the dash-value is not echoed" "$FAKE" "$T/o_echo7.log"
run "$B" "$T/o_echo8" --include-heavy --timeout "$PT_TMO" --env-extra FSR_OK_NAME "--$FAKE"
chk "--env-extra NAME --VALUE: refused (exit 2)" "$RC" "2"; hasnt "--env-extra NAME --VALUE: the double-dash value is not echoed" "$FAKE" "$T/o_echo8.log"
run "$B" "$T/o_echo9" --include-heavy --timeout "$PT_TMO" "--$FAKE=more"
hasnt "an unknown option with =value is not echoed" "$FAKE" "$T/o_echo9.log"
( export MY_API_TOKEN="$FAKE"; run "$B" "$T/o_sec" --include-heavy --timeout "$PT_TMO" --env-extra MY_API_TOKEN )
has "a secret-looking name is refused" 'deny pattern' "$T/o_sec.log"; hasnt "the refusal never prints the variable's value" "$FAKE" "$T/o_sec.log"
printf 'var\tMY_API_TOKEN\n' > "$T/sec.tsv"
( export MY_API_TOKEN="$FAKE"; run "$B" "$T/o_sec2" --include-heavy --timeout "$PT_TMO" --env-passthrough "$T/sec.tsv" )
has "a secret-looking row is refused" 'deny pattern' "$T/o_sec2.log"; hasnt "the row refusal never prints the variable's value" "$FAKE" "$T/o_sec2.log"
echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
