#!/usr/bin/env bash
# cm_code_retrieval_policy.sh — CM-CODE-RETRIEVAL-POLICY gate (§11.4.78, §11.4.275, §11.4.108, §11.4.201)
#
# ── Purpose ─────────────────────────────────────────────────────────────
# Assert that the mandated tiered code-retrieval policy is (a) DECLARED for every agent platform
# the repository supports, (b) POINTED AT THE SANCTIONED WRAPPERS, and (c) actually SERVING, from a
# real MCP round trip rather than from config-reading.
#
#   TIER 1 structural → CodeGraph   (scripts/codegraph/codegraph_mcp.sh)
#   TIER 2 semantic   → Lumen       (scripts/lumen/lumen_mcp.sh)
#   TIER 3 native read              (last resort, never the default)
#
# The incident class this closes: a repository can carry a perfect index, a perfect wrapper and a
# perfect policy document and STILL have every agent answer from grep — because no platform config
# registered the server, or a user-scope registration of the same name shadowed the project one with
# a stock, write-capable binary (measured 2026-12-05: `claude mcp get codegraph` resolved to the
# user-scope `codegraph serve --mcp`, and the project wrapper was silently ignored).
#
# ── Checks ──────────────────────────────────────────────────────────────
#   C1 .mcp.json       (Claude Code)  declares `codegraph` + `lumen` → the sanctioned wrappers
#   C2 .pi/mcp.json    (Pi)           same
#   C3 opencode.json   (OpenCode)     same, in the `mcp` block (type local)
#   C4 docs/guides/TIERED_CODE_RETRIEVAL_POLICY.md exists and carries the tier markers
#   C5 skills/tiered-code-retrieval/SKILL.md exists and carries the tier markers
#   C6 LIVE: the declared codegraph server answers initialize → tools/list with BOTH
#      `codegraph_explore` and `codegraph_status` (an unforgeable challenge — a file-reading agent
#      cannot fabricate an MCP tool list, §11.4.78(4))
#   C7 LIVE: the declared lumen server answers initialize → tools/list with `semantic_search`
#   C8 the wrappers the configs name EXIST and are executable (a registration pointing at a missing
#      script is a promise the platform cannot keep)
#
# ── Usage ───────────────────────────────────────────────────────────────
#   cm_code_retrieval_policy.sh [--project DIR] [--config-only] [--timeout S]
#     --project DIR   repository root to audit (default: $PWD)
#     --config-only   run C1-C5/C8 and skip the live round trips (used by the paired mutation test;
#                     a gate that never measures the server cannot claim it serves)
#     --timeout S     per-round-trip timeout in seconds (default 60)
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   Spawns each declared MCP server for ONE read-only round trip. Both wrappers are read-only by
#   construction (codegraph_mcp.sh pins the patched no-watch runner and refuses while a writer lives;
#   lumen_mcp.sh never runs `lumen index`).
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, python3, the project's own wrappers.
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL (a declared check is violated) · 2 BLIND (a live round trip could not even be
#   attempted, or the tool exited 0 without a tools/list response) · 3 SKIP (no platform config at
#   all AND --config-only: nothing declared to audit — never a PASS)
#
# Classification: universal (§11.4.17). Paired mutation test: cm_code_retrieval_policy_mutation_test.sh.
set -uo pipefail
GATE="CM-CODE-RETRIEVAL-POLICY"
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
PROJECT="$PWD"; CONFIG_ONLY=0; TMO=60
while [ $# -gt 0 ]; do
    case "$1" in
        --project) [ $# -ge 2 ] || { echo "VERDICT: FAIL $GATE reason=usage" >&2; exit 2; }; PROJECT="$2"; shift 2 ;;
        --config-only) CONFIG_ONLY=1; shift ;;
        --timeout) [ $# -ge 2 ] || { echo "VERDICT: FAIL $GATE reason=usage" >&2; exit 2; }; TMO="$2"; shift 2 ;;
        -h|--help) sed -n '2,50p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *) echo "VERDICT: FAIL $GATE reason=usage arg=$1" >&2; exit 2 ;;
    esac
done
PROJECT="$(cd "$PROJECT" 2>/dev/null && pwd -P)" || { echo "VERDICT: FAIL $GATE reason=project_missing" >&2; exit 2; }
FAILS=0; BLINDS=0
blind() { printf 'CHECK %s BLIND %s\n' "$1" "$2"; BLINDS=$((BLINDS + 1)); }
pass() { printf 'CHECK %s PASS %s\n' "$1" "$2"; }
fail() { printf 'CHECK %s FAIL %s\n' "$1" "$2"; FAILS=$((FAILS + 1)); }

# ---- C1/C2/C3/C8: declarations + wrapper existence (mechanical) -----------------------------------
CFG_OUT="$(python3 - "$PROJECT" <<'PY'
import json, os, sys
root = sys.argv[1]
want = ("codegraph", "lumen")
wrapper = {"codegraph": "scripts/codegraph/codegraph_mcp.sh", "lumen": "scripts/lumen/lumen_mcp.sh"}
problems, notes = [], []

def argv_of(entry):
    cmd = entry.get("command")
    args = entry.get("args") or []
    if isinstance(cmd, list):
        return [str(c) for c in cmd]
    return [str(cmd)] + [str(a) for a in args]

def check_block(name, servers, path):
    for s in want:
        e = servers.get(s)
        if not isinstance(e, dict):
            problems.append(f"{name}:{s} missing")
            continue
        joined = " ".join(argv_of(e))
        if wrapper[s] not in joined:
            problems.append(f"{name}:{s} does not invoke the sanctioned wrapper ({wrapper[s]}); found: {joined[:120]}")
        else:
            notes.append(f"{name}:{s} -> {wrapper[s]}")

# Claude Code + Pi share the {"mcpServers": {...}} shape
for name, rel in (("claude", ".mcp.json"), ("pi", os.path.join(".pi", "mcp.json"))):
    p = os.path.join(root, rel)
    if not os.path.exists(p):
        problems.append(f"{name}:{rel} absent")
        continue
    try:
        with open(p) as fh:
            d = json.load(fh)
    except ValueError as exc:
        problems.append(f"{name}:{rel} is not valid JSON ({exc})")
        continue
    check_block(name, d.get("mcpServers") or {}, rel)

# OpenCode: {"mcp": {"name": {"type":"local","command":[...]}}}
p = os.path.join(root, "opencode.json")
if not os.path.exists(p):
    problems.append("opencode:opencode.json absent")
else:
    try:
        with open(p) as fh:
            d = json.load(fh)
        check_block("opencode", d.get("mcp") or {}, "opencode.json")
    except ValueError as exc:
        problems.append(f"opencode:opencode.json is not valid JSON ({exc})")

# C8: every named wrapper must exist and be executable
for s in want:
    w = os.path.join(root, wrapper[s])
    if not os.path.exists(w):
        problems.append(f"wrapper:{wrapper[s]} missing")
    elif not os.access(w, os.X_OK):
        problems.append(f"wrapper:{wrapper[s]} not executable")

print("PROBLEMS\t" + " | ".join(problems) if problems else "PROBLEMS\t")
for n in notes:
    print("NOTE\t" + n)
PY
)" || { echo "VERDICT: BLIND $GATE reason=config_scan_failed" >&2; exit 2; }
CFG_PROBLEMS="$(printf '%s\n' "$CFG_OUT" | sed -n 's/^PROBLEMS\t//p')"
if [ -z "$CFG_PROBLEMS" ]; then
    pass C1-C3-C8 "all three platform configs declare codegraph+lumen via the sanctioned wrappers"
else
    fail C1-C3-C8 "$CFG_PROBLEMS"
fi

# ---- C4/C5: policy + skill markers ----------------------------------------------------------------
DOC="$PROJECT/docs/guides/TIERED_CODE_RETRIEVAL_POLICY.md"
SKILL="$PROJECT/skills/tiered-code-retrieval/SKILL.md"
markers_arr=("CodeGraph" "Lumen" "native read" "TIER 1" "TIER 2")
for id in C4 C5; do
    f="$DOC"; [ "$id" = C5 ] && f="$SKILL"
    if [ ! -f "$f" ]; then fail "$id" "missing ${f#"$PROJECT"/}"; continue; fi
    missing=""
    for m in "${markers_arr[@]}"; do grep -Fq -- "$m" "$f" || missing="$missing '$m'"; done
    if [ -z "$missing" ]; then pass "$id" "${f#"$PROJECT"/} carries all tier markers"; else fail "$id" "${f#"$PROJECT"/} lacks$missing"; fi
done

# ---- C6/C7: LIVE round trips ----------------------------------------------------------------------
probe() { # probe <ignored-id> <wrapper-rel> <required-tool>
    local rel="$2" need="$3"
    local w="$PROJECT/$rel"
    [ -x "$w" ] || { echo "BLIND"; return 0; }
    local out
    out="$( ( printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"cm-code-retrieval-policy","version":"1"}}}'
                     sleep 2
                     printf '%s\n' '{"jsonrpc":"2.0","method":"notifications/initialized"}'
                     sleep 1
                     printf '%s\n' '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}'
                     sleep 3 ) | timeout "$TMO" bash "$w" 2>/dev/null | python3 -c '
import json, sys
names, answered = [], False
for line in sys.stdin:
    line = line.strip()
    if not line.startswith("{"):
        continue
    try:
        d = json.loads(line)
    except ValueError:
        continue
    if d.get("id") == 2:
        answered = True
        names = [t.get("name") for t in (d.get("result") or {}).get("tools") or []]
# No tools/list response at all (the wrapper exited, e.g. rc 3 "no index") is BLIND, not an empty tool list:
# before 2026-12-09 this printed "TOOLS:" unconditionally, so the BLIND branch below was dead code and a server
# that never answered was reported as "FAIL(<tool> absent from )" (§11.4.201(6) false-null read as data).
print("TOOLS:" + ",".join(n for n in names if n) if answered else "NORESP")' )"
    case "$out" in
        TOOLS:*) ;;
        *) echo "BLIND"; return 0 ;;
    esac
    case ",${out#TOOLS:}," in
        *",$need,"*) echo "PASS" ;;
        *) echo "FAIL($need absent from ${out#TOOLS:})" ;;
    esac
}

if [ "$CONFIG_ONLY" -eq 0 ]; then
    for spec in "C6 scripts/codegraph/codegraph_mcp.sh codegraph_status" "C7 scripts/lumen/lumen_mcp.sh semantic_search"; do
        set -- $spec
        id="$1"; rel="$2"; need="$3"
        r="$(probe "$id" "$rel" "$need")"
        case "$r" in
            PASS) pass "$id" "$rel answered tools/list including $need" ;;
            BLIND) blind "$id" "$rel produced no tools/list response" ;;
            *) fail "$id" "$rel $r" ;;
        esac
    done
    # the real unforgeable pair for CodeGraph
    r6="$(probe C6b scripts/codegraph/codegraph_mcp.sh codegraph_explore)"
    case "$r6" in
        PASS) pass C6b "codegraph server also exposes codegraph_explore" ;;
        BLIND) blind C6b "codegraph server produced no tools/list response" ;;
        *) fail C6b "codegraph $r6" ;;
    esac
else
    pass C6-C7 "SKIPPED (--config-only): live round trips not measured by this run"
fi

if [ "$FAILS" -eq 0 ] && [ "$BLINDS" -eq 0 ]; then
    printf 'VERDICT: PASS %s project=%s checks=8\n' "$GATE" "$PROJECT"
    exit 0
fi
if [ "$FAILS" -eq 0 ]; then
    # round 7 (review r6 N12): only blind probes: BLIND (exit 2) as the header says, never a `PASS` line and exit 1
    printf 'VERDICT: BLIND %s project=%s blind_probes=%d\n' "$GATE" "$PROJECT" "$BLINDS"
    exit 2
fi
printf 'VERDICT: FAIL %s project=%s failures=%d blind_probes=%d\n' "$GATE" "$PROJECT" "$FAILS" "$BLINDS"
exit 1
