#!/usr/bin/env python3
# scripts/agent_extensions/agent_ext_hooks_config.py
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Register (or re-register, or remove) ONE PreToolUse hook entry in a CLI
#   agent's own JSON settings file, without ever touching the operator's other
#   hooks, without re-formatting an entry it does not own, and without ever
#   reporting a write it did not observe.
#
#   It exists because of a MEASURED defect (§11.4.287 final paragraph): the
#   destructive-path guard, the forbidden-command guard and the branch/label
#   guards were SHIPPED in this repository and wired to NOTHING. A consuming
#   project (`/mnt/DATA1TB/projects/llm_catalog`, measured 2026-12) had no
#   settings file at all, so every guard was inert there. "Shipped, not
#   registered" is the failure mode §11.4.287 names in its own text; this tool
#   plus wire_hooks() in install_agent_extensions.sh is the registration seam.
#
#   The merge is MINIMAL and KEYED (§11.4.177 extend-don't-reimplement: the
#   structural-merge discipline scripts/label-sync/install_label_sync.sh already
#   proved for the same Claude settings file, re-expressed in Python because the
#   agent-extension seam is Python-driven):
#
#     * an entry belongs to this tool iff ANY of its `hooks[].command` strings
#       contains the --marker token. That is the ONLY ownership test, so another
#       tool writing its own entries into the same file is never disturbed —
#       each writer owns its own marker (§11.4.119 single-owner).
#     * an owned entry whose matcher + hooks already equal the request is
#       reported `unchanged` and the file is NOT rewritten (a second apply is a
#       byte-level no-op).
#     * a foreign entry is never reordered, re-formatted or dropped. After the
#       write the file is RE-READ and every foreign entry is compared, item by
#       item, with what was there before; a mismatch is reported `failed`
#       (§11.4.200 verify-after-write, §11.4.201 assert the real condition).
#     * `--remove` deletes ONLY entries this tool owns, and removes the keys it
#       emptied, so an uninstall is a real rollback.
#
#   It refuses a file it cannot parse (`invalid`), a hooks value of the wrong
#   shape (`conflict`) and a path that is not a regular file (`conflict`), and
#   it never repairs JSON: a settings file this tool cannot read is a settings
#   file a silent re-serialisation would destroy.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   agent_ext_hooks_config.py --file PATH --event EVENT --matcher MATCHER \
#       --command CMD --marker TOKEN [OPTIONS]
#     --file PATH        the agent's hook settings file (created when absent)
#     --event EVENT      hook event key under "hooks" (default PreToolUse)
#     --matcher MATCHER  the tool-name matcher for the entry (e.g. "Bash")
#     --command CMD      the command the platform runs (verbatim)
#     --marker TOKEN     substring that identifies THIS tool's entries
#                        (e.g. the guard's basename). Required: without it the
#                        ownership test would match everything.
#     --timeout SECONDS  optional per-hook timeout to record
#     --dry-run          plan only, write nothing
#     --remove           delete the owned entry (rollback)
#     --json             emit one JSON object instead of the STATUS line
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The settings file (may be absent). JSON only: this tool has measured the
#   JSON shape for the platforms it registers for and REFUSES any other syntax
#   rather than guessing a serialiser (§11.4.6). A symlinked settings file is
#   edited at its target (the link survives).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout, exactly one of:
#     STATUS<TAB><status><TAB><detail>          (default)
#     {"status": "...", "detail": "...", ...}   (--json)
#   status = created | updated | unchanged | would-created | would-updated |
#            removed | would-removed | absent | conflict | invalid | skip | failed
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  the requested state holds (created/updated/unchanged/removed/absent, or a
#      dry-run plan)
#   1  REFUSED: the file is not valid JSON, a key this tool must understand has
#      the wrong shape, the path is not a regular file, or verify-after-write
#      failed — nothing is silently accepted
#   2  cannot determine: bad usage
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Writes (never under --dry-run):
#     * a backup `<file>.helix-hooks.bak.<UTCstamp>`, created 0600 FROM BIRTH
#       (O_EXCL with the mode passed to open: no umask window — a settings file
#       can hold an env block with a token), only when the file exists, its
#       content CHANGES, and no existing backup of that file already holds the
#       same bytes (re-applying never piles up copies);
#     * the file itself, atomically (temp file in the same directory + fsync +
#       rename). Created files are 0600; an existing file keeps its mode.
#   Creates the parent directory when absent.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   python3 (stdlib only).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.287 (destructive-path safeguard), §11.4.280 (per-agent honest
#   coverage), §11.4.228(D) (auto-wiring on pull), §11.4.201 (fail closed, never
#   fail silent), §11.4.200 (verify-after-write), §11.4.119 (single owner per
#   entry), §11.4.177 (extend, never reimplement), §11.4.6 (never guess a
#   format). Caller: scripts/agent_extensions/install_agent_extensions.sh
#   (wire_hooks). Docs: docs/scripts/agent_ext_hooks_config.md,
#   docs/guides/guard_hook_registration.md, docs/extensions/EXTENSIONS_CATALOG.md.
#   Tests: tests/extensions/test_guard_hooks_registration.sh (end-to-end
#   block/allow), ..._mutation.sh (paired §1.1 mutations).
# Classification: universal (§11.4.17).
"""Register one PreToolUse hook entry in an agent's JSON settings file."""

from __future__ import annotations

import argparse
import contextlib
import copy
import datetime
import json
import os
import pathlib
import sys
import tempfile
from typing import Any, NoReturn

PROG = "agent_ext_hooks_config"
REFUSED_STATUSES = ("invalid", "conflict", "failed")


class Refused(Exception):
    """A refusal that must not write anything (exit 1)."""

    def __init__(self, status: str, detail: str) -> None:
        super().__init__(detail)
        self.status = status
        self.detail = detail


def emit(status: str, detail: str, path: str = "", event: str = "", **extra: Any) -> NoReturn:
    """Print the single status line and exit with the matching code."""
    payload: dict[str, Any] = {"status": status, "detail": detail}
    if path:
        payload["file"] = path
    if event:
        payload["event"] = event
    payload.update(extra)
    want_json = bool(payload.pop("_json", False))
    if want_json:
        json.dump(payload, sys.stdout, indent=2, sort_keys=True)
        sys.stdout.write("\n")
    else:
        sys.stdout.write(f"STATUS\t{status}\t{detail}\n")
    sys.stdout.flush()
    sys.exit(1 if status in REFUSED_STATUSES else 0)


def read_text(path: str) -> str:
    try:
        with open(path, "rb") as fh:
            raw = fh.read()
    except OSError as exc:
        raise Refused("skip", f"cannot read {path}: {exc}") from None
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError:
        raise Refused("invalid", f"{path} is not valid UTF-8 (refusing to rewrite it)") from None


def load_settings(path: str, text: str) -> dict[str, Any]:
    """Parse the settings file. An empty file is treated as an empty object."""
    if text.strip() == "":
        return {}
    try:
        doc = json.loads(text)
    except json.JSONDecodeError as exc:
        raise Refused(
            "invalid", f"{path} is not valid JSON ({exc}) — refusing to rewrite it"
        ) from None
    if not isinstance(doc, dict):
        raise Refused("invalid", f"{path} does not hold a JSON object at top level") from None
    return doc


def hooks_map(doc: dict[str, Any], path: str) -> dict[str, Any] | None:
    """The `hooks` object, or None when absent. Refuses a wrong-typed value."""
    hooks = doc.get("hooks")
    if hooks is None:
        return None
    if not isinstance(hooks, dict):
        raise Refused("conflict", f'{path} has a non-object "hooks" value — not overwritten') from None
    return hooks


def event_list(hooks: dict[str, Any] | None, event: str, path: str) -> list[Any] | None:
    if hooks is None:
        return None
    entries = hooks.get(event)
    if entries is None:
        return None
    if not isinstance(entries, list):
        raise Refused(
            "conflict", f'{path} has a non-array "hooks.{event}" value — not overwritten'
        ) from None
    return entries


def is_ours(entry: Any, marker: str) -> bool:
    """True iff this entry belongs to the tool named by `marker`.

    Ownership is read from the hook COMMANDS only: an entry whose command runs
    our guard script is ours; anything else (including an operator entry with a
    different command) is foreign and never touched.
    """
    if not isinstance(entry, dict):
        return False
    inner = entry.get("hooks")
    if not isinstance(inner, list):
        return False
    for hook in inner:
        if isinstance(hook, dict):
            cmd = hook.get("command")
            if isinstance(cmd, str) and marker in cmd:
                return True
    return False


def want_entry(matcher: str, command: str, timeout: int | None) -> dict[str, Any]:
    hook: dict[str, Any] = {"type": "command", "command": command}
    if timeout is not None:
        hook["timeout"] = timeout
    return {"matcher": matcher, "hooks": [hook]}


def detect_indent(text: str) -> int:
    """Best-effort indentation width of the existing document (2 when unsure)."""
    for line in text.splitlines():
        stripped = line.lstrip(" ")
        if stripped and stripped != line:
            return len(line) - len(stripped)
    return 2


def dump_settings(doc: dict[str, Any], indent: int, had_trailing_newline: bool) -> str:
    out = json.dumps(doc, indent=indent, ensure_ascii=False, sort_keys=False)
    return out + ("\n" if had_trailing_newline else "")


def write_atomic(path: str, text: str, mode: int) -> None:
    directory = os.path.dirname(os.path.abspath(path)) or "."
    try:
        os.makedirs(directory, exist_ok=True)
    except OSError as exc:
        raise Refused("conflict", f"cannot create {directory}: {exc}") from None
    fd, tmp = tempfile.mkstemp(prefix=".helix-hooks.", dir=directory)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(text)
            fh.flush()
            os.fsync(fh.fileno())
        os.chmod(tmp, mode)
        os.replace(tmp, path)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(tmp)
        raise
    # fsync the DIRECTORY so the rename itself is durable (§11.4.205(6)).
    with contextlib.suppress(OSError):
        dfd = os.open(directory, os.O_RDONLY)
        try:
            os.fsync(dfd)
        finally:
            os.close(dfd)


def backup(path: str, text: str) -> str:
    """Back the file up once per distinct content (0600 from birth)."""
    stamp = datetime.datetime.now(datetime.UTC).strftime("%Y%m%dT%H%M%SZ")
    base = f"{path}.helix-hooks.bak.{stamp}"
    payload = text.encode("utf-8")
    for cand in pathlib.Path(os.path.dirname(os.path.abspath(path))).glob(
        os.path.basename(path) + ".helix-hooks.bak.*"
    ):
        try:
            if cand.read_bytes() == payload:
                return str(cand)  # an identical backup already exists
        except OSError:
            continue
    # A second change inside the SAME second must not collide: the stamp names
    # the attempt, and the O_EXCL open disambiguates it with a suffix counter.
    # (Measured defect: create-then-remove within one second failed EEXIST and
    # the rollback silently did not happen.)
    for n in range(1000):
        cand_name = base if n == 0 else f"{base}.{n}"
        try:
            fd = os.open(cand_name, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        except FileExistsError:
            continue
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(text)
            fh.flush()
            os.fsync(fh.fileno())
        return cand_name
    raise Refused("conflict", f"could not create a backup of {path} (1000 name collisions)")


def foreign(entries: list[Any] | None, marker: str) -> list[Any]:
    """Every entry that is NOT ours, in order (the set a write must preserve)."""
    return [e for e in (entries or []) if not is_ours(e, marker)]


def plan(
    doc: dict[str, Any],
    event: str,
    entry: dict[str, Any],
    marker: str,
    remove: bool,
    path: str,
) -> tuple[dict[str, Any], str, str]:
    """Return (new_doc, action, detail) WITHOUT touching disk."""
    entries = event_list(hooks_map(doc, path), event, path)
    ours = [e for e in (entries or []) if is_ours(e, marker)]

    if remove:
        if not ours:
            return doc, "absent", f"no entry owned by {marker} in {path}"
        new = copy.deepcopy(doc)
        remaining = foreign(new["hooks"][event], marker)
        if remaining:
            new["hooks"][event] = remaining
        else:
            del new["hooks"][event]
            if not new["hooks"]:
                del new["hooks"]
        return new, "removed", f"removed {len(ours)} entry(ies) owned by {marker}"

    if ours:
        if len(ours) == 1 and ours[0] == entry:
            return doc, "unchanged", f"{path} already carries the requested entry"
        new = copy.deepcopy(doc)
        out: list[Any] = []
        replaced = False
        for item in new.setdefault("hooks", {}).setdefault(event, []):
            if is_ours(item, marker):
                if not replaced:
                    out.append(entry)
                    replaced = True
                continue  # a duplicate of ours collapses into the single refreshed entry
            out.append(item)
        new["hooks"][event] = out
        return (
            new,
            "updated",
            f"refreshed the {event} entry for {marker} (matcher {entry['matcher']})",
        )

    new = copy.deepcopy(doc)
    new.setdefault("hooks", {}).setdefault(event, []).append(entry)
    return (
        new,
        "created",
        f"added a {event} entry for {marker} (matcher {entry['matcher']})",
    )


def verify_after_write(
    path: str,
    before_foreign: list[Any],
    before_keys: list[str],
    marker: str,
    event: str,
    want: dict[str, Any],
    remove: bool,
) -> str:
    """Re-read the file and assert the REAL post-write condition (§11.4.200)."""
    try:
        doc = load_settings(path, read_text(path))
        entries = event_list(hooks_map(doc, path), event, path) or []
    except Refused as exc:
        return f"verify-after-write failed: {exc.detail}"
    after_foreign = foreign(entries, marker)
    if after_foreign != before_foreign:
        return (
            f"verify-after-write failed: a FOREIGN entry changed in {path} "
            f"({len(before_foreign)} before, {len(after_foreign)} after, or reordered)"
        )
    ours = [e for e in entries if is_ours(e, marker)]
    if remove:
        if ours:
            return f"verify-after-write failed: {path} still carries an entry for {marker}"
        return ""
    if len(ours) != 1:
        return (
            f"verify-after-write failed: {path} carries {len(ours)} entries for "
            f"{marker} (expected 1)"
        )
    if ours[0] != want:
        return f"verify-after-write failed: the {path} entry does not match the request"
    for key in before_keys:
        if key != "hooks" and key not in doc:
            return f"verify-after-write failed: top-level key {key!r} disappeared"
    return ""


def existing_mode(path: str) -> int:
    """The current mode of `path`, or 0600 when it cannot be read."""
    try:
        return os.stat(path).st_mode & 0o777
    except OSError:
        return 0o600


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(prog=PROG)
    ap.add_argument("--file", required=True)
    ap.add_argument("--event", default="PreToolUse")
    ap.add_argument("--matcher", default="*")
    ap.add_argument("--command", default="")
    ap.add_argument("--marker", required=True)
    ap.add_argument("--timeout", type=int, default=None)
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--remove", action="store_true")
    ap.add_argument("--json", action="store_true")
    try:
        args = ap.parse_args(argv)
    except SystemExit:
        return 2  # argparse already printed usage; never a PASS

    as_json = args.json
    if not args.marker.strip():
        emit(
            "skip",
            "--marker must not be empty (without it, ownership would match every entry)",
            path=args.file,
            event=args.event,
            _json=as_json,
        )
    if not args.remove and not args.command.strip():
        emit(
            "skip",
            "--command is required unless --remove is given",
            path=args.file,
            event=args.event,
            _json=as_json,
        )
    # FAIL CLOSED on a marker that is not in the command (§11.4.201 assert the
    # real condition). Ownership is read back from the command text, so a marker
    # the command does not contain would create an entry that the NEXT run does
    # not recognise — a silent duplicate on every run, which is the exact
    # "looks right, protects nothing" shape this tool exists to remove.
    if not args.remove and args.marker not in args.command:
        emit(
            "skip",
            f"--marker {args.marker!r} does not occur in --command; the entry could "
            "never be recognised as ours on a re-run (refusing rather than duplicating)",
            path=args.file,
            event=args.event,
            _json=as_json,
        )

    path = args.file
    exists = os.path.exists(path)
    if exists and not os.path.isfile(path):
        emit(
            "conflict",
            f"{path} exists and is not a regular file",
            path=path,
            event=args.event,
            _json=as_json,
        )
    if exists:
        path = os.path.realpath(path)  # a symlinked settings file: edit the target
    text = read_text(path) if os.path.exists(path) else ""
    had_nl = text.endswith("\n") if text else True

    try:
        doc = load_settings(path, text)
        entry = want_entry(args.matcher, args.command, args.timeout)
        new_doc, action, detail = plan(doc, args.event, entry, args.marker, args.remove, path)
    except Refused as exc:
        emit(exc.status, exc.detail, path=path, event=args.event, _json=as_json)

    if action == "unchanged":
        emit("unchanged", detail, path=path, event=args.event, _json=as_json)
    if action == "absent":
        emit("absent", detail, path=path, event=args.event, _json=as_json)
    if args.dry_run:
        emit(f"would-{action}", detail, path=path, event=args.event, _json=as_json)

    before_foreign = foreign(event_list(hooks_map(doc, path), args.event, path), args.marker)
    before_keys = list(doc.keys())
    indent = detect_indent(text)
    mode = existing_mode(path) if os.path.exists(path) else 0o600
    new_text = dump_settings(new_doc, indent, had_nl)
    try:
        if os.path.exists(path) and text != new_text:
            backup(path, text)
        write_atomic(path, new_text, mode)
    except Refused as exc:
        emit(exc.status, exc.detail, path=path, event=args.event, _json=as_json)
    except OSError as exc:
        emit(
            "conflict",
            f"could not write {path}: {exc}",
            path=path,
            event=args.event,
            _json=as_json,
        )

    problem = verify_after_write(
        path, before_foreign, before_keys, args.marker, args.event, entry, args.remove
    )
    if problem:
        emit("failed", problem, path=path, event=args.event, _json=as_json)
    emit(
        action,
        f"{detail} (verified by re-reading {path})",
        path=path,
        event=args.event,
        _json=as_json,
    )
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except KeyboardInterrupt:
        sys.exit(2)
