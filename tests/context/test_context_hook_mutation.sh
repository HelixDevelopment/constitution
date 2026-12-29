#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# test_context_hook_mutation.sh - paired §1.1 mutants of the context delivery hook, ledger, tables and wrapper (context plan WP4).
# Purpose : each mutant is a one-edit copy of the hook, the ledger library, the wrapper or a table; the behaviour suite
#           (test_context_hook.sh) must FAIL on it. A SURVIVED or BROKEN line is a gap in the suite.
# Usage   : bash tests/context/test_context_hook_mutation.sh     Exit 0 only when the baseline passes and every mutant is killed.
#           MUT_ONLY=<regex> bash ...   runs only the mutants whose name matches (a partial run is not the full proof).
# Side-effects: writes only inside a mktemp -d directory it removes; fake HOME; one suite run at a time (~6 s each).
set -uo pipefail
H="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; REAL="$(cd "$H/../.." && pwd)"
T="$(mktemp -d)"; : "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
export HOME="$T/home"; mkdir -p "$HOME"
killed=0; survived=0
suite() { HOOK_ROOT="$1" nice -n 15 bash "$H/test_context_hook.sh" > "$T/suite.out" 2>&1; }
mkroot() {
  local d="${T:?}/${1:?}"; rm -rf -- "${d:?}"; mkdir -p "$d/config" "$d/scripts"
  cp -r "$REAL/config/context" "$d/config/context"; cp -r "$REAL/scripts/context" "$d/scripts/context"
  cp -r "$REAL/scripts/skill_activation" "$d/scripts/skill_activation"; cp "$REAL/.mcp.json" "$d/.mcp.json"
  ln -s "$REAL/progressive" "$d/progressive"; ln -s "$REAL/Constitution.md" "$d/Constitution.md"
}
mkroot base; suite "$T/base"
if grep -q ' 0 failed' "$T/suite.out"; then echo "ok   baseline (unmutated copy) passes: $(tail -1 "$T/suite.out")"; else echo "FAIL baseline does not pass"; tail -5 "$T/suite.out"; exit 1; fi
mut() { # name file(relative to root) old new
  local n="${1:?}" f="${2:?}"
  if [ -n "${MUT_ONLY:-}" ] && ! [[ "$n" =~ $MUT_ONLY ]]; then return; fi      # MUT_ONLY=<regex>: run only the mutants whose name matches
  mkroot "m_$n"
  python3 -I - "$T/m_$n/$f" "$3" "$4" <<'PY' || { echo "BROKEN   $n (pattern not found exactly once)"; survived=$((survived+1)); return; }
import sys
p,o,n=sys.argv[1:4]; s=open(p,encoding="utf-8").read()
if s.count(o)!=1: sys.exit(3)
open(p,"w",encoding="utf-8").write(s.replace(o,n))
PY
  suite "$T/m_$n"
  if grep -q ' 0 failed' "$T/suite.out"; then echo "SURVIVED $n"; survived=$((survived+1)); else echo "KILLED   $n ($(tail -1 "$T/suite.out"))"; killed=$((killed+1)); fi
  rm -rf -- "${T:?}/m_${n:?}"
}
HK=scripts/context/context_hook.py; DL=scripts/context/delivery_log.py; SH=scripts/context/context_hook.sh
mut ledger-keyed-by-session-only "$DL" '        if r.get("agent") != key:' '        if False:'
mut card-satisfies-high-risk "$HK" '                elif lv != "full":' '                elif lv == "listed":'
mut partial-read-counts-as-full "$DL" 'c["ranges"] == [[1, total]]' 'c["ranges"] != []'
mut degraded-never-blocks "$HK" '    if risky:
        return 2, "", note' '    if False:
        return 2, "", note'
mut no-reset-after-compaction "$DL" '        if k == "compact":' '        if False:'
mut child-full-without-proof "$DL" '        if tcount_now is not None and c["t"] == {tcount_now}:' '        if True:'
mut l0-charged-to-budget "$HK" 'chars=sum(len(card_line(d, i)) + 1 for i in delivered))' 'chars=len(text))'
mut brief-drops-fields "$HK" '    new = dict(tin)' '    new = {}'
# (subagent-output-not-capped was tried and survives: the anchor loop already keeps the text inside the L0 budget, so the final slice is redundant, not load-bearing)
mut block-row-logs-the-input "$HK" 'kind="block", must=out["must"], cls=out["action_class"])' 'kind="block", must=out["must"], cls=out["action_class"], raw=str(payload.get("tool_input")))'
mut chain-not-verified "$DL" '                if r.get("seq") != n or _chain(prev, body) != h:' '                if False:'
mut unknown-class-does-not-block "$HK" 'blocking = [c for c in classes if table_rows.get(c, {"block": True})["block"]]' 'blocking = [c for c in classes if table_rows.get(c, {"block": False})["block"]]'
mut recovery-regex-leaks-separators "$HK" '(?:[ \t][^;&|`$()<>\n\r\\]{0,500})?' '(?:[ \t][^`$()<>\n\r\\]{0,500})?'
mut dual-mode-blocks "$HK" '                   blocked=bool(out["blocked"] or out["must"]))
        return 0, "", ""' '                   blocked=bool(out["blocked"] or out["must"]))
        pass'
mut stale-catalog-not-blocking "$HK" '        elif replay(rows, "main")["stale"]:' '        elif False:'
mut changed-rule-keeps-credit "$DL" '        if cur_sha is not None and c["fsha"] != cur_sha:' '        if False:'
mut read-tail-not-checked "$HK" '        if not seen or not tail or tail not in seen:' '        if False:'
mut read-outside-rule-dir-credited "$HK" '        if os.path.dirname(real) != rules_dir or not real.endswith(".md"):' '        if not real.endswith(".md"):'
mut missing-session-allows-risky "$HK" '            if out["blocked"] or any(ctx.table["classes"].get(c, {"block": True})["block"] for c in out["action_classes"]):' '            if False:'
mut unreadable-ledger-allows-risky "$HK" '        if rows is None:
            reason = (' '        if False:
            reason = ('
mut brief-not-idempotent "$HK" ' or BRIEF_MARK in prompt:' ':'
mut declaration-not-consumed "$HK" '    _drop(p)
    if not isinstance(dj, dict):' '    if not isinstance(dj, dict):'
mut recursive-delete-row-not-blocking config/context/blocking_table.json '"recursive-delete": {"block": true' '"recursive-delete": {"block": false'
mut wrapper-crash-allows-risky "$SH" '  echo "HELIX-CTX BLOCKED: this action holds a high-risk token and the hook is down." >&2; exit 2' '  echo "HELIX-CTX BLOCKED: this action holds a high-risk token and the hook is down." >&2; exit 0'
mut fragment-loses-onfailure scripts/context/settings.fragment.json '"onFailure": "block"' '"onFailureX": "block"'
mut unreadable-rule-file-tolerated "$HK" '                if sha_of(i) is None:' '                if False:'
mut stdin-cap-not-enforced "$HK" '    if len(data) > cap:
        if a.event == "PreToolUse":' '    if False:
        if a.event == "PreToolUse":'
mut brief-emits-allow "$HK" '{"hookSpecificOutput": {"hookEventName": "PreToolUse", "updatedInput": new}}' '{"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "allow", "updatedInput": new}}'
mut degraded-screen-off "$HK" '            risky = bool(cut) or any(r.fail_closed_risky(t) for t in texts)' '            risky = False'
mut degraded-ignores-oversize "$HK" '            risky = bool(cut) or any(r.fail_closed_risky(t) for t in texts)' '            risky = any(r.fail_closed_risky(t) for t in texts)'
# review round 1 of PR 150: the reviewer's own mutants (R1 to R13), adopted verbatim (§11.4.276(D)), and one mutant per fix
mut r1-ledger-lock-removed "$DL" '        fcntl.flock(fh.fileno(), fcntl.LOCK_EX)' '        pass'
mut r2-stale-checked-for-the-calling-key-only "$HK" 'elif replay(rows, "main")["stale"]:' 'elif replay(rows, key)["stale"]:'
mut r3-child-proof-any-read "$DL" 'c["t"] == {tcount_now}' 'tcount_now in c["t"]'
mut r4-internal-error-allows "$HK" '        return degraded(ev, raw, ctx, "internal error: %s" % type(exc).__name__)' '        return 0, "", ""'
mut r5-degraded-screen-exception-allows "$HK" '    except Exception:
        risky = True' '    except Exception:
        risky = False'
mut r6-router-blocked-verdict-ignored "$HK" '    if out["blocked"]:
        reason =' '    if False:
        reason ='
mut r7-ledger-world-readable "$DL" 'os.O_APPEND, 0o600)' 'os.O_APPEND, 0o644)'
mut r8-fallback-note-dropped "$HK" '    if out.get("fallback") and not st.get("noted"):' '    if False:'
mut r9-no-router-means-allow "$HK" 'risky = bool(FALLBACK_RISK.search(JSON_WS.sub(" ", raw[:FALLBACK_SCAN])))' 'risky = False'
mut r10-any-mcp-server-load-rule-credited "$HK" 'tool.startswith("mcp__helix-constitution__") and tool.endswith("__load_rule")' 'tool.endswith("__load_rule")'
mut r11-transcript-parse-error-ignored "$HK" '                except (ValueError, RecursionError):
                    return None' '                except (ValueError, RecursionError):
                    continue'
mut r12-wrapper-mktemp-failure-allows "$SH" '[ "$EV" = PreToolUse ] && exit 2; exit 0; }' 'exit 0; }'
mut r13-permission-decision-added "$HK" '"hookEventName": event, "additionalContext": text}' '"hookEventName": event, "permissionDecision": "defer", "additionalContext": text}'
mut f1-load-rule-json-not-decoded "$HK" '    if s.lstrip().startswith("{"):' '    if False:'
mut f1-load-rule-unverified-credited "$HK" 'return (j.get("verified") is True and isinstance' 'return (isinstance'
mut f2-read-only-exemption-off "$HK" '    if read_only_action(ctx, tool, tin) and not out["blocked"]:' '    if False:'
mut f2-read-only-exempts-credential "$HK" 'keep = [c for c in out["action_classes"] if c == "credential" or' 'keep = [c for c in out["action_classes"] if False or'
mut f2-unlisted-command-read-only "$HK" '            if not c["allowed"]:        # a redirection already makes the allow-list say "not allowed"' '            if False:'
mut f3-fresh-row-not-written "$HK" '        append(ctx, path, agent="main", ev="SessionStart", kind="fresh")' '        pass'
mut f4-spool-failure-allows "$SH" '  echo "context_hook: the hook input could not be spooled." >&2; [ "$EV" = PreToolUse ] && exit 2; exit 0' '  echo "context_hook: the hook input could not be spooled." >&2; exit 0'
mut f5-wrapper-screen-misses-global-options "$SH" '([^|;&"]{0,200}[[:space:]])?(push|merge' '(push|merge'
mut f5-python-screen-misses-find-delete "$HK" '    r"|(?<![\w-])find\s' '    r"|(?<![\w-])findx\s'
mut f6-note-not-once "$HK" '    if out.get("fallback") and not noted:' '    if False:'
mut f6-note-charged-to-the-budget "$HK" 'kind="emit", chars=sum(len(card_line(ctx.data, i)) + 1 for i in delivered))' 'kind="emit", chars=len(text))'
mut f11-blank-tail-credits "$HK" '        tail = shown[-1][-60:] if shown else ""
        if not seen or not tail or tail not in seen:' '        tail = lines[b - 1].strip()[-60:]
        if not seen or (tail and tail not in seen):'
# review round 2 of PR 150: the reviewer's mutants n3 and n7 adopted verbatim; n1, n2, n4, n6 lived in code that is removed, so their
# payloads are must-block cases and the mutants below re-introduce the same weakness in the remaining exemption
# n3 (redirect check removed) is equivalent: the allow-list already reports a redirected command as not allowed (measured), so the check was deleted
# n4 (length cap removed) is equivalent: the allow-list returns no commands for text over 20000 characters (measured); the 21000-character case stays in the suite
mut n6-any-listed-command-or-not-read-only "$HK" '            if not c["allowed"]:        # a redirection already makes the allow-list say "not allowed"' '            if not c["allowed"] and not c["argv"]:'
mut n7-note-kept-after-compaction "$DL" '                  "compactions": st["compactions"] + 1, "started": False, "stale": st["stale"], "noted": False}' '                  "compactions": st["compactions"] + 1, "started": False, "stale": st["stale"], "noted": st["noted"]}'
mut n1-read-only-exemption-ignores-analyser "$HK" '        if not res or not res["commands"]:
            return False' '        if not res:
            return False'
# n2 (an exception counted as read-only) cannot be driven: the analyser raised nothing on any input tried; the handler stays fail-safe (returns False)
printf '\n%s killed, %s survived\n' "$killed" "$survived"; [ "$survived" -eq 0 ]
