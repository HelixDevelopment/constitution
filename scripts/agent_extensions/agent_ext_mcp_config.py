#!/usr/bin/env python3
# scripts/agent_extensions/agent_ext_mcp_config.py
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Register (or re-register) ONE MCP server entry in a CLI agent's own MCP
#   configuration file, without ever clobbering the operator's other entries.
#   This is the config-file seam behind install_agent_extensions.sh's
#   `mcp-config` wiring kind; it exists because every agent on the host keeps
#   its MCP servers in a DIFFERENT file and a DIFFERENT syntax (§11.4.6 — the
#   format is measured per platform, never assumed):
#
#     json   (Claude Code .mcp.json, Pi .pi/mcp.json, Gemini/Qwen settings.json)
#            {"mcpServers": {"<name>": {"command": …, "args": […]}}}
#     jsonc  (OpenCode/Kilo opencode.json / kilo.jsonc)
#            {"mcp": {"<name>": {"type": "local", "command": [cmd, …]}}}
#     toml   (Codex ~/.codex/config.toml)
#            [mcp_servers.<name>]\ncommand = "…"\nargs = […]
#
#   The merge is MINIMAL and IDEMPOTENT: a file that already carries the exact
#   entry is reported `already-present` and NOT rewritten (a second run is a
#   byte-level no-op, §11.4.228(D) idempotent bootstrap). A file carrying a
#   DIFFERENT entry for the same server name is reported `relinked` and only
#   that server's own subtree/table is replaced. Everything else in the file is
#   preserved verbatim — for JSON, key order and the operator's existing
#   servers; for TOML, every byte outside the server's own table.
#
#   Every write is verified by RE-READING the file and asserting the entry now
#   parses to exactly what was asked for (§11.4.200 verify-after-write). A write
#   that cannot be verified is reported `failed` with the reason — this tool
#   never reports a success it did not observe (§11.4.5 / §11.4.6).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   agent_ext_mcp_config.py --file PATH --format json|jsonc|toml \
#       --server NAME --command CMD [--arg ARG]… \
#       [--env KEY=VALUE]… [--no-create] [--dry-run] [--json]
#
#     --file PATH     the agent's MCP configuration file (created when absent,
#                     unless --no-create). Parent directories are created.
#     --format        json | jsonc | toml — the file's syntax (platform DATA)
#     --server NAME   the MCP server name to register (e.g. codegraph)
#     --command CMD   the executable to launch
#     --arg ARG       one argument (repeatable, order preserved)
#     --env KEY=VAL   one environment entry (repeatable)
#     --no-create     refuse to create a missing file (report `unsupported`)
#     --dry-run       plan and report; write nothing
#     --json          machine-readable report on stdout
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One line on stdout (TAB separated), or one JSON object with --json:
#     STATUS<TAB>already-present|installed|relinked|would-install|would-relink|
#                unsupported|failed<TAB><detail>
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  the entry is present exactly as requested (or would be, under --dry-run),
#      or the file format cannot carry MCP servers (unsupported)
#   1  FAIL — the entry could not be written or did not verify
#   2  usage error, or the existing file is unparseable (it is never rewritten
#      blind: an unparseable operator file must be fixed by the operator first)
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Reads PATH; writes PATH (atomically: temp file in the same directory, then
#   rename) unless --dry-run / already-present / unsupported. Creates parent
#   directories. Never touches any other file, never the network.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   python3 >= 3.11 (tomllib for the toml read path; the write path is textual
#   so the operator's formatting survives).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.228(D) extension auto-wiring, §11.4.280 honest per-platform coverage,
#   §11.4.275 (CodeGraph/Lumen reachable to every agent), §11.4.200
#   verify-after-write, §11.4.5 recorded evidence, §11.4.201 fail-loud.
#   Caller: scripts/agent_extensions/install_agent_extensions.sh
#   Tests:  tests/extensions/test_agent_ext_mcp_config.py
# Classification: universal (§11.4.17).
"""Register one MCP server entry in a CLI agent's own MCP config file."""

from __future__ import annotations

import argparse
import contextlib
import json
import os
import re
import sys
import tempfile
from typing import NoReturn

try:  # python >= 3.11; absence is a runtime CONFIG error for the toml format only
    import tomllib
except ModuleNotFoundError:  # pragma: no cover - exercised on 3.10 hosts
    tomllib = None  # type: ignore[assignment]

JSON_FORMATS = ("json", "jsonc")
TOML_FORMAT = "toml"
VALID_FORMATS = JSON_FORMATS + (TOML_FORMAT,)


def _die(msg: str, code: int = 2) -> NoReturn:
    sys.stderr.write(f"agent_ext_mcp_config: {msg}\n")
    sys.exit(code)


def _strip_jsonc(text: str) -> str:
    """Remove // and /* */ comments plus trailing commas so json can parse.

    A single left-to-right scan over the text, so a '//' inside a string (an
    operator URL, say) is never mistaken for a comment — the failure mode that
    makes naive jsonc stripping corrupt real config files.
    """
    out: list[str] = []
    i, n = 0, len(text)
    in_str = False
    esc = False
    while i < n:
        ch = text[i]
        if in_str:
            out.append(ch)
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                in_str = False
            i += 1
            continue
        if ch == '"':
            in_str = True
            out.append(ch)
            i += 1
            continue
        if ch == "/" and i + 1 < n and text[i + 1] == "/":
            while i < n and text[i] != "\n":
                i += 1
            continue
        if ch == "/" and i + 1 < n and text[i + 1] == "*":
            i += 2
            while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"):
                i += 1
            i += 2
            continue
        out.append(ch)
        i += 1
    cleaned = "".join(out)
    # trailing commas before } or ]
    return re.sub(r",(\s*[}\]])", r"\1", cleaned)


def _read(path: str) -> str:
    try:
        with open(path, encoding="utf-8") as fh:
            return fh.read()
    except FileNotFoundError:
        return ""
    except OSError as exc:
        _die(f"cannot read {path}: {exc}", 1)


def _parse_json(path: str, text: str, fmt: str) -> dict:
    if not text.strip():
        return {}
    try:
        doc = json.loads(_strip_jsonc(text) if fmt == "jsonc" else text)
    except json.JSONDecodeError as exc:
        _die(
            f"{path} is not parseable as {fmt} ({exc}); refusing to rewrite an"
            " operator file that is already invalid — fix it first",
            2,
        )
    if not isinstance(doc, dict):
        _die(f"{path} does not hold a JSON object at the top level", 2)
    return doc


def _parse_toml(path: str, text: str) -> dict:
    if not text.strip():
        return {}
    if tomllib is None:
        _die("python3 >= 3.11 is required for the toml format (tomllib absent)", 2)
    try:
        parsed = tomllib.loads(text)
    except (tomllib.TOMLDecodeError, ValueError) as exc:
        _die(
            f"{path} is not parseable as TOML ({exc}); refusing to rewrite an"
            " operator file that is already invalid — fix it first",
            2,
        )
    return parsed


def _atomic_write(path: str, text: str) -> None:
    directory = os.path.dirname(os.path.abspath(path)) or "."
    os.makedirs(directory, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=directory, prefix=".agent_ext_mcp.", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(text)
        os.replace(tmp, path)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(tmp)
        raise


# ── the desired entry, per file syntax ───────────────────────────────────────
def desired_json(command: str, args: list[str], env: dict[str, str]) -> dict:
    entry: dict = {"command": command, "args": list(args)}
    if env:
        entry["env"] = dict(env)
    return entry


def desired_jsonc(command: str, args: list[str], env: dict[str, str]) -> dict:
    entry: dict = {"type": "local", "command": [command] + list(args), "disabled": False}
    if env:
        entry["environment"] = dict(env)
    return entry


def toml_block(server: str, command: str, args: list[str], env: dict[str, str]) -> str:
    lines = [f"[mcp_servers.{server}]", f'command = {json.dumps(command)}']
    lines.append("args = [{}]".format(", ".join(json.dumps(a) for a in args)))
    if env:
        for key, val in env.items():
            lines.append("env.{} = {}".format(json.dumps(key).strip('"'), json.dumps(val)))
    return "\n".join(lines) + "\n"


# ── JSON / JSONC merge ──────────────────────────────────────────────────────
def merge_json(path: str, text: str, fmt: str, server: str, want: dict,
               dry_run: bool) -> tuple[str, str]:
    doc = _parse_json(path, text, fmt)
    if fmt == "jsonc":
        container_name = "mcp"
        nested = doc.get("mcp")
        # OpenCode/Kilo also accept a legacy {"mcp": {"servers": {...}}} shape
        if isinstance(nested, dict) and isinstance(nested.get("servers"), dict) \
                and all(k in ("servers", "enabled", "disabled") for k in nested):
            container_name = "mcp.servers"
            container = nested["servers"]
        else:
            container = nested if isinstance(nested, dict) else {}
    else:
        container_name = "mcpServers"
        container = doc.get("mcpServers")
        if not isinstance(container, dict):
            container = {}

    current = container.get(server)
    if current == want:
        return "already-present", f"{path} already carries {server} exactly"

    status = "relinked" if current is not None else "installed"
    if dry_run:
        return ("would-relink" if current is not None else "would-install",
                f"{path}: {server} -> {json.dumps(want, sort_keys=True)}")

    container[server] = want
    if fmt == "jsonc":
        if container_name == "mcp.servers":
            doc.setdefault("mcp", {})["servers"] = container
        else:
            doc["mcp"] = container
    else:
        doc["mcpServers"] = container
    indent = 2
    _atomic_write(path, json.dumps(doc, indent=indent, ensure_ascii=False) + "\n")

    # verify-after-write (§11.4.200): re-read the file we just wrote
    back = _parse_json(path, _read(path), fmt)
    got = (back.get("mcp", {}).get("servers", {}) if container_name == "mcp.servers"
           else back.get("mcp", {}) if fmt == "jsonc" else back.get("mcpServers", {}))
    if got.get(server) != want:
        return "failed", f"verify-after-write failed: {path} does not carry {server} as written"
    return status, f"{path}: {server} entry written and verified"


# ── TOML merge ──────────────────────────────────────────────────────────────
TABLE_RE = re.compile(r"^\s*\[\s*mcp_servers\s*\.\s*(?:\"([^\"]+)\"|([A-Za-z0-9_.-]+))\s*\]\s*$")


def _toml_table_span(lines: list[str], server: str) -> tuple[int, int] | None:
    """Return [start, end) of the server's own table, or None when absent."""
    start = None
    for idx, line in enumerate(lines):
        m = TABLE_RE.match(line)
        if not m:
            continue
        name = m.group(1) or m.group(2)
        if start is None:
            if name == server:
                start = idx
            continue
        return start, idx  # the next table header ends the server's table
    if start is not None:
        return start, len(lines)
    return None


def merge_toml(path: str, text: str, server: str, command: str, args: list[str],
               env: dict[str, str], dry_run: bool) -> tuple[str, str]:
    doc = _parse_toml(path, text)
    current = (doc.get("mcp_servers") or {}).get(server)
    want = {"command": command, "args": list(args)}
    if env:
        want["env"] = dict(env)
    if current == want:
        return "already-present", f"{path} already carries [mcp_servers.{server}] exactly"

    status = "relinked" if current is not None else "installed"
    if dry_run:
        return ("would-relink" if current is not None else "would-install",
                f"{path}: [mcp_servers.{server}] -> {json.dumps(want, sort_keys=True)}")

    lines = text.splitlines(keepends=True)
    block = toml_block(server, command, args, env).splitlines(keepends=True)
    span = _toml_table_span(lines, server)
    if span is None:
        body = "".join(lines)
        if body and not body.endswith("\n"):
            body += "\n"
        if body.strip():
            body += "\n"
        new_text = body + "".join(block)
    else:
        start, end = span
        # A blank line or a comment sitting immediately before the NEXT table
        # header belongs to that table (the conventional reading), so the
        # replaced span stops before them: an operator's "# --- Headroom ---"
        # comment must survive a codegraph re-registration (caught by this
        # tool's own preservation test).
        while end > start + 1 and (not lines[end - 1].strip()
                                   or lines[end - 1].lstrip().startswith("#")):
            end -= 1
        new_text = "".join(lines[:start]) + "".join(block) + "".join(lines[end:])
    _atomic_write(path, new_text)

    back = _parse_toml(path, _read(path))
    if (back.get("mcp_servers") or {}).get(server) != want:
        return "failed", (f"verify-after-write failed: {path} does not carry"
                          f" [mcp_servers.{server}] as written")
    return status, f"{path}: [mcp_servers.{server}] written and verified"


VALUE_OPTS = ("--file", "--format", "--server", "--command", "--arg", "--env")


def _normalize_argv(argv: list[str]) -> list[str]:
    """Rewrite `--opt VALUE` into `--opt=VALUE` for every value-taking option.

    argparse decides "is this token an option?" from the token's own prefix, so a
    REAL MCP argument that starts with a dash — `--arg --mcp` is the canonical
    case, and every stdio MCP server takes `--mcp` — is rejected as an unknown
    option ("expected one argument"). Joining the pair with `=` removes the
    ambiguity at the front door, so callers never have to know the workaround
    (found by this tool's own first test run, not by inspection).
    """
    out: list[str] = []
    i = 0
    while i < len(argv):
        tok = argv[i]
        if tok in VALUE_OPTS and i + 1 < len(argv):
            out.append(f"{tok}={argv[i + 1]}")
            i += 2
            continue
        out.append(tok)
        i += 1
    return out


def main(argv: list[str]) -> int:
    argv = _normalize_argv(argv)
    ap = argparse.ArgumentParser(
        prog="agent_ext_mcp_config.py",
        description="Register one MCP server entry in a CLI agent's MCP config file.")
    ap.add_argument("--file", required=True)
    ap.add_argument("--format", required=True, choices=VALID_FORMATS)
    ap.add_argument("--server", required=True)
    ap.add_argument("--command", required=True)
    ap.add_argument("--arg", action="append", default=[])
    ap.add_argument("--env", action="append", default=[])
    ap.add_argument("--no-create", action="store_true")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--json", action="store_true")
    ns = ap.parse_args(argv)

    env: dict[str, str] = {}
    for pair in ns.env:
        if "=" not in pair:
            _die(f"--env needs KEY=VALUE, got {pair!r}")
        key, val = pair.split("=", 1)
        env[key] = val

    path = ns.file
    if ns.no_create and not os.path.exists(path):
        status, detail = "unsupported", f"{path} does not exist and --no-create was given"
    else:
        text = _read(path)
        if ns.format == TOML_FORMAT:
            status, detail = merge_toml(path, text, ns.server, ns.command, ns.arg, env,
                                        ns.dry_run)
        else:
            want = (desired_jsonc(ns.command, ns.arg, env) if ns.format == "jsonc"
                    else desired_json(ns.command, ns.arg, env))
            status, detail = merge_json(path, text, ns.format, ns.server, want, ns.dry_run)

    if ns.json:
        json.dump({"file": path, "server": ns.server, "status": status, "detail": detail},
                  sys.stdout, indent=2, sort_keys=True)
        sys.stdout.write("\n")
    else:
        sys.stdout.write(f"STATUS\t{status}\t{detail}\n")
    return 1 if status == "failed" else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
