#!/usr/bin/env bash
# cm_code_index_agent_accessible.sh — CM-CODE-INDEX-AGENT-ACCESSIBLE gate (§11.4.275(A)).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# §11.4.275(A): every code index the project maintains MUST be reachable by
# EVERY agent and every dispatched subagent through a server definition they
# can actually resolve (a committed project config or an installed plugin).
# The anchor names the two failure shapes this gate checks, and both are
# decidable in-repo without launching a model session:
#
#   1. DANGLING DEFINITION — a server IS declared in the committed config but
#      its command/args point at a script that does not exist, is not tracked
#      (so a fresh clone has no such file), or is empty. The definition exists;
#      the thing it launches does not.
#   2. ENABLED-BUT-UNDECLARED — an agent config ENABLES (or defines) a server
#      name that the committed config does not DECLARE. An agent then has a
#      name it was told to use and no resolvable definition for every other
#      agent/subagent — the "config present, nothing declared" shape the anchor
#      calls a violation, not a configuration.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_code_index_agent_accessible.sh [--root <project-root>]
#                                     [--mcp-config <rel-path>]
#                                     [--extra-config <rel-path>]... [--verbose]
#   default root:      the enclosing git work-tree of this script
#   default mcp-config: .mcp.json
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   <root>/.mcp.json                      the committed server definitions
#                                         (`mcpServers` object)
#   <root>/opencode.json                  secondary agent config (`mcp` object)
#   <root>/.claude/settings.json          secondary agent config
#                                         (`mcpServers` object and
#                                          `enabledMcpjsonServers`/`enableAllProjectMcpServers`)
#   <root> git index                      tracked-ness of each referenced script
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   One `OK`/`FAIL` line per server, `NEEDLE:` lines proving the JSON
#   extractors can see a name they are known to contain, and a final
#   `VERDICT:` line. Machine-readable.
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   None. Read-only; no network; scratch files live only in a mktemp -d.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, git, python3 (JSON parsing — a shell regex over JSON is the
#   §11.4.201(7)(c) path-is-the-instrument footgun this gate refuses to use).
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 PASS   every declared server resolves to a tracked non-empty script and
#            no agent config enables an undeclared server
#   1 FAIL   a dangling definition, or an enabled-but-undeclared server
#   2 BLIND  root unreadable, python3 missing, or an extractor failed its own
#            control needle
#   3 SKIP   no committed mcp config and no enabling/declaring agent config:
#            nothing was declared, so nothing is accessible to check
#
# ── Honest boundary (§11.4.6) ─────────────────────────────────────────────
#   This gate proves the DEFINITION resolves and the NAME SET is consistent
#   across configs. It does NOT prove a running agent can actually call the
#   tool: §11.4.275(A)'s unforgeable challenge — a real tool call returning an
#   index-only fact from a genuinely DISPATCHED subagent — cannot run in a
#   hermetic pre-build, and stays owed to the session-level harness. A gate
#   reporting PASS here must never be read as "the index answered".
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §11.4.275(A) · §11.4.80 · §11.4.201 · §11.4.273 · §11.4.289
#   Paired mutation test: cm_code_index_agent_accessible_mutation_test.sh
#   Guide: docs/scripts/cm_code_index_agent_accessible.md
#
# Classification: universal (§11.4.17). Consumer data: the config paths; the
# reachability rule itself is not configurable.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
set -uo pipefail

GATE="CM-CODE-INDEX-AGENT-ACCESSIBLE"
ANCHOR="11.4.275(A)"
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
root=""
mcp_rel=".mcp.json"
declare -a extra_rels=("opencode.json" ".claude/settings.json")
verbose=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)        root="${2:-}"; shift 2 ;;
        --mcp-config)  mcp_rel="${2:-}"; shift 2 ;;
        --extra-config) extra_rels+=("${2:-}"); shift 2 ;;
        --verbose)     verbose=1; shift ;;
        -h|--help)     sed -n '2,70p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown argument '$1'" >&2; exit 2 ;;
    esac
done

if [ -z "$root" ]; then
    root="$(git -C "${_here:?}" rev-parse --show-toplevel 2>/dev/null || true)"
fi
if [ -z "$root" ] || [ ! -d "$root" ]; then
    echo "${GATE}: BLIND — no project root (pass --root)" >&2
    exit 2
fi
root="$(cd "$root" && pwd)"

command -v python3 >/dev/null 2>&1 || { echo "${GATE}: BLIND — python3 is required to parse JSON configs safely" >&2; exit 2; }

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT

# json_servers <file> <key>: prints "<name>\t<command>\t<args-joined-by-space>"
# for a server map at <key>. Prints nothing (exit 3) when the file has no such
# key. Exits 2 on unparseable JSON — never a silent empty read.
json_servers() {
    python3 - "$1" "$2" <<'PY'
import json, sys
path, key = sys.argv[1], sys.argv[2]
try:
    with open(path, "r", encoding="utf-8") as fh:
        data = json.load(fh)
except Exception as exc:               # unreadable / not JSON
    sys.stderr.write("json-error: %s\n" % exc)
    sys.exit(2)
node = data
for part in key.split("."):
    if isinstance(node, dict) and part in node:
        node = node[part]
    else:
        sys.exit(3)
if not isinstance(node, dict):
    sys.exit(3)
for name, spec in node.items():
    if not isinstance(spec, dict):
        print("%s\t\t" % name)
        continue
    cmd = spec.get("command", "") or ""
    args = spec.get("args", []) or []
    if not isinstance(args, list):
        args = []
    print("%s\t%s\t%s" % (name, cmd, " ".join(str(a) for a in args)))
PY
}

# json_string_list <file> <key>: prints one string per line for a list at <key>.
json_string_list() {
    python3 - "$1" "$2" <<'PY'
import json, sys
path, key = sys.argv[1], sys.argv[2]
try:
    with open(path, "r", encoding="utf-8") as fh:
        data = json.load(fh)
except Exception as exc:
    sys.stderr.write("json-error: %s\n" % exc)
    sys.exit(2)
node = data
for part in key.split("."):
    if isinstance(node, dict) and part in node:
        node = node[part]
    else:
        sys.exit(3)
if isinstance(node, list):
    for item in node:
        if isinstance(item, str):
            print(item)
PY
}

# ---- control needles (§11.4.273): prove both extractors CAN see a name -----
# A zero result from an extractor that has never been shown a positive is a
# FALSE-NULL, not an absence — the instrument is certified before it is used.
printf '{"mcpServers":{"__needle_server__":{"command":"bash","args":[]}}}\n' > "$D/needle_map.json"
if ! json_servers "$D/needle_map.json" mcpServers | cut -f1 | grep -qx "__needle_server__"; then
    echo "${GATE}: NEEDLE-FAIL — the server-map extractor cannot see a name it is known to contain" >&2
    echo "${GATE}: BLIND — refusing to report an absence from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
printf '{"enabledMcpjsonServers":["__needle_server__"]}\n' > "$D/needle_list.json"
if ! json_string_list "$D/needle_list.json" enabledMcpjsonServers | grep -qx "__needle_server__"; then
    echo "${GATE}: NEEDLE-FAIL — the string-list extractor cannot see a name it is known to contain" >&2
    echo "${GATE}: BLIND — refusing to report an absence from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
echo "${GATE}: NEEDLE ok — both JSON extractors see a known-present name (positive control)"

mcp_path="${root}/${mcp_rel}"
case "$mcp_rel" in /*) mcp_path="$mcp_rel" ;; esac

declared_file="$D/declared.txt"
: > "$declared_file"
saw_any_config=0
fails=0

if [ -r "$mcp_path" ]; then
    saw_any_config=1
    # Capture the parser status EXPLICITLY, on its own line: inside `if ! cmd`
    # the `$?` seen by the body is the NEGATED status (0 on failure), so reading
    # it there would turn an unparseable config into a silent empty read — the
    # documented §11.4.201(7)(c) shell footgun.
    json_servers "$mcp_path" mcpServers > "$D/decl.txt" 2>"$D/decl.err"
    decl_rc=$?
    if [ "$decl_rc" -eq 2 ]; then
        echo "${GATE}: BLIND — ${mcp_rel} is not parseable JSON: $(cat "$D/decl.err")" >&2
        exit 2
    fi
    while IFS=$'\t' read -r name cmd args; do
        [ -n "$name" ] || continue
        printf '%s\n' "$name" >> "$declared_file"
        # Resolve each arg that names a script, stripping the documented
        # ${CLAUDE_PROJECT_DIR...}/ indirection (§11.4.275 — the definition the
        # agent actually resolves must name a file that exists).
        found_script=""
        for tok in $args; do
            cand="$tok"
            cand="${cand#\$\{CLAUDE_PROJECT_DIR:-.\}/}"
            cand="${cand#\$\{CLAUDE_PROJECT_DIR\}/}"
            case "$cand" in
                */*.sh|*/*.py) found_script="$cand" ;;
            esac
        done
        if [ -z "$found_script" ]; then
            echo "${GATE}: OK server=${name} — no script path in args (command=${cmd:-<none>}); nothing to resolve in-repo"
            continue
        fi
        abs="${root}/${found_script}"
        if [ ! -f "$abs" ]; then
            fails=$((fails + 1))
            echo "${GATE}: FAIL server=${name} reason=DANGLING_DEFINITION — ${found_script} does not exist under ${root} (the definition names a file a fresh clone does not have)"
            continue
        fi
        if [ ! -s "$abs" ]; then
            fails=$((fails + 1))
            echo "${GATE}: FAIL server=${name} reason=EMPTY_TARGET — ${found_script} exists but is zero-length"
            continue
        fi
        if git -C "${root:?}" rev-parse --git-dir >/dev/null 2>&1 \
           && ! git -C "${root:?}" ls-files --error-unmatch -- "$found_script" >/dev/null 2>&1; then
            fails=$((fails + 1))
            echo "${GATE}: FAIL server=${name} reason=UNTRACKED_TARGET — ${found_script} is not tracked; a fresh clone has no such file, so the server is unresolvable there"
            continue
        fi
        echo "${GATE}: OK server=${name} target=${found_script} state=present+nonempty+tracked"
    done < "$D/decl.txt"
fi

# ---- enabled-but-undeclared across every secondary agent config -----------
for rel in "${extra_rels[@]}"; do
    [ -n "$rel" ] || continue
    p="${root}/${rel}"
    case "$rel" in /*) p="$rel" ;; esac
    [ -r "$p" ] || continue
    saw_any_config=1
    json_servers "$p" mcp > "$D/sec_map.txt" 2>/dev/null || : > "$D/sec_map.txt"
    json_servers "$p" mcpServers > "$D/sec_map2.txt" 2>/dev/null || : > "$D/sec_map2.txt"
    json_string_list "$p" enabledMcpjsonServers > "$D/sec_list.txt" 2>/dev/null || : > "$D/sec_list.txt"

    while IFS= read -r name; do
        [ -n "$name" ] || continue
        if ! grep -qxF "$name" "$declared_file"; then
            fails=$((fails + 1))
            echo "${GATE}: FAIL server=${name} reason=ENABLED_BUT_UNDECLARED — ${rel} enables/defines it but ${mcp_rel} does not declare it (an agent is handed a name with no resolvable definition)"
        else
            echo "${GATE}: OK server=${name} source=${rel} state=declared"
        fi
    done < <(cut -f1 "$D/sec_map.txt" "$D/sec_map2.txt" "$D/sec_list.txt" 2>/dev/null | sed '/^$/d' | sort -u)
done

if [ "$saw_any_config" -eq 0 ]; then
    echo "${GATE}: SKIP — neither ${mcp_rel} nor any agent config exists: no index server is declared, so nothing is claimed accessible"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi

[ "$verbose" -eq 0 ] || echo "${GATE}: verbose — declared names: $(paste -sd, "$declared_file")"
echo "${GATE}: SUMMARY declared=$(wc -l < "$declared_file" | tr -d ' ') fail=${fails}"
if [ "$fails" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fails} code-index accessibility defect(s) (§${ANCHOR})" >&2
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi
echo "${GATE}: PASS — every declared index server resolves to a tracked non-empty target and no config enables an undeclared server (§${ANCHOR})"
echo "${GATE}: VERDICT: PASS"
exit 0
