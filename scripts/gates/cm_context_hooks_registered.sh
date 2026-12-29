#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# cm_context_hooks_registered.sh — CM-CONTEXT-HOOKS-REGISTERED (context-efficiency plan, WP10).
#
# Purpose : assert that the tracked project .claude/settings.json registers exactly the context hooks of
#           config/ctx_hook_commands.tsv: every event/matcher/command/timeout present, the command path resolving to a real
#           script, onFailure present where the table has it (PreToolUse: block), no other hook in the file, the env mode row
#           (dual), the file tracked, the ignore rule allowing exactly .claude/settings.json, and no second tracked file under
#           .claude/. Two control needles (§11.4.273): a known-good document built from the table passes the checker and the
#           same document with one hook dropped fails it.
#           Honest boundary: registration is necessary, not sufficient; the live `HELIX-CTX DUAL` line of a real session is
#           the operator proof (docs/scripts/install_context_hooks.md).
# Usage   : cm_context_hooks_registered.sh [PROJECT_ROOT]      (default: the repository root)
# Output  : one finding line per problem, then `VERDICT<TAB><word>`; 0 PASS | 1 FAIL | 2 BLIND (table, file or python unreadable).
# Side-effects: none (read-only; git is only queried).
# See also: docs/scripts/cm_context_hooks_registered.md, cm_context_hooks_registered_mutation_test.sh
set -uo pipefail
G="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${1:-$(cd "$G/../.." && pwd)}"
command -v python3 >/dev/null 2>&1 || { echo "CM-CONTEXT-HOOKS-REGISTERED: python3 not found" >&2; printf 'VERDICT\tBLIND\n'; exit 2; }
python3 -I - "$ROOT" <<'PY'
import json, os, subprocess, sys
root = sys.argv[1]
def blind(m):
    print("CM-CONTEXT-HOOKS-REGISTERED: " + m, file=sys.stderr); print("VERDICT\tBLIND"); sys.exit(2)
tsv = os.path.join(root, "config", "ctx_hook_commands.tsv")
try: lines = [l.rstrip("\n").split("\t") for l in open(tsv) if l.strip() and not l.startswith("#")]
except OSError: blind("canonical table unreadable: " + tsv)
rows = []; envs = {}
for c in lines:
    if len(c) != 5: blind("malformed table row: %r" % c)
    if c[0] == "@env": envs[c[1]] = c[4]
    else: rows.append(c)
if not rows: blind("table has no hook rows")
if not any(r[0] == "PreToolUse" and r[3] == "block" for r in rows): blind("table has no PreToolUse row with onFailure block")

def check(doc, root_for_paths):
    f = []
    hooks = doc.get("hooks") if isinstance(doc, dict) else None
    if not isinstance(hooks, dict): return ["settings.json has no hooks object"]
    want_cmds = {r[4] for r in rows}
    for ev, matcher, timeout, onf, cmd in rows:
        ents = hooks.get(ev)
        if not isinstance(ents, list): f.append("missing hook: event %s not registered" % ev); continue
        found = None; seen_cmd = False
        for e in ents:
            if not isinstance(e, dict): continue
            if (e.get("matcher") or "") != matcher: continue
            for h in e.get("hooks", []):
                if isinstance(h, dict) and h.get("type") == "command":
                    if h.get("command") == cmd: found = h
                    elif "context_hook.sh" in str(h.get("command", "")) and ev in str(h.get("command", "")): seen_cmd = True
        if found is None:
            f.append(("wrong path or command: event %s has a different context_hook command" if seen_cmd else "missing hook: event %s matcher %r") % ((ev,) if seen_cmd else (ev, matcher))); continue
        if found.get("timeout") != int(timeout): f.append("wrong timeout for %s: %r want %s" % (ev, found.get("timeout"), timeout))
        if onf == "-":
            if "onFailure" in found: f.append("unexpected onFailure on %s" % ev)
        elif found.get("onFailure") != onf: f.append("missing onFailure %s on %s (got %r)" % (onf, ev, found.get("onFailure")))
        rel = cmd.split('"$CLAUDE_PROJECT_DIR/')[1].split('"')[0] if '"$CLAUDE_PROJECT_DIR/' in cmd else None
        if rel is None: f.append("command of %s does not use $CLAUDE_PROJECT_DIR" % ev)
        elif root_for_paths and not os.path.isfile(os.path.join(root_for_paths, rel)): f.append("command path does not exist: %s" % rel)
    for ev, ents in hooks.items():
        for e in ents if isinstance(ents, list) else []:
            for h in (e.get("hooks", []) if isinstance(e, dict) else []):
                if not isinstance(h, dict) or h.get("command") not in want_cmds: f.append("extra hook not in the context table (event %s): %r" % (ev, (h or {}).get("command") if isinstance(h, dict) else h))
    envd = doc.get("env", {}) if isinstance(doc.get("env", {}), dict) else {}
    for k, v in envs.items():
        if envd.get(k) != v: f.append("env %s is %r, table says %r" % (k, envd.get(k), v))
    return f

# control needles on the checker itself
good = {"env": dict(envs), "hooks": {}}
for ev, matcher, timeout, onf, cmd in rows:
    h = {"type": "command", "command": cmd, "timeout": int(timeout)}
    if onf != "-": h["onFailure"] = onf
    e = {"hooks": [h]}
    if matcher: e["matcher"] = matcher
    good["hooks"].setdefault(ev, []).append(e)
if check(good, None): blind("instrument: the known-good document built from the table does not pass: %r" % check(good, None))
bad = json.loads(json.dumps(good)); del bad["hooks"][rows[0][0]]
if not check(bad, None): blind("instrument: a document with a dropped hook passes (checker blind)")
bad = json.loads(json.dumps(good)); bad["hooks"]["PreToolUse"][0]["hooks"][0].pop("onFailure")
if not check(bad, None): blind("instrument: a document without onFailure passes (checker blind)")

findings = []
S = os.path.join(root, ".claude", "settings.json")
if not os.path.isfile(S): findings.append("missing: .claude/settings.json does not exist")
else:
    try: doc = json.load(open(S))
    except ValueError as e: findings.append("settings.json is not valid JSON: %s" % e); doc = None
    if doc is not None: findings += check(doc, root)
if os.path.isdir(os.path.join(root, ".git")) or os.path.isfile(os.path.join(root, ".git")):
    def git(*a): return subprocess.run(["git", "-C", root] + list(a), capture_output=True, text=True)
    if git("ls-files", "--error-unmatch", ".claude/settings.json").returncode != 0: findings.append("not tracked: .claude/settings.json is not in the git index")
    extra = [p for p in git("ls-files", ".claude").stdout.split("\n") if p and p != ".claude/settings.json"]
    if extra: findings.append("second tracked file under .claude/: %s" % ", ".join(extra))
    for probe, want in ((".claude/zz_probe.json", True), (".claude/settings.local.json", True), (".claude/sub/zz_probe", True), (".claude/settings.json", False)):
        ign = git("check-ignore", "-q", "--no-index", probe).returncode == 0
        if ign != want: findings.append("ignore rule: %s is %s, must be %s" % (probe, "ignored" if ign else "not ignored", "ignored" if want else "not ignored"))
else: print("note: not a git work tree; tracked-ness and ignore rule not checked")
for x in findings: print("CM-CONTEXT-HOOKS-REGISTERED: " + x)
print("rows checked: %d hook rows, %d env rows" % (len(rows), len(envs)))
print("VERDICT\t" + ("FAIL" if findings else "PASS")); sys.exit(1 if findings else 0)
PY
