#!/usr/bin/env bash
# test_operator_trims_mutation.sh — paired mutations for scripts/context/operator_trims.py.
# Purpose  : prove test_operator_trims.sh can FAIL: each mutant of the engine must make it fail.
# Usage    : bash tests/context/test_operator_trims_mutation.sh   (slow: runs the whole suite once per mutant; MUTANT_FILTER=regex runs a subset)
# Inputs   : the real engine; the real test (run against a mutated copy via OPERATOR_TRIMS_PY).
# Outputs  : one KILLED/SURVIVED line per mutant; exit 0 only if the clean copy passes and every mutant is killed.
# Side-effects: writes only inside a mktemp -d directory it removes at the end.
# Depends  : bash, python3 (stdlib only).
# See also : docs/scripts/test_operator_trims_mutation.md
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
TOOL="$ROOT/scripts/context/operator_trims.py"
T="$(mktemp -d)"; : "${T:?}"
trap 'rm -rf -- "${T:?}"' EXIT
survived=0; killed=0
apply() { # name old new -> writes $T/<name>.py, fails when old is not found exactly once
  python3 -I - "$TOOL" "$T/$1.py" "$2" "$3" <<'PY'
import sys
src=open(sys.argv[1]).read(); old,new=sys.argv[3],sys.argv[4]
if src.count(old)!=1:
    sys.stderr.write("mutation anchor found %d times\n"%src.count(old)); sys.exit(3)
open(sys.argv[2],"w").write(src.replace(old,new))
PY
}
cp "$TOOL" "$T/clean.py"
if OPERATOR_TRIMS_PY="$T/clean.py" nice -n 15 bash "$HERE/test_operator_trims.sh" >"$T/clean.out" 2>&1; then
  echo "CONTROL clean copy passes"
else
  echo "CONTROL FAILED: clean copy does not pass"; tail -3 "$T/clean.out"; exit 1
fi
mut() {
  local name="$1"
  if [ -n "${MUTANT_FILTER:-}" ] && ! [[ "$name" =~ $MUTANT_FILTER ]]; then return; fi   # MUTANT_FILTER=regex: re-run a subset
  if ! apply "$@"; then echo "BROKEN $name (mutation anchor missing)"; survived=$((survived+1)); return; fi
  if OPERATOR_TRIMS_PY="$T/$name.py" nice -n 15 bash "$HERE/test_operator_trims.sh" >"$T/$name.out" 2>&1; then
    echo "SURVIVED $name"; survived=$((survived+1))
  else
    echo "KILLED   $name"; killed=$((killed+1))
  fi
}
mut skip-backup-verify 'if read_bytes(bp) != ch["before"] or sha_bytes(read_bytes(bp)) != sha_bytes(ch["before"]):' 'if False:'
mut skip-changed-after-plan-check 'if known[ch["real"]] != sha_bytes(ch["before"]):' 'if False:'
mut skip-not-in-proposal-check 'if ch["real"] not in known:' 'if False:'
mut ignore-expect-plan 'if args.expect_plan:' 'if False:'
mut restore-wrong-mode 'atomic_write(t["path"], bef, int(t["mode"], 8))' 'atomic_write(t["path"], bef, 0o644)'
mut write-wrong-mode 'os.chmod(tmp, mode)' 'os.chmod(tmp, 0o644)'
mut print-setting-value '"enabled_plugins": enabled,' '"enabled_plugins": enabled, "env": obj.get("env"),'
mut miss-other-aliases-through-link 'g.setdefault(os.path.realpath(p), []).append(alias_of(c))' 'g.setdefault(p, []).append(alias_of(c))'
mut undo-ignores-later-change 'elif h == t["sha256_after"]:' 'elif True:'
mut skip-temp-verify 'if sha_bytes(read_bytes(tmp)) != sha_bytes(data) or stat.S_IMODE(os.stat(tmp).st_mode) != mode:' 'if False:'
mut no-rollback-on-midway-failure '                atomic_write(ch["real"], ch["before"], ch["mode"])
                state[i] = "rolled back to original"' '                state[i] = "rolled back to original"'
mut intro-check-dropped 'if lines[h + 1:o] != KNOWN_INTRO:' 'if False:'
mut project-check-impossible-allowed 'if surface[n]["named_by_project"] is None:' 'if False:'
mut underscore-spelling-not-matched 'spell = {base, base.replace("-", "_"), norm, norm.replace("-", "_")}' 'spell = {base}'
mut hyphen-spelling-not-matched 'spell = {base, base.replace("-", "_"), norm, norm.replace("-", "_")}' 'spell = {base.replace("-", "_")}'
mut unreadable-settings-skipped 'raise Refuse("%d selected settings file(s) are unreadable' 'pass; ("%d selected settings file(s) are unreadable'
mut unwritable-dir-not-checked 'if not os.access(d, os.W_OK) or not os.access(ch["real"], os.W_OK):' 'if False:'
mut expect-before-unchecked 'if expect_before is not None and sha_bytes(read_bytes(path)) != expect_before:' 'if False:'
mut sigterm-dropped 'termsigs = (signal.SIGTERM, signal.SIGHUP, signal.SIGINT)' 'termsigs = (signal.SIGHUP, signal.SIGINT)'
mut rollback-overwrites-others-edit 'if cur is not None and sha_bytes(cur) != sha_bytes(ch["after"]) and sha_bytes(cur) != sha_bytes(ch["before"]):' 'if False:'
mut plan-writes-backup-root 'claude = plan_claude_md(home)' 'claude = plan_claude_md(home); os.makedirs(backup_root(home), exist_ok=True)'
mut backup-dir-world-readable '    os.chmod(bdir, 0o700)' '    os.chmod(bdir, 0o755)'
mut backup-file-world-readable '    os.chmod(path, 0o600)' '    os.chmod(path, 0o644)'
mut allow-hooks-target 'if args.hooks:' 'if False:'
mut disable-plugin-named-by-project 'if surface[n]["named_by_project"]:' 'if False:'
mut accept-odd-fence-line 'if len(block) < MIN_ANCHOR_LINES or bad:' 'if len(block) < MIN_ANCHOR_LINES:'
mut manifest-hash-unchecked 'if sha_bytes(raw) != want:' 'if False:'
mut backup-file-hash-unchecked 'if sha_bytes(bef) != t["sha256_before"] or sha_bytes(aft) != t["sha256_after"]:' 'if False:'
mut apply-without-target-flag 'if not (args.claude_md or args.plugins):' 'if False:'
mut plugins-without-alias-scope 'if not (args.alias or args.all_aliases):' 'if False:'
mut unknown-plugin-accepted 'if n not in surface:' 'if False:'
mut fault-honoured-without-testing-flag 'FAULT = os.environ.get("OPERATOR_TRIMS_FAULT", "") if TESTING else ""' 'FAULT = os.environ.get("OPERATOR_TRIMS_FAULT", "")'
mut write-started-not-recorded '            state[i] = "write-started"' '            pass'
mut unreadable-project-file-is-not-named '        except OSError:
            return None
        if any' '        except OSError:
            continue
        if any'
mut too-large-project-file-skipped '            if os.path.getsize(p) > 20_000_000:
                return None' '            if os.path.getsize(p) > 20_000_000:
                continue'
mut left-as-is-not-named 'state[i] = "left as is (changed by someone else; original is in backup %s)" % bid' 'state[i] = "rolled back to original"'
mut one-failed-rollback-stops-rest 'state[i] = "STILL CHANGED - restore with: operator_trims.sh undo --backup %s" % bid' 'state[i] = "STILL CHANGED - restore with: operator_trims.sh undo --backup %s" % bid; break'
mut signals-not-ignored-in-rollback '    if failure is not None:
        for s in termsigs:
            signal.signal(s, signal.SIG_IGN)
' '    if failure is not None:
'
mut sighup-dropped 'termsigs = (signal.SIGTERM, signal.SIGHUP, signal.SIGINT)' 'termsigs = (signal.SIGTERM, signal.SIGINT)'
mut sigint-dropped 'termsigs = (signal.SIGTERM, signal.SIGHUP, signal.SIGINT)' 'termsigs = (signal.SIGTERM, signal.SIGHUP)'
mut first-signal-leaves-others-live '            signal.signal(s_, signal.SIG_IGN)
        raise KeyboardInterrupt()' '            pass
        raise KeyboardInterrupt()'
mut intro-only-first-5-lines-compared 'if lines[h + 1:o] != KNOWN_INTRO:' 'if lines[h + 1:h + 6] != KNOWN_INTRO:'
mut marker-failure-not-caught '    except BaseException as e:
        print("WARNING: the targets above ARE changed' '    except ZeroDivisionError as e:
        print("WARNING: the targets above ARE changed'
mut rollback-body-outside-try '            try:  # one target'"'"'s trouble never stops the others' '            if True:  # one target'"'"'s trouble never stops the others'
mut project-walk-errors-ignored 'onerror=failed.append' 'onerror=None'
mut project-walk-links-not-followed 'followlinks=True' 'followlinks=False'
mut project-fifo-opened 'if not stat.S_ISREG(os.stat(p).st_mode):' 'if False:'
mut dotted-spelling-not-matched 'norm = re.sub(r"[^A-Za-z0-9_-]", "_", base)' 'norm = base'
echo "RESULT killed=$killed survived=$survived"
[ "$survived" -eq 0 ]
