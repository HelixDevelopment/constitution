#!/usr/bin/env python3
# ============================================================================
# repoint_mcp_registrations.py — move every LIVE codegraph MCP registration onto the read-only wrapper
# ============================================================================
# Purpose      Repoint each host agent-platform config so a CodeGraph MCP server always starts through
#              scripts/codegraph/codegraph_mcp.sh (read-only, argv `serve --mcp --no-watch`) instead of a
#              stock `codegraph serve --mcp`, whose file watcher WRITES the index and daemonizes past its
#              parent (the measured "database is locked" collision with an in-flight bulk `sync`).
#              This is the APPLY step for SD-02/SC-02; the GATE that keeps it applied is
#              scripts/gates/cm_codegraph_single_writer.sh.
# Usage        repoint_mcp_registrations.py --repo <constitution-repo> [--apply]
#                --repo DIR   the constitution checkout whose scripts/codegraph/codegraph_mcp.sh is wired.
#                             REQUIRED: the wrapper path is resolved from it at run time and never hardcoded.
#                --apply      WRITE the changes. WITHOUT it the run is a DRY RUN (safe default).
#              Sites: ~/.claude.json, ~/.gemini/settings.json, ~/.config/opencode/opencode.jsonc,
#              ~/.codex/config.toml. An absent file is skipped; a file with no matching stock entry is a
#              reported NO-OP (it may already be correct, or shaped differently — the gate is the authority).
# Inputs       The config files listed above, plus <repo>/scripts/codegraph/codegraph_mcp.sh (must exist).
# Outputs      Per-site DRY RUN / WOULD FIX / FIXED / NO-OP / SKIP lines on stdout.
# Exit         0 ok (including nothing-to-do) · 1 refused / a pattern assertion failed · 2 usage
# Side-effects with --apply: each edited file is rewritten IN PLACE with a minimal textual edit (only the
#              codegraph entry's command/args) and a one-time backup at <file>.pre-con654. Never restarts a
#              server, never edits ~/.claude/settings.json and never touches the index.
# Dependencies python3 (stdlib only). opencode .jsonc is edited textually, never re-serialised.
# Cross-refs   scripts/codegraph/codegraph_mcp.sh, scripts/gates/cm_codegraph_single_writer.sh,
#              mcp/codegraph-mcp.json, .mcp.json, docs/scripts/repoint_mcp_registrations.md,
#              constitution §11.4.80(4) / §11.4.201 / §11.4.205 (a blocking rule needs a seam, not prose)
# Classification: universal (§11.4.17) per §11.4.35 (host paths are DATA: --repo, and the site list is code).
# ============================================================================

import argparse
import json
import os
import re
import sys


def wrap_argv(repo):
    """The read-only argv every registration must use."""
    wrapper = os.path.join(repo, "scripts", "codegraph", "codegraph_mcp.sh")
    return ["bash", wrapper, "serve", "--mcp", "--no-watch"]


# Each site: (path template, kind, indent for the args line)
SITES = [
    ("~/.claude.json", "json", "      "),
    ("~/.gemini/settings.json", "json", "      "),
    ("~/.config/opencode/opencode.jsonc", "jsonc", "        "),
    ("~/.codex/config.toml", "toml", None),
]

JSON_PAT = re.compile(
    r'"command"\s*:\s*"codegraph"\s*,\s*"args"\s*:\s*\[\s*"serve"\s*,\s*"--mcp"'
    r'(\s*,\s*"[^"]*")*\s*\]',
    re.DOTALL,
)
JSONC_ARRAY_PAT = re.compile(
    r'"command"\s*:\s*\[\s*"codegraph"\s*,\s*"serve"\s*,\s*"--mcp"(\s*,\s*"[^"]*")*\s*\]',
    re.DOTALL,
)
TOML_OLD = '[mcp_servers.codegraph]\ncommand = "codegraph"\nargs = ["serve", "--mcp"]'
TOML_PAT = re.compile(
    r'\[mcp_servers\.codegraph\]\ncommand\s*=\s*"codegraph"\n'
    r'args\s*=\s*\[\s*"serve"\s*,\s*"--mcp"\s*\]'
)


def fix_json(raw, repo, indent):
    """Replace one stock `command`+`args` pair with the wrapper form, minimally."""
    argv = wrap_argv(repo)
    new = f'"command": "{argv[0]}",\n{indent}"args": {json.dumps(argv[1:])}'
    return JSON_PAT.subn(new, raw)


def fix_jsonc_array(raw, repo):
    """opencode form: "command": ["codegraph","serve","--mcp"] -> [bash, wrapper, serve, --mcp, --no-watch]."""
    argv = wrap_argv(repo)
    body = ",\n".join(f'            "{a}"' for a in argv)
    return JSONC_ARRAY_PAT.subn(f'"command": [\n{body}\n          ]', raw)


def fix_toml(raw, repo):
    """Codex form: [mcp_servers.codegraph] command/args."""
    argv = wrap_argv(repo)
    new = (
        f'[mcp_servers.codegraph]\ncommand = "{argv[0]}"\n'
        f'args = [{", ".join(chr(34) + a + chr(34) for a in argv[1:])}]'
    )
    if TOML_OLD in raw:
        return raw.replace(TOML_OLD, new, 1), 1
    return TOML_PAT.subn(lambda _m: new, raw)


def read_text(path):
    with open(path, encoding="utf-8") as fh:
        return fh.read()


def write_text(path, text):
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(text)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", required=True,
                    help="constitution repo root (the wrapper lives under it)")
    ap.add_argument("--apply", action="store_true",
                    help="WRITE the changes; without it this is a dry run")
    a = ap.parse_args()
    repo = os.path.abspath(os.path.expanduser(a.repo))
    wrapper = os.path.join(repo, "scripts", "codegraph", "codegraph_mcp.sh")
    if not os.path.isfile(wrapper):
        print(f"REFUSING: wrapper not found at {wrapper} — pull the constitution and re-run",
              file=sys.stderr)
        return 2
    for tmpl, kind, indent in SITES:
        path = os.path.expanduser(tmpl)
        if not os.path.isfile(path):
            print(f"SKIP absent: {path}")
            continue
        raw = read_text(path)
        if kind == "toml":
            out, n = fix_toml(raw, repo)
        elif kind == "jsonc":
            out, n = fix_jsonc_array(raw, repo)
        else:
            out, n = fix_json(raw, repo, indent)
        if n == 0:
            print(f"NO-OP (no stock codegraph registration matched): {path}")
            continue
        if a.apply:
            bak = path + ".pre-con654"
            if not os.path.exists(bak):
                write_text(bak, raw)
            write_text(path, out)
            print(f"FIXED {path} ({n} site(s); backup {os.path.basename(bak)})")
        else:
            print(f"WOULD FIX {path} ({n} site(s)) — re-run with --apply to write")
    return 0


if __name__ == "__main__":
    sys.exit(main())
