#!/usr/bin/env bash
# tests/test_full_suite_env_passthrough_mutations.sh -- paired mutation test (section 1.1) for the operator-declared
# environment passthrough of scripts/full_suite/run_full_suite.py (config/full_suite_env_passthrough.tsv), run through
# tests/test_full_suite_env_passthrough.sh (selected with FSR_RUNNER). Same harness shape as
# tests/test_run_full_suite_unit_timeouts_mutations.sh: each mutant is ONE exact replacement in a COPY of the runner tree and
# counts as killed only when the mutated engine compiles, the suite exits non-zero and its log has a line starting `FAIL `.
# The control and the NO-OP mutant (must NOT be killed) must pass.
# ENV  RFS_UT_MUT_JOBS  parallel mutants (default 2)   RFS_UT_MUT_ONLY  comma separated ids
# EXIT 0 every mutant killed as declared and both controls pass; 1 otherwise; 2 setup error.
# EVIDENCE CLASS  gate-logic only (section 11.4.289).
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 2
root=$(cd "$here/.." && pwd) || exit 2
suite=$here/test_full_suite_env_passthrough.sh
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
  'EP1 the deny pattern is not applied to the file|killed|        ENV_DENY.search(name)|||        False'
  'EP2 the deny pattern is not applied to --env-extra|killed|            env_name_ok(v, "--env-extra")|||            pass'
  'EP3 an unknown kind is skipped instead of refused|killed|            raise Fatal(2, f"{path}:{n}: unknown kind (var, tool, searchdir)")|||            continue'
  'EP4 a duplicate row is accepted|killed|        if val in tgt:|||        if False:'
  'EP5 a relative searchdir is accepted|killed|            if not os.path.isabs(val) or ".." in val.split("/") or ":" in val:|||            if False:'
  'EP6 the tool directory is never appended to the unit PATH|killed|    if PASSTHROUGH_PATH:|||    if False:'
  'EP7 variable rows are not added to the passed names|killed|            extras.extend(v for v in pvars if v not in extras)|||            pass'
  'EP8 a missing explicit file is ignored|killed|        if passthrough or os.path.isfile(ptfile):|||        if os.path.isfile(ptfile):'
  'EP9 the variable value is logged|killed|tool_dirs={len(dirs)}|||tool_dirs={len(dirs)} v={os.environ.get(pvars[0], "") if pvars else ""}'
  'EP10 a row with the wrong column count is accepted|killed|        if len(cols) != 2 or not cols[1] or cols[1] != cols[1].strip():|||        if len(cols) < 2:'
  'EP11 a tool found nowhere is an error|killed|            missing.append(t)|||            raise Fatal(2, "tool missing")'
  'EP12 CREDENTIAL dropped from the deny pattern|killed|PASSPHRASE|PASSFILE|CREDENTIAL|COOKIE|BEARER|AUTH)", re.I|||PASSPHRASE|PASSFILE|COOKIE|BEARER|AUTH)", re.I'
  'EP13 PASSWD dropped from the deny pattern|killed|PASSWORD|PASSWD|PASSPHRASE|||PASSWORD|PASSPHRASE'
  'EP14 PASSPHRASE dropped from the deny pattern|killed|PASSWD|PASSPHRASE|PASSFILE|||PASSWD|PASSFILE'
  'EP15 the deny words are not applied|killed|        or any(w in ENV_DENY_WORDS for w in name.upper().split("_"))|||        or False'
  'EP16 the exact names are not applied|killed|        or name.upper() in ENV_DENY_EXACT|||        or False'
  'EP17 tool directories are PREPENDED to the unit PATH|killed|        env["PATH"] = ":".join([env["PATH"]] + [d for d in PASSTHROUGH_PATH if d not in env["PATH"].split(":")])|||        env["PATH"] = ":".join([d for d in PASSTHROUGH_PATH if d not in env["PATH"].split(":")] + [env["PATH"]])'
  'EP18 no dedupe against the unit PATH|killed|[d for d in PASSTHROUGH_PATH if d not in env["PATH"].split(":")]|||[d for d in PASSTHROUGH_PATH]'
  'EP19 the executable bit is not checked|killed|            if os.path.isfile(f) and os.access(f, os.X_OK):|||            if os.path.isfile(f):'
  'EP20 searchdirs win over the caller PATH|killed|        for d in have + list(searchdirs):|||        for d in list(searchdirs) + have:'
  'EP22 an empty caller PATH keeps the empty value|killed|    if not env.get("PATH"):|||    if "PATH" not in env:'
  'EP23 a colon in a searchdir is accepted|killed| or ":" in val:|||:'
  'EP24 a non-UTF-8 file escapes as an uncaught error|killed|    except UnicodeDecodeError:|||    except ZeroDivisionError:'
  'EP25 the file is not part of the resume key|killed|    if PT_KEY:|||    if False:'
  'EP26 the log names variables that are not set|killed|            setv = [v for v in pvars if v in os.environ]|||            setv = list(pvars)'
  'EP27 env_name_ok echoes the rejected text|killed|        raise Fatal(2, f"bad {what} name (the rejected text is not echoed: it may hold a value)")|||        raise Fatal(2, f"bad {what} name {name!r}")'
  'EP28 --env-extra echoes the rejected text|killed|                raise Fatal(2, "bad --env-extra name (the rejected text is not echoed: it may hold a value)")|||                raise Fatal(2, f"bad --env-extra name {v!r}")'
  'EP29 an unknown kind echoes the cell|killed|            raise Fatal(2, f"{path}:{n}: unknown kind (var, tool, searchdir)")|||            raise Fatal(2, f"{path}:{n}: unknown kind {kind!r}")'
  'EP30 a bad tool name echoes the cell|killed|                raise Fatal(2, f"{path}:{n}: bad tool name")|||                raise Fatal(2, f"{path}:{n}: bad tool name {val!r}")'
  'EP31 the whole-word check is case-sensitive|killed|name.upper().split("_")|||name.split("_")'
  'EP32 the exact-name check is case-sensitive|killed|        or name.upper() in ENV_DENY_EXACT|||        or name in ENV_DENY_EXACT'
  'EP33 the resolved directories are not in the resume key|killed|            PT_KEY.append("\0".join(dirs).encode())|||            pass'
  'EP34 the file bytes are not in the resume key|killed|        PT_KEY.append(raw)|||        pass'
  'EP35 the tool search stops after the first directory added|killed|            dirs.append(found)|||            dirs.append(found); break'
  'EP36 the resume key holds the file length, not its bytes|killed|        PT_KEY.append(raw)|||        PT_KEY.append(str(len(raw)).encode())'
  'EP37 an unknown option echoes its whole text (value after the =)|killed|            shown = name if name in known_options() else None|||            shown = x'
  'EP38 a word that is not an option is echoed|killed|f"unknown arg: {shown}" if shown else "unknown or unexpected argument (not echoed: it may hold a value)"|||f"unknown arg: {shown or x}"'
  'EP39 a bad searchdir cell is echoed|killed|{path}:{n}: searchdir must be absolute|||{path}:{n}: searchdir {val!r} must be absolute'
  'EP40 any word starting with a dash is echoed (B2)|killed|            shown = name if name in known_options() else None|||            shown = name if x.startswith("-") else None'
  'EP41 the secret-name refusal prints the variable value (F1)|killed|matches the secret deny pattern and is never passed")|||matches the secret deny pattern and is never passed {os.environ.get(name)!r}")'
  'EP0 no-op: a comment appended to the name pattern line (must NOT be killed)|survives|TOOL_NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._+-]*$")|||TOOL_NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._+-]*$")  # no-op'
)

mkcopy() { # mkcopy <dest-root> : the runner tree
  mkdir -p "$1/scripts" || return 1
  cp "$root/scripts/run_full_suite.sh" "$1/scripts/" && cp -R "$root/scripts/full_suite" "$1/scripts/full_suite" && cp -R "$root/scripts/lib" "$1/scripts/lib"
}
apply() { # apply <engine> <old> <new>: exactly one occurrence
  python3 -I - "$1" "$2" "$3" <<'PY'
import sys
p, old, new = sys.argv[1:4]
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
