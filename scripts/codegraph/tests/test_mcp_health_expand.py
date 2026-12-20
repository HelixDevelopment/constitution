#!/usr/bin/env python3
# ============================================================================
# test_mcp_health_expand.py — unit tests for codegraph_mcp_health.effective_cmd's ${VAR} expansion
# ============================================================================
# Purpose      The project .mcp.json declares the wrapper as "${CLAUDE_PROJECT_DIR:-.}/scripts/codegraph/codegraph_mcp.sh"
#              (since 91f5d341, 2026-12-05). The MCP client expands ${VAR} and ${VAR:-default} before it launches the
#              server; the health tool did not, so it looked for a file literally named
#              "<project>/${CLAUDE_PROJECT_DIR:-.}/scripts/..." (H3 FAIL) and launched bash on that literal path
#              (H8 FAIL, rc 127) on every checkout. These cases pin the client-equivalent expansion, and the refusal of a
#              reference the client could not expand either (never a silent empty string).
# Usage        python3 test_mcp_health_expand.py            (CG_DIR overrides the directory holding the module)
# Outputs      `RESULT <id> PASS|FAIL <description>` lines + `SUMMARY cases=N failed=M`; exit 1 on any failure
# Side effects none (no files, no processes)
# Cross-refs   ../codegraph_mcp_health.py, scripts/gates/cm_codegraph_mcp_health.sh, constitution §11.4.201/.224
# ============================================================================
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CG_DIR = os.environ.get("CG_DIR") or os.path.dirname(HERE)
sys.path.insert(0, CG_DIR)
import codegraph_mcp_health as H  # late import by design: sys.path is extended above

PROJ = "/proj/root"
fails = 0
n = 0


def case(cid, desc, srv, env, want):
    global fails, n
    n += 1
    saved = dict(os.environ)
    try:
        for k in ("CLAUDE_PROJECT_DIR", "CG_T_SET", "CG_T_UNSET", "CG_T_EMPTY"):
            os.environ.pop(k, None)
        os.environ.update(env)
        try:
            got = H.effective_cmd(srv, PROJ)
        except ValueError as e:
            got = ("ValueError", str(e).split(":")[0])
    finally:
        os.environ.clear()
        os.environ.update(saved)
    ok = got == want
    if not ok:
        fails += 1
    print("RESULT {} {} {}{}".format(cid, "PASS" if ok else "FAIL", desc, "" if ok else " got={!r} want={!r}".format(got, want)))


W = "${CLAUDE_PROJECT_DIR:-.}/scripts/codegraph/codegraph_mcp.sh"
case("E1", "the declared project form resolves to THIS project's wrapper",
     {"command": "bash", "args": [W, "serve"]}, {}, ["bash", PROJ + "/scripts/codegraph/codegraph_mcp.sh", "serve"])
case("E2", "CLAUDE_PROJECT_DIR is the project under test, not the caller's environment",
     {"command": "bash", "args": [W]}, {"CLAUDE_PROJECT_DIR": "/some/other/checkout"},
     ["bash", PROJ + "/scripts/codegraph/codegraph_mcp.sh"])
case("E3", "plain ${VAR} expands from the environment",
     {"command": "bash", "args": ["${CG_T_SET}/x.sh"]}, {"CG_T_SET": "/opt/t"}, ["bash", "/opt/t/x.sh"])
case("E4", "${VAR:-default} takes the default when VAR is unset",
     {"command": "bash", "args": ["${CG_T_UNSET:-/d}/x.sh"]}, {}, ["bash", "/d/x.sh"])
case("E5", "${VAR:-default} takes the default when VAR is empty",
     {"command": "bash", "args": ["${CG_T_EMPTY:-/d}/x.sh"]}, {"CG_T_EMPTY": ""}, ["bash", "/d/x.sh"])
case("E6", "an unset ${VAR} with no default is refused, never expanded to an empty string",
     {"command": "bash", "args": ["${CG_T_UNSET}/x.sh"]}, {}, ("ValueError", "unexpandable"))
case("E7", "golden-FALSE: an argument with no reference passes through byte-identical",
     {"command": "bash", "args": ["scripts/codegraph/codegraph_mcp.sh", "--no-watch"]}, {},
     ["bash", "scripts/codegraph/codegraph_mcp.sh", "--no-watch"])
case("E8", "the command field is expanded too",
     {"command": "${CG_T_SET}/bin/run", "args": []}, {"CG_T_SET": "/opt/t"}, ["/opt/t/bin/run"])

print("SUMMARY cases={} failed={}".format(n, fails))
sys.exit(1 if fails else 0)
