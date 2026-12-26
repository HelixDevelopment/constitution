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
mut drop-push-row config/context/action_classes.json '"name": "push",' '"name": "push-x",'
mut unresolved-as-empty "$R" '        if not confident and not fallback:' '        if False:'
mut budget-drops-must "$R" '    out["must"] = must
' '    out["must"] = must[:1]
'
mut ignore-path-input "$R" '                cls_names += classes_for_path(classes, path)' '                pass'
mut declaration-removes "$R" '            cls_names.append(n)
            reasons.append("declare:class:%s" % n)' '            cls_names[:] = [n]
            reasons.append("declare:class:%s" % n)'
mut no-nfkc "$R" 't = unicodedata.normalize("NFKC", text)' 't = text'
mut no-truncate "$R" 'if len(prompt) > d["budgets"]["max_prompt_chars"]:' 'if False:'
mut never-blocked "$R" '            out["blocked"] = True
            out["blocked_reason"] = "unparseable command holds a high-risk token"' '            out["blocked_reason"] = "x"'
mut fallback-never-set "$R" 'out["fallback"] = "bounded"
        out["layers"] = ["L1"]' 'out["fallback"] = None
        out["layers"] = ["L1"]'
mut substring-match "$R" 'r = re.compile(r"(?<!\w)" + body + suffix + r"(?!\w)")' 'r = re.compile(body + suffix)'
mut window-inverted "$R" 'if isinstance(window, int) and window >= t["min_window"]:' 'if isinstance(window, int) and window <= t["min_window"]:'
mut logs-prompt-text "$R" '        rec["subject_chars"] = len(subject)' '        rec["subject_chars"] = len(subject); rec["text"] = subject'
mut enforce-accepted "$R" 'choices=["shadow"]' 'choices=["shadow", "enforce"]'
mut timestamp-in-output "$R" '"window": window})
    text = dumps(out)' '"window": window, "ts": datetime.datetime.now().isoformat()})
    text = dumps(out)'
mut data-check-skips-must-limit "$R" 'if len(c["must"]) > lim["max_must"]:' 'if False:'
mut unreadable-catalog-allows-delete "$R" 'if event == "PreToolUse" and payload_text and any(' 'if False and any('
mut class-order-by-name "$R" 'out["action_class"] = cls_names[0] if cls_names else "none"' 'out["action_class"] = sorted(cls_names)[0] if cls_names else "none"'
mut should-not-excluding-must "$R" 'should = [i for i in should if i not in must]' 'should = list(should)'
# --- round 2: the twelve reviewer mutants (R1-R12) adapted to the rewritten classifier, plus mutants of the new work
AC=config/context/action_classes.json
mut R1-no-substitution-inspection "$R" '    res, i, n, sq, dq = [], 0, len(cmd), False, False
    while i < n:' '    return [], False
    res, i, n, sq, dq = [], 0, len(cmd), False, False
    while i < n:'
mut R2-indirect-never-flagged "$R" '        if indirect:
            out["unresolved"].append("command:indirect")' '        if False:
            out["unresolved"].append("command:indirect")'
mut R3-credential-path-commands-off "$R" ' or any(r.search(s) for r in c["_pcmd"])' ''
mut R4-budget-not-enforced "$R" 'if used + size > tier["budget_chars"]:' 'if False:'
mut R5-pending-dropped "$R" 'out["should"], out["pending"] = keep, pending' 'out["should"], out["pending"] = keep, []'
mut R6a-find-delete-row-gone "$AC" '"^find\\s.*(?:\\s-delete' '"^findx\\s.*(?:\\s-delete'
mut R6b-rsync-delete-row-gone "$AC" '"^rsync\\s.*--delete"' '"^rsyncx\\s.*--delete"'
mut R7-gh-release-row-gone "$AC" '"^gh\\s+release\\s+(?:create|upload|edit|delete)"' '"^gh\\s+releasex\\s+(?:create|upload|edit|delete)"'
mut R8-failclosed-loses-plain-verbs "$R" '    r"(?<![\w.-])(?:rm|shred|unlink|chmod|chown|chgrp|truncate|dd|wipefs|mkfs\S{0,20})(?![\w-])",' '    r"(?<![\w.-])(?:zzzz)(?![\w-])",'
mut R9-wrappers-not-stripped "$R" '        elif b in PREFIX_ARGS:' '        elif False:'
mut R10-declared-unknown-id-silent "$R" '            out["unresolved"].append(tag("declare:unknown-id", i))' '            pass'
mut R11-non-latin-check-off "$R" '        elif non_latin(text):' '        elif False:'
mut R12-catalog-hash-constant "$R" 'd["catalog_sha256"] = hashlib.sha256(raw).hexdigest()' 'd["catalog_sha256"] = "0"'
mut ids-cap-not-enforced "$R" 'omitted = max(0, len(keep) + len(pending) - room)' 'omitted = 0'
mut risk-unclassified-silent "$R" '        if RISK_NARROW.search(seg[:RISK_SCAN_CHARS]):' '        if False:'
mut failclosed-escapes-not-read "$R" 'texts.append(re.sub(r"\\(?:[ntr]|u000[9aAdD])", " ", payload_text[:RISK_SCAN_CHARS + 1]))' 'texts.append(payload_text[:RISK_SCAN_CHARS + 1])'
mut failclosed-event-not-logged "$R" '"failed_closed": "error" in out,' '"failed_closed": False,'
mut salt-file-world-readable "$R" 'os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)' 'os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o644)'
mut log-file-world-readable "$R" 'os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)' 'os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o644)'
mut log-hash-unsalted "$R" 'hashlib.sha256(subject_salt(path) + subject.encode("utf-8", "replace"))' 'hashlib.sha256(subject.encode("utf-8", "replace"))'
# (empty-class-table-accepted was tried and survives: the required-classes check rejects an empty table independently, so the empty check is redundant, not load-bearing)
mut command-not-capped "$R" '    if len(cmd) > cap:' '    if False:'
# --- round 3: the fourteen reviewer mutants of round 2 (O1-O14, the surviving ones as adapted) and mutants of the round-3 work
mut O2-truncation-not-flagged "$R" '        out["unresolved"].append("command:truncated")' '        pass'
mut O4-internal-error-not-failclosed "$R" '    except Exception as exc:        # any defect' '    except KeyboardInterrupt as exc:        # any defect'
mut O5-only-first-substitution "$R" '    for _, _, inner in spans:
        if inner.strip():' '    for _, _, inner in spans[:1]:
        if inner.strip():'
mut O5b-span-ceiling-silent "$R" '        if len(res) >= 64:
            return res, True' '        if len(res) >= 64:
            return res, False'
mut O8-credentials-path-off "$R" 'CRED_SRC2 = r"/credentials(?![\w-])|credentials' 'CRED_SRC2 = r"/credentialsx(?![\w-])|credentials'
mut O9-gh-api-release-off "$AC" '"^gh\\s+api\\s.*/releases(?=\\s|/|$|\\?)",' ''
mut O10-confidence-threshold "$R" 'CONFIDENT_SCORE = 3 ' 'CONFIDENT_SCORE = 1 '
mut O11-depth-limit-off "$R" '    if depth > MAX_DEPTH:' '    if depth > 99:'
mut G1-double-quote-hides-subst "$R" "        elif ch == \"'\" and not dq:" "        elif ch == \"'\":"
mut G2-risk-check-skipped-when-class-found "$R" '        cls_names += found
        if found:
            continue' '        cls_names += found
        if cls_names:
            continue'
mut G3-sink-ignored "$R" '        if not sink and seg.split(" ", 1)[0] in ("echo", "printf"):' '        if seg.split(" ", 1)[0] in ("echo", "printf"):'
mut G4-too-long-not-risky "$R" '    if len(t) > RISK_SCAN_CHARS:
        return True' '    if len(t) > RISK_SCAN_CHARS:
        return False'
mut G4b-failclosed-ignores-segments "$R" '    return any(BUILTIN_HIGH_RISK.search(x) for x in segs)' '    return False'
# (G5-quadratic-rm-flags was tried and survives: at the 20,000-character ceiling the quadratic form still finishes in well under a second here, so the time bound alone does not separate it; the flag regexes are kept linear by review)
mut G6-salt-not-atomic "$R" '            os.link(tmp, sp)' '            os.replace(tmp, sp)'
mut G7-find-name-flagged "$R" '(?:delete|exec|execdir|ok|okdir)\b",' '(?:delete|exec|execdir|ok|okdir|name)\b",'
# (G7b: a mutant of the narrow git tag alternative is equivalent: the table row for tag classifies the command, the broad set covers the fail-closed path)
printf '\n%s killed, %s survived\n' "$killed" "$survived"; [ "$survived" -eq 0 ]
