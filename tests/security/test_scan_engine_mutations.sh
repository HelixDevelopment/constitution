#!/usr/bin/env bash
# test_scan_engine_mutations.sh -- the mutation suite of the scan engine (design rev 3, section 7.4, T22).
# Purpose: each row puts ONE defect back into a COPY of the engine tree (scripts + config/security) and runs the
# named killer tests (tests/security/test_scan_engine_<name>.sh, which take the engine copy as first argument) against
# it. K row: some killer must FAIL (exit non-zero), else SURVIVED (the suite fails). E row: a recorded
# behaviour-equivalent mutant (design 7.4): it must survive every killer; killed means the equivalence claim is
# wrong. The unmutated copy must pass every killer first (control). A replacement must match exactly once (else BROKEN).
# Rows of design 7.4 that are NOT in the table below are listed at the end of the run as NOT-RUN with the reason:
# nothing is counted as killed for them, and the final line states how many.
# Needs the real scanner for the real-binary killers: SCAN_ENGINE_GITLEAKS; without it the suite prints SKIP, exit 0.
# Usage: bash tests/security/test_scan_engine_mutations.sh [ID ...]
# Exit: 0 every selected K killed, every E survived, control passes; 1 otherwise; 2 environment error.
set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
command -v python3 >/dev/null 2>&1 || { echo "env: python3 missing" >&2; exit 2; }
[ -n "${SCAN_ENGINE_GITLEAKS:-}" ] || { echo "SKIP: needs SCAN_ENGINE_GITLEAKS (real scanner)"; exit 0; }
SEL=" $* "; NSEL=$#
tmp="$(mktemp -d)"; trap 'rm -rf "${tmp:?}"' EXIT
# Row kinds: K (must be killed), E (recorded behaviour-equivalent, must survive), O (OWED killer: the design 7.4 killer needs a fixture or
# needle kind that is not built yet; it is EXPECTED to survive today, is counted and printed separately, and is NEVER counted as killed; if it is
# killed the suite fails with OWED-NOW-KILLED so the row gets promoted to K). Dispositions recorded 2026-12-21 from the first full run:
#   SM1   K  killed by cli C13 (symlink-to-file type change; added with this run)
#   SM2b  K  was E; the gitleaks matrix pins the log option string exactly, so dropping --no-textconv is detected (the claim "equivalent" was wrong)
#   SM4   O  skip read-back: the shallow-source fixture is also refused by the engine's own shallow checks, so no current case isolates the read-back
#   SM13  O  re-encoded-header kind: no needle of that kind is built (design 7.4 needle list, OWED)
#   SM19  O  diff-merges=first-parent: needs the evil-merge needle kind (OWED)
#   SM31  E  the default of scan_history(alt_fail=) is never used: both callers pass alt_fail explicitly
#   SM45  E  rc 0 with the needles planted always ends in an empty report array, which the next check (`not data`) rejects with the same reason
cat > "$tmp/mutants.tsv" <<'EOF'
SM1	K	needles cli h	scripts/security/lib/scan_engine.py	'"--all --full-history -m --text --no-textconv --no-color --no-ext-diff --no-renames"'	'"--all --full-history -m --text --no-textconv --no-color --no-ext-diff --no-renames --diff-filter=tuxdb"'
SM2a	K	gitleaks needles cli h	scripts/security/lib/scan_engine.py	'"--all --full-history -m --text --no-textconv --no-color --no-ext-diff --no-renames"'	'"--all --full-history -m --no-textconv --no-color --no-ext-diff --no-renames"'
SM2b	K	gitleaks needles cli h	scripts/security/lib/scan_engine.py	'"--all --full-history -m --text --no-textconv --no-color --no-ext-diff --no-renames"'	'"--all --full-history -m --text --no-color --no-ext-diff --no-renames"'
SM2c	K	gitleaks needles cli h	scripts/security/lib/scan_engine.py	'"--all --full-history -m --text --no-textconv --no-color --no-ext-diff --no-renames"'	'"--all --full-history --text --no-textconv --no-color --no-ext-diff --no-renames"'
SM4	O	transfer h	scripts/security/lib/scan_engine.py	'        _readback(ctx, m, pairs)\n    except EngineError as e:\n        _note(collect, e.reason, e.detail)\n    n_orphan = n_alt = 0'	'        pass\n    except EngineError as e:\n        _note(collect, e.reason, e.detail)\n    n_orphan = n_alt = 0'
SM5	K	transfer h	scripts/security/lib/scan_engine.py	'    if gone:\n        _note(collect, "superset-violation"'	'    if False:\n        _note(collect, "superset-violation"'
SM6	K	transfer needles h	scripts/security/lib/scan_engine.py	'    if reach != have:\n'	'    if False:\n'
SM7	K	transfer h	scripts/security/lib/scan_engine.py	'    for k in ("refs", "objs", "stored"):\n        if a[k] != b[k]:'	'    for k in ():\n        if a[k] != b[k]:'
SM11	K	wrap needles	scripts/security/lib/scan_engine.py	'            if typ in ("commit", "tag"):'	'            if typ == "commit":'
SM12a	K	wrap needles	scripts/security/lib/scan_engine.py	'                for nm in _tree_names(raw, id_len):'	'                for nm in ():'
SM12b	K	wrap needles	scripts/security/lib/scan_engine.py	'    for oid, ref in ref_rows:\n        kinds'	'    for oid, ref in ():\n        kinds'
SM13	O	wrap needles	scripts/security/lib/scan_engine.py	'                        kinds["reencoded"].extend('	'                        (lambda *_a: None)('
SM15	K	runner gitleaks	scripts/security/lib/scan_runner.py	'    return {\n        "PATH": "%s:/usr/bin:/bin" % os.path.dirname(git),'	'    return {**os.environ,\n        "PATH": "%s:/usr/bin:/bin" % os.path.dirname(git),'
SM16	K	gitleaks	scripts/security/lib/scan_engine.py	'    for stale in (report,):'	'    for stale in ():'
SM17	K	verdict	scripts/security/lib/scan_engine.py	'    elif fails:\n        v = "FAIL"\n    elif incs:\n        v = "INCONCLUSIVE"'	'    elif incs:\n        v = "INCONCLUSIVE"\n    elif fails:\n        v = "FAIL"'
SM17b	K	verdict	scripts/security/lib/scan_engine.py	'    if errs:\n        v = "ERROR"'	'    if errs and not fails:\n        v = "ERROR"'
SM18	K	needles wrap cli	scripts/security/lib/scan_engine.py	'("log.showRoot", "true")'	'("log.showRoot", "false")'
SM19	O	needles cli	scripts/security/lib/scan_engine.py	'"--all --full-history -m --text --no-textconv --no-color --no-ext-diff --no-renames"'	'"--all --full-history -m --text --no-textconv --no-color --no-ext-diff --no-renames --diff-merges=first-parent"'
SM20	K	runner discovery	scripts/security/lib/scan_runner.py	'"-c", "core.fsmonitor=false", '	''
SM23	K	gitleaks cli	scripts/security/lib/scan_engine.py	'"-c", config, "-i", ignore,'	'"-i", ignore,'
SM24	K	gitleaks cli	scripts/security/lib/scan_engine.py	'"--exit-code", "9",'	'"--max-target-megabytes", "1", "--exit-code", "9",'
SM28	K	gitleaks validate	scripts/security/lib/scan_engine.py	'"--exit-code", "9",'	'"--exit-code", "1",'
SM31	E	alternates classify h	scripts/security/lib/scan_engine.py	'object_allow=None, alt_fail=False, flag_refs=False):'	'object_allow=None, alt_fail=True, flag_refs=False):'
SM32	K	gitleaks cli needles	scripts/security/lib/scan_engine.py	'"--ignore-gitleaks-allow",'	''
SM33	K	classify	scripts/security/lib/scan_engine.py	'(f.get("source_id"), f.get("RuleID")) in allowed'	'f.get("RuleID") in {r for _s, r in allowed}'
SM42	K	classify	scripts/security/lib/scan_engine.py	'key = (f.get("RuleID"), h, f.get("source_id"))'	'key = (f.get("RuleID"), "same", f.get("source_id"))'
SM45	E	validate	scripts/security/lib/scan_engine.py	'    if res.rc == 0:\n        raise EngineError("scanner-report-inconsistent", "rc 0 with needles planted")'	'    if False:\n        raise EngineError("scanner-report-inconsistent", "rc 0 with needles planted")'
SM41	K	validate	scripts/security/lib/scan_engine.py	'r"^\\d{1,2}:\\d{2}(AM|PM) WRN leaks found: (\\d+)$"'	'r"^(.*)WRN leaks found: (\\d+)$"'
SM-LT	K	cli	scripts/security/lib/scan_engine.py	'    loose_trees = sorted(o for o, t in types.items() if t == "tree" and o not in seen)'	'    loose_trees = []'
SM-RM1	K	verdict h	scripts/security/lib/scan_engine.py	'FAIL_CLASSES = ("src", "orphan", "wrap", "meta")'	'FAIL_CLASSES = ("src", "orphan", "wrap")'
SM-RM15	K	verdict h	scripts/security/lib/scan_engine.py	'{"PASS": 0, "FAIL": 1, "INCONCLUSIVE": 3}.get(v)'	'{"PASS": 0, "FAIL": 1, "INCONCLUSIVE": 0}.get(v)'
SM-RM1h	K	h	scripts/security/lib/scan_engine.py	'FAIL_CLASSES = ("src", "orphan", "wrap", "meta")'	'FAIL_CLASSES = ("src", "orphan", "wrap")'
SM-RM15h	K	h	scripts/security/lib/scan_engine.py	'{"PASS": 0, "FAIL": 1, "INCONCLUSIVE": 3}.get(v)'	'{"PASS": 0, "FAIL": 1, "INCONCLUSIVE": 0}.get(v)'
SM-R13a	K	verdict	scripts/security/lib/scan_engine.py	'    except Exception as e:      # R1-3: an unexpected exception is ERROR internal, never a traceback with exit 1 (type only: no value is echoed)\n'	'    except ZeroDivisionError as e:      # R1-3: an unexpected exception is ERROR internal, never a traceback with exit 1 (type only: no value is echoed)\n'
SM-R13b	K	verdict	scripts/security/lib/scan_engine.py	'    except Exception as e:      # R1-3: S exit 2 / H exit 7 via ERROR internal, never a traceback with exit 1\n        o.add("internal", "unexpected %s" % type(e).__name__)\n    finally:\n        if work:\n            shutil.rmtree(work, ignore_errors=True)\n    code, lines = _emit(o, front)'	'    except ZeroDivisionError as e:      # R1-3: S exit 2 / H exit 7 via ERROR internal, never a traceback with exit 1\n        o.add("internal", "unexpected %s" % type(e).__name__)\n    finally:\n        if work:\n            shutil.rmtree(work, ignore_errors=True)\n    code, lines = _emit(o, front)'
SM-R13c	K	verdict	scripts/security/lib/scan_engine.py	'    except Exception as e:      # R1-3: S exit 2 / H exit 7 via ERROR internal, never a traceback with exit 1\n        o.add("internal", "unexpected %s" % type(e).__name__)\n    finally:\n        if work:\n            shutil.rmtree(work, ignore_errors=True)\n    code, _lines = _emit(o, "H")'	'    except ZeroDivisionError as e:      # R1-3: S exit 2 / H exit 7 via ERROR internal, never a traceback with exit 1\n        o.add("internal", "unexpected %s" % type(e).__name__)\n    finally:\n        if work:\n            shutil.rmtree(work, ignore_errors=True)\n    code, _lines = _emit(o, "H")'
EOF
build(){ rm -rf "${tmp:?}/mut"; mkdir -p "$tmp/mut/config"; cp -a "$here/scripts" "$tmp/mut/"; cp -a "$here/config/security" "$tmp/mut/config/"; }
mutate(){ python3 -I - "$tmp/mut" "$1" "$2" "$3" <<'PY'
import ast, sys
root, f, old, new = sys.argv[1], sys.argv[2], ast.literal_eval(sys.argv[3]), ast.literal_eval(sys.argv[4])
p = root + "/" + f
s = open(p).read()
if s.count(old) != 1:
    print("BROKEN: %r matches %d times in %s" % (old, s.count(old), f)); sys.exit(3)
open(p, "w").write(s.replace(old, new))
PY
}
# run the killers in order; echo the first that fails; rc 0 = some killer failed (mutant killed)
kpath(){ case "$2" in runner) echo "$1/scripts/security/lib/scan_runner.py" ;; *) echo "$1/scripts/security/lib/scan_engine.py" ;; esac; }
kill_by(){ local copy=$1 k; shift
  for k in "$@"; do
    if ! timeout -s KILL 1800 bash "$here/tests/security/test_scan_engine_$k.sh" "$(kpath "$copy" "$k")" > "$tmp/k.out" 2>&1; then echo "$k"; return 0; fi  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
  done; return 1; }
build
ctl_bad=0
declare -A SEEN
while IFS=$'\t' read -r id kind killers f old new; do
  [ -n "$id" ] || continue
  if [ "$NSEL" -gt 0 ]; then case "$SEL" in *" $id "*) ;; *) continue ;; esac; fi
  for k in $killers; do SEEN[$k]=1; done
done < "$tmp/mutants.tsv"
for k in "${!SEEN[@]}"; do
  if [ "$NSEL" -gt 0 ]; then :; fi
  if timeout -s KILL 1800 bash "$here/tests/security/test_scan_engine_$k.sh" "$(kpath "$tmp/mut" "$k")" > "$tmp/c.out" 2>&1; then echo "control ok   $k"; else echo "CONTROL FAIL $k: $(tail -n 3 "$tmp/c.out" | tr '\n' ' ' | cut -c1-160)"; ctl_bad=$((ctl_bad+1)); fi  # host-limit: test-fixture bounded fixture/guard value for the scanner test, not host dependent
done
[ "$ctl_bad" -eq 0 ] || { echo "RESULT: control failed for $ctl_bad killer(s)"; exit 1; }
killed=0; surv=0; broken=0; eq_ok=0; eq_bad=0; owed=0; owed_bad=0
while IFS=$'\t' read -r id kind killers f old new; do
  [ -n "$id" ] || continue
  if [ "$NSEL" -gt 0 ]; then case "$SEL" in *" $id "*) ;; *) continue ;; esac; fi
  build
  if ! mutate "$f" "$old" "$new" > "$tmp/mm.out" 2>&1; then echo "BROKEN   $id: $(cat "$tmp/mm.out")"; broken=$((broken+1)); continue; fi
  by=$(kill_by "$tmp/mut" $killers) && res=killed || res=survived
  case "$kind/$res" in
    K/killed) echo "killed   $id by $by"; killed=$((killed+1)) ;;
    K/survived) echo "SURVIVED $id (killers tried: $killers)"; surv=$((surv+1)) ;;
    E/survived) echo "equiv    $id survives every killer as recorded"; eq_ok=$((eq_ok+1)) ;;
    E/killed) echo "EQUIV-WRONG $id killed by $by"; eq_bad=$((eq_bad+1)) ;;
    O/survived) echo "owed     $id survives as recorded (killer OWED; not counted as killed)"; owed=$((owed+1)) ;;
    O/killed) echo "OWED-NOW-KILLED $id by $by: promote the row to K"; owed_bad=$((owed_bad+1)) ;;
  esac
done < "$tmp/mutants.tsv"
cat <<'NOTRUN'
NOT-RUN (design 7.4 rows without a row above; nothing counted as killed for them):
  SM3, SM8b, SM9, SM48                  need a source fixture class (unreachable cell, forged commit-graph, swapped object, shallow source with a token) that T10 left OWED.
  SM8, SM43, upload-pack OV row         recorded EQUIVALENT / defence in depth in the design: no killer exists.
  SM10, SM21, SM22, SM26, SM38, SM39    need the runner matrices with a trusted-git wrapper, hang, budget and setsid harnesses; the engine matrices cover those paths but no mutant row was built this round.
  SM14, SM25, SM27, SM29, SM30, SM35-37, SM40, SM44, SM46, SM47   anchors for the mutation were not built this round (generator, calibration, G5 text, needle-report identity).
  RV3-7 / RV3-8  need the refs/custom needle cells (real binary), OWED with the needle kinds.
NOTRUN
echo "RESULT: killed=$killed survived=$surv broken=$broken equivalent_ok=$eq_ok equivalent_wrong=$eq_bad owed_killer_open=$owed owed_now_killed=$owed_bad"
[ "$surv" -eq 0 ] && [ "$broken" -eq 0 ] && [ "$eq_bad" -eq 0 ] && [ "$owed_bad" -eq 0 ] && { [ "$killed" -gt 0 ] || [ "$NSEL" -gt 0 ]; }
