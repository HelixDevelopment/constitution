#!/usr/bin/env bash
# cm_codegraph_wired.sh — §11.4.78/§11.4.80 CM-CODEGRAPH-WIRED
#
# Purpose:  FAIL when the structural CodeGraph index is not reachable by an agent as a
#           registered MCP tool through the sanctioned in-repo wrapper. A configured
#           server whose command does not resolve, or a `serve --mcp` that omits
#           `--no-watch`, is the measured "database is locked" incident configuration
#           (§11.4.78 EXTENSION 2026-09-25), so the wiring is asserted, not assumed.
# Usage:    cm_codegraph_wired.sh [--root DIR] [--mcp-file FILE]
# Inputs:   --root      repo root (default: this script's repository root)
#           --mcp-file  MCP registration file (default: <root>/.mcp.json)
# Outputs:  "VERDICT: PASS|FAIL|BLIND|SKIP <reason>"; exit 0 PASS, 1 FAIL, 2 BLIND, 3 SKIP.
# Side-effects: none (read-only).
# Dependencies: bash, python3.
# Cross-refs:  Constitution.md §11.4.78, §11.4.80(5); scripts/codegraph/codegraph_mcp.sh;
#              docs/scripts/cm_codegraph_wired.md; paired §1.1
#              scripts/gates/cm_codegraph_wired_mutation_test.sh.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MCP="$ROOT/.mcp.json"
while [ $# -gt 0 ]; do
    case "$1" in
        --root) ROOT="${2:?}"; shift 2 ;;
        --mcp-file) MCP="${2:?}"; shift 2 ;;
        -h|--help) sed -n '2,20p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *) printf 'usage: %s [--root DIR] [--mcp-file FILE]\n' "$(basename "$0")" >&2; exit 2 ;;
    esac
done
python3 - "$ROOT" "$MCP" <<'PY'
import json, os, sys
root, mcp = sys.argv[1], sys.argv[2]
if not os.path.isfile(mcp):
    print(f"VERDICT: BLIND no_mcp_file ({mcp})"); sys.exit(2)
try:
    data = json.load(open(mcp, encoding="utf-8"))
except Exception as e:
    print(f"VERDICT: BLIND unparseable_mcp_file ({mcp}: {e})"); sys.exit(2)
servers = data.get("mcpServers") or {}
if not servers:
    print("VERDICT: SKIP no_mcp_servers_declared"); sys.exit(3)
srv = servers.get("codegraph")
if srv is None:
    print(f"VERDICT: FAIL codegraph MCP server not registered (registered: {sorted(servers)})"); sys.exit(1)
args = [str(a) for a in (srv.get("args") or [])]
cmd = str(srv.get("command") or "")
sub = lambda s: s.replace("${CLAUDE_PROJECT_DIR:-.}", root).replace("${CLAUDE_PROJECT_DIR}", root)
script = next((sub(a) for a in args if sub(a).endswith(".sh")), None)
if not script:
    print("VERDICT: FAIL codegraph server declares no in-repo wrapper script argument"); sys.exit(1)
abs_script = script if os.path.isabs(script) else os.path.join(root, script)
if not os.path.isfile(abs_script):
    print(f"VERDICT: FAIL wrapper does not resolve: {abs_script}"); sys.exit(1)
if not os.access(abs_script, os.X_OK):
    print(f"VERDICT: FAIL wrapper is not executable: {abs_script}"); sys.exit(1)
if "serve" in args and "--mcp" in args and "--no-watch" not in args:
    print("VERDICT: FAIL `serve --mcp` without --no-watch: the watcher writes the index and "
          "collides with an in-flight bulk sync (§11.4.78 EXTENSION)"); sys.exit(1)
print(f"VERDICT: PASS codegraph registered via {os.path.relpath(abs_script, root)} "
      f"(command={cmd or 'default'}, no-watch={'--no-watch' in args})")
PY
exit $?
