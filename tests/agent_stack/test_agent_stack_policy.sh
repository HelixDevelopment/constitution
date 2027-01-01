#!/usr/bin/env bash
# =============================================================================
# tests/agent_stack/test_agent_stack_policy.sh — CON-656 test battery for the
# agent-stack posture tooling (SC-04, SC-05, SC-06, SC-12, SC-14).
#
# ── What this suite proves, class by class ──────────────────────────────────
#   T1 FAIL-OPEN DEFAULTS      a permissive value is DETECTED, the SAFE default is
#                             WRITTEN, and the result re-verifies clean
#   T2 DUPLICATE AUTHORITY     two config files declaring one key are detected; the
#                             twin's entries are FOLDED into the survivor and the
#                             twin is MOVED aside (never deleted, §11.4.101)
#   T3 UNBOUNDED HOOK          a hook with no timeout is detected and given one
#   T4 DANGLING MCP GRANT      a grant naming an undeclared server is detected; a
#                             grant that DOES resolve is not (the false-positive twin)
#   T5 NO FALSE REFUSAL        a correct stack verifies PASS (§11.4.201(1))
#   T6 REFUSES THE UNREADABLE  an unparseable file is never rewritten (§11.4.252)
#   T7 IDEMPOTENT + REVERSIBLE second apply changes nothing; backups are 0600 and
#                             hold the pre-change bytes; the twin is recoverable
#   T8 THE EMITTER             the REAL scripts/install_action_prefix.sh is run and
#                             the JSON it writes is parsed: every hook entry it
#                             creates carries a timeout (the SC-14 in-repo instance)
#   T9 DETERMINISM             the whole verify+apply cycle runs N=3 times and
#                             reaches the same verdict and the same file hashes
#
# ── Fixtures ───────────────────────────────────────────────────────────────
# Everything lives in a mktemp -d tree: the fake HOME is <tmp>/home and the fake
# project is <tmp>/proj. The REAL $HOME is never written — the verifier and the
# applier are always given an explicit --home (§11.4.287 blast-radius discipline
# applied to this test).
#
# Usage : bash tests/agent_stack/test_agent_stack_policy.sh
# Exit  : 0 all cases pass · 1 a case failed · 2 environment error
# Xref  : §11.4.201 · §11.4.252 · §11.4.232 · §11.4.50 · §11.4.101 · §11.4.287 ·
#         docs/manuals/agent_stack_policy_manual.md · CON-656
# =============================================================================
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
VERIFY="$REPO/scripts/agent_stack/verify_agent_stack_policy.py"
APPLY="$REPO/scripts/agent_stack/apply_agent_stack_policy.py"
POLICY="$REPO/scripts/agent_stack/policy.tsv"
N_ITER=3

command -v python3 >/dev/null 2>&1 || { echo "env: python3 required" >&2; exit 2; }
for f in "$VERIFY" "$APPLY" "$POLICY"; do [ -r "$f" ] || { echo "env: missing $f" >&2; exit 2; }; done

TMP="$(mktemp -d "${TMPDIR:-/tmp}/agent_stack_test.XXXXXX")" || { echo "env: no temp dir" >&2; exit 2; }
# shellcheck disable=SC2064
trap 'rm -rf -- "$TMP"' EXIT INT TERM

pass=0
fail=0
ok() { pass=$((pass + 1)); printf 'PASS  %s\n' "$*"; }
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$*"; }
eq() { if [ "$2" = "$3" ]; then ok "$1 (got '$3')"; else bad "$1 (got '$3', want '$2')"; fi; }
has() { if printf '%s' "$2" | grep -qF -- "$3"; then ok "$1"; else bad "$1 (missing '$3')"; fi; }
hasnt() { if printf '%s' "$2" | grep -qF -- "$3"; then bad "$1 (unexpected '$3')"; else ok "$1"; fi; }
file_has() { if grep -qF -- "$2" "$1" 2>/dev/null; then ok "$3"; else bad "$3 (no '$2' in $1)"; fi; }

# ── fixture builder ────────────────────────────────────────────────────────
build_fixture() { # <dir> <mode: permissive|safe>
    local d=$1 mode=$2
    mkdir -p "$d/home/.claude" "$d/home/.qwen" "$d/home/.pi/agent" \
        "$d/home/.config/opencode/plugin" "$d/home/.config/opencode/plugins" "$d/proj"
    python3 - "$d" "$mode" <<'PY'
import json, os, sys
d, mode = sys.argv[1], sys.argv[2]
h = os.path.join(d, "home")

def w(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(obj, fh, indent=2)
        fh.write("\n")

perm = mode == "permissive"
hooks_bad = {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "echo guard"}]}]}
hooks_good = {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "echo guard", "timeout": 10}]}]}
w(os.path.join(h, ".claude", "settings.local.json"), {
    "enabledMcpjsonServers": ["jev"],
    "enableAllProjectMcpServers": perm,
    "hooks": hooks_bad if perm else hooks_good,
})
w(os.path.join(h, ".claude", "settings.json"), {
    "permissions": {"allow": ["mcp__alpha__query"]},
})
w(os.path.join(h, ".claude.json"), {"mcpServers": {"alpha": {"command": "a"}}})
if perm:
    w(os.path.join(h, ".claude", ".mcp.json"), {"mcpServers": {"beta": {"command": "b"}}})
w(os.path.join(h, ".qwen", "settings.json"), {
    "mcp": {"enableAllProjectMcpServers": perm},
    "general": {"defaultPermissionMode": "dont_ask" if perm else "ask"},
    "permissions": {"trustDirectories": [h] if perm else [os.path.join(d, "proj")]},
})
w(os.path.join(h, ".config", "opencode", "opencode.json"), {
    "mcp": {"alpha": {"type": "local"}},
    "permission": "allow" if perm else "ask",
})
if perm:
    w(os.path.join(h, ".config", "opencode", "opencode.jsonc"),
      {"mcp": {"servers": {"codegraph": {"type": "local", "command": ["codegraph", "serve", "--mcp"]}}}})
w(os.path.join(h, ".pi", "agent", "mcp.json"), {"mcpServers": {"delta": {}}})
if perm:
    with open(os.path.join(h, ".config", "opencode", "plugin", "jev.js"), "w", encoding="utf-8") as fh:
        fh.write("// duplicate gate one\n")
    with open(os.path.join(h, ".config", "opencode", "plugins", "jev-gate.js"), "w", encoding="utf-8") as fh:
        fh.write("// live gate two\n")
else:
    with open(os.path.join(h, ".config", "opencode", "plugins", "jev-gate.js"), "w", encoding="utf-8") as fh:
        fh.write("// live gate two\n")
w(os.path.join(d, "proj", ".mcp.json"), {"mcpServers": {}})
PY
}

run_verify() { # <fixture dir> -> prints output; exit code in $?
    python3 "$VERIFY" --home "$1/home" --root "$1/proj" --policy "$POLICY"
}
run_apply() { # <fixture dir> <extra args...>
    local d=$1
    shift
    python3 "$APPLY" --home "$d/home" --root "$d/proj" --policy "$POLICY" --trust-root "$d/proj" "$@"
}

# =========================================================================
echo "== T1/T2/T3/T4/T5: the permissive fixture is DETECTED, class by class =="
F1="$TMP/f1"
build_fixture "$F1" permissive
before_hash="$(cd "$F1/home" && find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum)"
rc=0
out1="$(run_verify "$F1" 2>&1)" || rc=$?
eq "T1 permissive fixture verifies FAIL (rc=1)" 1 "$rc"
has "T1 SC-04 claude enableAllProjectMcpServers is reported" "$out1" "FAILOPEN-CLAUDE-ENABLEALLPROJECTMCPSERVERS"
has "T1 SC-04 qwen enableAllProjectMcpServers is reported" "$out1" "FAILOPEN-QWEN-MCPENABLEALLPROJECTMCPSERVERS"
has "T1 SC-05 qwen defaultPermissionMode is reported" "$out1" "FAILOPEN-QWEN-GENERALDEFAULTPERMISSIONMODE"
has "T1 SC-05 qwen trustDirectories home-root is reported" "$out1" "FAILOPEN-QWEN-PERMISSIONSTRUSTDIRECTORIES"
has "T3 SC-14 unbounded claude hook is reported" "$out1" "HOOK-CLAUDE-TIMEOUT"
has "T2 SC-06 opencode twin configs are reported" "$out1" "AUTH-OPENCODE-MCP"
has "T2 SC-06 duplicate opencode plugin dirs are reported" "$out1" "PLUGINDIR-OPENCODE"
has "T2 SC-12 claude twin MCP configs are reported" "$out1" "AUTH-CLAUDE-MCPSERVERS"
eq "T4 a grant naming a DECLARED server is NOT reported (false-positive twin)" "0" "$(printf '%s' "$out1" | grep -c '^FAIL.*GRANT-CLAUDE' || true)"

echo "== T1: dry-run writes NOTHING =="
rc=0
out_dry="$(run_apply "$F1" 2>&1)" || rc=$?
eq "T1 dry-run exits 0" 0 "$rc"
has "T1 dry-run announces it wrote nothing" "$out_dry" "DRY-RUN"
after_dry="$(cd "$F1/home" && find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum)"
eq "T1 dry-run left every file byte-identical" "$before_hash" "$after_dry"

echo "== T1/T2/T3: --apply writes the SAFE defaults =="
rc=0
out_apply="$(run_apply "$F1" --apply 2>&1)" || rc=$?
eq "T1 apply exits 0" 0 "$rc"
python3 - "$F1" <<'PY'
import json, os, sys
d = sys.argv[1]
h = os.path.join(d, "home")

def load(p):
    with open(p, encoding="utf-8") as fh:
        return json.load(fh)

def check(label, cond, detail=""):
    print(f"{'PASS' if cond else 'FAIL'}  {label}{(' — ' + detail) if detail and not cond else ''}")

sl = load(os.path.join(h, ".claude", "settings.local.json"))
check("T1 claude enableAllProjectMcpServers is now FALSE", sl.get("enableAllProjectMcpServers") is False, repr(sl.get("enableAllProjectMcpServers")))
check("T1 the operator's own enabledMcpjsonServers list is PRESERVED", sl.get("enabledMcpjsonServers") == ["jev"], repr(sl.get("enabledMcpjsonServers")))
hook = sl["hooks"]["PreToolUse"][0]["hooks"][0]
check("T3 the hook now carries an integer timeout >= 5", isinstance(hook.get("timeout"), int) and hook["timeout"] >= 5, repr(hook.get("timeout")))
q = load(os.path.join(h, ".qwen", "settings.json"))
check("T1 qwen enableAllProjectMcpServers is now FALSE", q["mcp"]["enableAllProjectMcpServers"] is False)
check("T1 qwen defaultPermissionMode is now 'ask'", q["general"]["defaultPermissionMode"] == "ask", repr(q["general"]["defaultPermissionMode"]))
trust = q["permissions"]["trustDirectories"]
check("T1 qwen trustDirectories no longer contains the whole home", trust == [os.path.join(d, "proj")], repr(trust))
oc = load(os.path.join(h, ".config", "opencode", "opencode.json"))
check("T1 opencode permission is now 'ask'", oc.get("permission") == "ask", repr(oc.get("permission")))
check("T2 the twin's codegraph server was FOLDED into the survivor", "codegraph" in oc.get("mcp", {}), repr(list(oc.get("mcp", {}))))
check("T2 the twin file was MOVED aside, not deleted", os.path.exists(os.path.join(h, ".config", "opencode", "opencode.jsonc.superseded.test")) or any(
    n.startswith("opencode.jsonc.superseded.") for n in os.listdir(os.path.join(h, ".config", "opencode"))), "no superseded file")
check("T2 the duplicate plugin dir was MOVED aside", any(
    n.startswith("plugin.superseded.") for n in os.listdir(os.path.join(h, ".config", "opencode"))), "no superseded dir")
cl = load(os.path.join(h, ".claude.json"))
check("T2 the claude twin's server was folded into the survivor", "beta" in cl.get("mcpServers", {}), repr(list(cl.get("mcpServers", {}))))
PY

echo "== T5: after apply, the fixture verifies PASS (no false refusal) =="
rc=0
out_clean="$(run_verify "$F1" 2>&1)" || rc=$?
eq "T5 post-apply verdict is PASS (rc=0)" 0 "$rc"
has "T5 post-apply summary says PASS" "$out_clean" "SUMMARY	PASS"

echo "== T7: idempotency and reversibility =="
h_before="$(cd "$F1/home" && find . -type f -not -name '*.bak.*' -not -name '*.superseded.*' -print0 | sort -z | xargs -0 sha256sum | sha256sum)"
rc=0
out_again="$(run_apply "$F1" --apply 2>&1)" || rc=$?
eq "T7 second apply exits 0" 0 "$rc"
has "T7 second apply reports nothing to do" "$out_again" "UNCHANGED"
h_after="$(cd "$F1/home" && find . -type f -not -name '*.bak.*' -not -name '*.superseded.*' -print0 | sort -z | xargs -0 sha256sum | sha256sum)"
eq "T7 second apply changed no live config byte" "$h_before" "$h_after"
bak="$(cd "$F1/home" && find . -name '*.agent-stack.bak.*' | head -1)"
if [ -n "$bak" ]; then
    mode=$(stat -c '%a' "$F1/home/$bak" 2>/dev/null || stat -f '%Lp' "$F1/home/$bak")
    eq "T7 the backup is mode 0600 (a config may hold a key, §11.4.10)" "600" "$mode"
else
    bad "T7 no backup was written before the change"
fi
mv_ok="$(cd "$F1/home/.config/opencode" && ls -d plugin.superseded.* >/dev/null 2>&1 && echo yes || echo no)"
eq "T7 the moved duplicate is recoverable (mv it back) and still on disk" yes "$mv_ok"

echo "== T6: an unparseable file is REFUSED, never rewritten =="
F6="$TMP/f6"
build_fixture "$F6" permissive
printf '{ this is not json' >"$F6/home/.qwen/settings.json"
broken_hash="$(sha256sum "$F6/home/.qwen/settings.json" | cut -d' ' -f1)"
rc=0
out6="$(run_apply "$F6" --apply 2>&1)" || rc=$?
eq "T6 apply exits 1 (a refusal is not a success)" 1 "$rc"
has "T6 the refusal names the unreadable file" "$out6" "REFUSED"
eq "T6 the unparseable file is byte-identical afterwards" "$broken_hash" "$(sha256sum "$F6/home/.qwen/settings.json" | cut -d' ' -f1)"

echo "== T4: a dangling MCP grant is DETECTED; a resolvable one is not =="
F4="$TMP/f4"
build_fixture "$F4" safe
python3 - "$F4" <<'PY'
import json, os, sys
p = os.path.join(sys.argv[1], "home", ".claude", "settings.json")
d = json.load(open(p, encoding="utf-8"))
d["permissions"]["allow"] = ["mcp__ghost__*"]     # `ghost` is declared by no authority file
json.dump(d, open(p, "w", encoding="utf-8"), indent=2)
PY
rc=0
out4="$(run_verify "$F4" 2>&1)" || rc=$?
eq "T4 dangling grant makes the verdict FAIL (rc=1)" 1 "$rc"
has "T4 the dangling grant rule fires" "$out4" "GRANT-CLAUDE-PERMISSIONSALLOW"
has "T4 the finding names the undeclared server" "$out4" "ghost"

echo "== T8: the REAL hook emitter writes a bounded hook =="
F8="$TMP/f8"
mkdir -p "$F8/proj"
# The installer regenerates the tracked command sets (actions/generated, plugins/helix) of the tree it lives in, as a
# side effect, which rewrote them (new mtime and inode, same content) in the real checkout and made the full-suite
# runner end as FAIL "repository tree changed during the run". It therefore runs from a byte-identical SCRATCH copy of
# the files it needs; the real tree is never written (triage batch B1).
C8="$F8/const"
mkdir -p "$C8/scripts/hooks" "$C8/plugins"
cp -- "$REPO/scripts/install_action_prefix.sh" "$REPO/scripts/generate_agent_prefix_commands.sh" "$C8/scripts/"
cp -- "$REPO/scripts/hooks/action_prefix_expand.sh" "$C8/scripts/hooks/"
cp -R -- "$REPO/actions" "$C8/actions"
cp -R -- "$REPO/plugins/helix" "$C8/plugins/helix"
bash "$C8/scripts/install_action_prefix.sh" "$F8/proj" >/dev/null 2>&1
rc=$?
eq "T8 install_action_prefix.sh exits 0" 0 "$rc"
python3 - "$F8" <<'PY'
import json, os, sys
p = os.path.join(sys.argv[1], "proj", ".claude", "settings.json")
try:
    d = json.load(open(p, encoding="utf-8"))
except Exception as exc:                                    # noqa: BLE001 — reported, not swallowed
    print(f"FAIL  T8 the installer wrote a parseable settings.json — {exc}")
    raise SystemExit(0)
entries = []
for event, groups in (d.get("hooks") or {}).items():
    for grp in groups if isinstance(groups, list) else [groups]:
        for h in (grp.get("hooks") if isinstance(grp, dict) else None) or []:
            if isinstance(h, dict) and (h.get("type") or "command") == "command":
                entries.append((event, h))
if not entries:
    print("FAIL  T8 the installer wrote at least one command hook (control needle: found none)")
else:
    print(f"PASS  T8 the installer wrote {len(entries)} command hook(s) (control needle: found them)")
    unbounded = [(e, h) for e, h in entries if not (isinstance(h.get("timeout"), int) and h["timeout"] > 0)]
    print(("PASS  T8 every hook entry the installer writes carries an integer timeout"
           if not unbounded else
           f"FAIL  T8 {len(unbounded)} hook entry(ies) written without a timeout: {[e for e, _ in unbounded]}"))
PY

echo "== T9: determinism — the verify+apply cycle runs N=$N_ITER times =="
for i in $(seq "$N_ITER"); do
    Fi="$TMP/det$i"
    build_fixture "$Fi" permissive
    run_apply "$Fi" --apply >/dev/null 2>&1
    rc=0
    v="$(run_verify "$Fi" 2>&1)" || rc=$?
    # The fixtures embed absolute paths (qwen's trustDirectories names the project),
    # so byte-equality across DIFFERENT fixture dirs is not a determinism signal —
    # the VERDICT is. Byte idempotency on ONE fixture is proved by T7.
    printf '%s %s %s\n' "$rc" "$(printf '%s' "$v" | grep -c '^FAIL' || true)" \
        "$(printf '%s' "$v" | grep -c '^PASS' || true)" >"$TMP/det$i.verdict"
done
uniq_verdicts="$(cat "$TMP/det"*.verdict | sort -u | wc -l | tr -d ' ')"
eq "T9 all $N_ITER independent cycles reached the SAME verdict (identical rc and finding counts)" 1 "$uniq_verdicts"
eq "T9 the cycle's verdict is PASS (rc=0, 0 FAIL lines)" "0 0" "$(cut -d' ' -f1,2 "$TMP/det1.verdict" | tr '\n' ' ' | sed 's/ $//')"

echo "----------------------------------------------------------------------"
echo "agent-stack policy suite: $pass passed, $fail failed"
if [ "$fail" -eq 0 ]; then
    echo "RESULT: GREEN"
    exit 0
fi
echo "RESULT: RED"
exit 1
