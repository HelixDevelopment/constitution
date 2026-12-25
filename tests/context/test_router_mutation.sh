#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# test_router_mutation.sh - paired §1.1 mutants of scripts/context/router.py and its tables (context plan WP3).
# Purpose : each mutant is a one-edit copy of the router or of a table; the router suite (test_router.sh, one run per
#           fixture) must FAIL on it. A SURVIVED line is a gap in the suite.
# Usage   : bash tests/context/test_router_mutation.sh      Exit 0 only when the baseline passes and every mutant is killed.
# Side-effects: writes only inside a mktemp -d directory it removes; fake HOME; one suite run at a time (~30 s each).
set -uo pipefail
H="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; REAL="$(cd "$H/../.." && pwd)"
T="$(mktemp -d)"; : "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
export HOME="$T/home"; mkdir -p "$HOME"
killed=0; survived=0
suite() { # router root
  ROUTER="$1" ROUTER_ROOT="$2" ROUTER_RUNS=1 nice -n 15 bash "$H/test_router.sh" > "$T/suite.out" 2>&1; }
mkroot() { local d="${T:?}/${1:?}"; rm -rf -- "${d:?}"; mkdir -p "$d/config" "$d/scripts/context"; cp -r "$REAL/config/context" "$d/config/context"; ln -s "$REAL/progressive" "$d/progressive"; cp "$REAL/scripts/context/router.py" "$d/scripts/context/router.py"; }
mkroot base
suite "$T/base/scripts/context/router.py" "$T/base"
if grep -q ' 0 failed' "$T/suite.out"; then echo "ok   baseline (unmutated copy) passes: $(tail -1 "$T/suite.out")"; else echo "FAIL baseline does not pass"; tail -5 "$T/suite.out"; exit 1; fi
mut() { # name file(relative to root) old new
  local n="${1:?}" f="${2:?}"; mkroot "m_$n"
  python3 -I - "$T/m_$n/$f" "$3" "$4" <<'PY' || { echo "BROKEN   $n (pattern not found exactly once)"; survived=$((survived+1)); return; }
import sys
p,o,n=sys.argv[1:4]; s=open(p,encoding="utf-8").read()
if s.count(o)!=1: sys.exit(3)
open(p,"w",encoding="utf-8").write(s.replace(o,n))
PY
  suite "$T/m_$n/scripts/context/router.py" "$T/m_$n"
  if grep -q ' 0 failed' "$T/suite.out"; then echo "SURVIVED $n"; survived=$((survived+1)); else echo "KILLED   $n ($(tail -1 "$T/suite.out"))"; killed=$((killed+1)); fi
  rm -rf -- "${T:?}/m_${n:?}"
}
R=scripts/context/router.py
mut drop-push-row config/context/action_classes.json '{"name": "push", "must": ["11.4.113", "11.4.299"],' '{"name": "push-x", "must": ["11.4.113"],'
mut unresolved-as-empty "$R" 'if not ordered and not fallback:' 'if False:'
mut budget-drops-must "$R" '    out["must"] = must
' '    out["must"] = must[:1]
'
mut ignore-path-input "$R" 'if tool in d["classes"]["path_tools"] and isinstance(path, str) and path:' 'if False:'
mut declaration-removes "$R" '            cls_names.append(n)
            reasons.append("declare:class:%s" % n)' '            cls_names[:] = [n]
            reasons.append("declare:class:%s" % n)'
mut no-nfkc "$R" 't = unicodedata.normalize("NFKC", text)' 't = text'
mut no-truncate "$R" 'if len(prompt) > d["budgets"]["max_prompt_chars"]:' 'if False:'
mut never-blocked "$R" '                        out["blocked"] = True
                        out["blocked_reason"] = "unparseable command holds a high-risk token"' '                        out["blocked_reason"] = "x"'
mut fallback-never-set "$R" 'out["fallback"] = "bounded"
        out["layers"] = ["L1"]' 'out["fallback"] = None
        out["layers"] = ["L1"]'
mut substring-match "$R" 'r = re.compile(r"(?<!\w)" + body + suffix + r"(?!\w)")' 'r = re.compile(body + suffix)'
mut window-inverted "$R" 'if isinstance(window, int) and window >= t["min_window"]:' 'if isinstance(window, int) and window <= t["min_window"]:'
mut logs-prompt-text "$R" '"subject_chars": len(subject),' '"subject_chars": len(subject), "text": subject,'
mut enforce-accepted "$R" 'choices=["shadow"]' 'choices=["shadow", "enforce"]'
mut timestamp-in-output "$R" '"window": window})
    text = dumps(out)' '"window": window, "ts": datetime.datetime.now().isoformat()})
    text = dumps(out)'
mut data-check-skips-must-limit "$R" 'if len(c["must"]) > lim["max_must"]:' 'if False:'
mut unreadable-catalog-allows-delete "$R" 'if event == "PreToolUse" and payload_text and BUILTIN_HIGH_RISK.search(payload_text):' 'if False:'
mut class-order-by-name "$R" 'out["action_class"] = cls_names[0] if cls_names else "none"' 'out["action_class"] = sorted(cls_names)[0] if cls_names else "none"'
mut should-not-excluding-must "$R" 'should = [i for i in should if i not in must]' 'should = list(should)'
printf '\n%s killed, %s survived\n' "$killed" "$survived"; [ "$survived" -eq 0 ]
