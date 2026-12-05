#!/usr/bin/env python3
"""scripts/agent_stack/apply_agent_stack_policy.py

Purpose : The APPLIER that brings an agent stack to the posture policy.tsv
          declares — the corrective half of verify_agent_stack_policy.py, using the
          same analyzer so the two can never disagree (§11.4.249). It fixes the
          three defect classes plus the dangling-grant class:
            fail_open   sets the declared SAFE value (false / ask / an explicit
                        trust list) — never a permissive one
            hook_required  adds the declared timeout to every hook that lacks one
            authority   folds the twin's servers into the primary, then MOVES the
                        twin aside (reversible — never deleted, §11.4.101)
            grant       reports dangling grants; prunes them only when the
                        operator explicitly asks (--prune-dangling-grants)
            repository scope  creates the project's .mcp.json authority when absent
Usage   : apply_agent_stack_policy.py [--home DIR] [--root DIR] [--project DIR]...
                                     [--policy FILE] [--apply] [--dry-run]
                                     [--trust-root DIR]... [--no-fold-twins]
                                     [--prune-dangling-grants] [--print-commands]
          DEFAULT IS --dry-run: nothing is written and every planned change is
          printed. --apply is the operator's explicit act.
Inputs  : policy.tsv, the platform config files, --trust-root values (the paths
          that may appear in a trust list; default: the --project roots).
Outputs : one line per planned/applied change + a SUMMARY line.
Exit    : 0 ok (including "nothing to do") · 1 refused (an unparseable target, or
          a change whose precondition is not met — nothing written for THAT file) ·
          2 cannot determine (no --home, policy error) · 4 usage. 2 and 4 are
          never a pass.
Side-effects: ONLY with --apply. Per changed file: a 0600 backup
          `<file>.agent-stack.bak.<UTC>` written first, then an atomic replace
          (temp file beside the real file + fsync + rename). A moved twin becomes
          `<file>.superseded.<UTC>` (recoverable with mv). A new file is 0600. An
          existing file keeps its mode. Re-applying is byte-identical, so a second
          --apply reports "unchanged" and writes nothing.
Deps    : python3 >= 3.8 (stdlib only).
Cross-refs: §11.4.252 (fail-closed) · §11.4.101 (reversible default) ·
          §11.4.10 (never prints a credential) · §11.4.106 (one authority) ·
          §11.4.232 (bounded hooks) · docs/guides/agent_stack_safe_defaults_guide.md
Classification: universal (§11.4.17).

── WHAT IT DELIBERATELY WILL NOT DO ─────────────────────────────────────────
* It never writes into a file it cannot parse (§11.4.252: fail closed, report,
  leave the file untouched).
* It never deletes a configuration file or a permission: a twin is MOVED and a
  grant is pruned only on an explicit flag, so every action is reversible.
* It never prints, copies or re-emits a credential value; it copies whole JSON
  objects, and a backup is created 0600 FROM BIRTH so a config holding a key
  cannot become world-readable through the umbrella (§11.4.10).
* It never guesses a trust list: --trust-root (or the project roots) is the only
  source, and an empty result trusts nothing rather than everything.
"""

import argparse
import datetime
import json
import os
import sys

SELF_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SELF_DIR)

import agent_stack_lib as L  # noqa: E402  (path set above on purpose)

REPO_ROOT = os.path.dirname(os.path.dirname(SELF_DIR))
KIND_FAIL_OPEN = L.KIND_FAIL_OPEN
KIND_HOOK_REQUIRED = L.KIND_HOOK_REQUIRED
KIND_AUTHORITY = L.KIND_AUTHORITY
KIND_GRANT = L.KIND_GRANT
KIND_PLUGIN_DIR = L.KIND_PLUGIN_DIR


def utc_stamp():
    return datetime.datetime.now(datetime.UTC).strftime("%Y%m%dT%H%M%SZ")


def read_bytes(path):
    with open(path, "rb") as fh:
        return fh.read()


def write_0600(path, payload):
    """Create `path` 0600 from birth (no umask window) and fsync it."""
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        os.write(fd, payload)
        os.fsync(fd)
    finally:
        os.close(fd)


def backup(path):
    """Copy `path` to a 0600 timestamped sibling, skipping an identical backup.

    Skipping an identical backup keeps a re-apply from piling up copies of a file
    that may hold an API key (§11.4.10).
    """
    payload = read_bytes(path)
    stamp = utc_stamp()
    for attempt in range(100):
        suffix = "" if attempt == 0 else f".{attempt}"
        candidate = f"{path}.agent-stack.bak.{stamp}{suffix}"
        if os.path.exists(candidate):
            try:
                if read_bytes(candidate) == payload:
                    return candidate
            except OSError:
                pass
            continue
        write_0600(candidate, payload)
        return candidate
    raise OSError(f"cannot allocate a backup name beside {path}")


def atomic_write(path, text):
    """Replace `path` atomically, preserving its mode (0600 when it is new)."""
    directory = os.path.dirname(path) or "."
    os.makedirs(directory, exist_ok=True)
    mode = 0o600
    if os.path.exists(path):
        mode = os.stat(path).st_mode & 0o777
    tmp = os.path.join(directory, f".{os.path.basename(path)}.agent-stack.{os.getpid()}.tmp")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, mode)
    try:
        os.write(fd, text.encode("utf-8"))
        os.fsync(fd)
    finally:
        os.close(fd)
    os.replace(tmp, path)


def dump(obj):
    return json.dumps(obj, indent=2, ensure_ascii=False) + "\n"


# ── one change plan per file ────────────────────────────────────────────────
class Change:
    """One planned edit. `apply` mutates the ALREADY-LOADED document in place."""

    __slots__ = ("path", "rule", "what", "fn")

    def __init__(self, path, rule, what, fn):
        self.path = path
        self.rule = rule
        self.what = what
        self.fn = fn


def _safe_value(row):
    """The JSON value policy.tsv's `safe` cell denotes for a fail_open row."""
    danger = row["danger"]
    if danger == L.DANGER_HOME_ROOT:
        return None  # filled in by the caller from --trust-root
    if danger in ("true", "false"):
        return row["safe"].lower() == "true"
    return row["safe"]


def plan_fail_open(row, path, doc, trust_roots):
    key = row["key"]
    if not L.has_dig(doc, key):
        return None
    value = _safe_value(row)
    if row["danger"] == L.DANGER_HOME_ROOT:
        narrowed = [r for r in trust_roots if not L.is_home_root(r, os.path.expanduser("~"))]
        if not narrowed:
            narrowed = []
        value = narrowed
    if L.dig(doc, key) == value:
        return None

    def apply_fn(d, key=key, value=value):
        L.set_dig(d, key, value)

    rendered = "<declared trust roots>" if row["danger"] == L.DANGER_HOME_ROOT else repr(value)
    return Change(path, L.rule_id(row), f"set {key} = {rendered}", apply_fn)


def plan_hook_timeouts(row, path, doc):
    hooks = L.dig(doc, "hooks")
    if not isinstance(hooks, dict):
        return None
    timeout = L._int_or(row["min_secs"], 5)  # noqa: SLF001 — one shared parse; see the lib
    missing = []
    for event, idx, _cmd, entry in L.walk_hook_commands(hooks):
        if not isinstance(entry, dict):
            continue
        current = entry.get(row["key"])
        if current is None or not isinstance(current, int) or isinstance(current, bool):
            missing.append((event, idx))
    if not missing:
        return None

    def apply_fn(d, timeout=timeout, key=row["key"]):
        for _event, _idx, _cmd, entry in L.walk_hook_commands(L.dig(d, "hooks")):
            if not isinstance(entry, dict):
                continue
            current = entry.get(key)
            if current is None or not isinstance(current, int) or isinstance(current, bool):
                entry[key] = timeout

    events = ", ".join(sorted({str(e) for e, _ in missing}))
    return Change(
        path,
        L.rule_id(row),
        f"add {row['key']} = {timeout} to {len(missing)} hook(s) ({events})",
        apply_fn,
    )


def _prune_grant_fn(key, doomed):
    """Build the pruner for ONE grant row, binding its values (no late binding)."""

    def apply_fn(d):
        grants = L.dig(d, key)
        if isinstance(grants, list):
            L.set_dig(d, key, [g for g in grants if g not in doomed])

    return apply_fn


def fold_twin(primary_doc, twin_doc, key, twin_path):
    """Carry every server the twin declares that the primary does not.

    Returns the list of server names folded. The primary's own server-map path is
    discovered (mcpServers / mcp / mcp.servers) so the fold never invents a schema.
    """
    primary_map_path = None
    for path in L._SERVER_MAP_PATHS:  # noqa: SLF001 — one shared table; see the lib
        if isinstance(L.dig(primary_doc, path), dict):
            primary_map_path = path
            break
    twin_map = None
    for path in L._SERVER_MAP_PATHS:  # noqa: SLF001
        candidate = L.dig(twin_doc, path)
        if isinstance(candidate, dict):
            twin_map = candidate
            break
    if isinstance(twin_map, dict):
        # opencode's TWIN schema nests the servers one level deeper
        # (`mcp.servers.<name>` where the primary uses `mcp.<name>`). Folding the
        # literal key "servers" would create a server nobody can call, so unwrap it.
        inner = twin_map.get("servers")
        if isinstance(inner, dict) and set(twin_map) == {"servers"}:
            twin_map = inner
    if primary_map_path is None or not twin_map:
        return []
    primary_map = L.dig(primary_doc, primary_map_path)
    if not isinstance(primary_map, dict):
        return []
    folded = []
    for name, spec in twin_map.items():
        if name not in primary_map:
            primary_map[name] = spec
            folded.append(name)
    return folded


# ── main ────────────────────────────────────────────────────────────────────
def main(argv):
    ap = argparse.ArgumentParser(add_help=True, description="apply the declared agent-stack posture")
    ap.add_argument("--home", default=os.environ.get("HOME", ""))
    ap.add_argument("--root", default=REPO_ROOT)
    ap.add_argument("--project", action="append", default=None)
    ap.add_argument("--policy", default="")
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--trust-root", action="append", default=None)
    ap.add_argument("--no-fold-twins", action="store_true")
    ap.add_argument("--prune-dangling-grants", action="store_true")
    ap.add_argument("--print-commands", action="store_true")
    args = ap.parse_args(argv)

    do_apply = args.apply and not args.dry_run
    if not args.home:
        print("apply_agent_stack_policy: no --home and $HOME is empty — refusing to guess", file=sys.stderr)
        return 2
    home = os.path.abspath(args.home)
    root = os.path.abspath(args.root)
    projects = args.project or [root]
    # The policy ships BESIDE this script (it is the mechanism's own DATA), so the
    # default is never resolved against the project being CHECKED: a consumer that
    # vendors the constitution would otherwise silently fall back to no policy.
    policy_file = args.policy or os.environ.get(L.POLICY_ENV) or os.path.join(SELF_DIR, "policy.tsv")
    trust_roots = args.trust_root or projects

    try:
        rows = L.load_policy(policy_file)
    except L.PolicyError as exc:
        print(f"apply_agent_stack_policy: POLICY ERROR: {exc}", file=sys.stderr)
        return 2

    findings, offenders = L.analyze(rows, home, root, projects)
    changes = []
    moves = []
    refused = []
    notes = []

    by_path = {}

    def doc_for(path):
        if path not in by_path:
            by_path[path] = L.load_config(path)
        return by_path[path]

    for row in rows:
        rid = L.rule_id(row)
        paths = (
            [os.path.join(p, row["file"][len(L.REPO_PREFIX):]) for p in projects]
            if row["file"].startswith(L.REPO_PREFIX)
            else [L.resolve(row["file"], home, root)]
        )
        if row.kind == KIND_FAIL_OPEN:
            for path in paths:
                lf = doc_for(path)
                if lf.state == "absent":
                    continue
                if lf.state != "ok":
                    refused.append((path, f"{lf.state}: {lf.detail}"))
                    continue
                change = plan_fail_open(row, path, lf.data, trust_roots)
                if change:
                    changes.append(change)
            continue

        if row.kind == KIND_HOOK_REQUIRED:
            for path in paths:
                lf = doc_for(path)
                if lf.state != "ok":
                    continue
                change = plan_hook_timeouts(row, path, lf.data)
                if change:
                    changes.append(change)
            continue

        if row.kind == KIND_AUTHORITY:
            twin_cell = row["danger"]
            for path in paths:
                lf = doc_for(path)
                if lf.state == "absent":
                    if row["file"].startswith(L.REPO_PREFIX):
                        changes.append(
                            Change(
                                path,
                                rid,
                                "create the project-scope MCP authority (an explicit empty map)",
                                lambda d, key=row["key"]: L.set_dig(d, key, {}),
                            )
                        )
                    continue
                if lf.state != "ok":
                    refused.append((path, f"{lf.state}: {lf.detail}"))
                    continue
                if twin_cell in ("", "-"):
                    continue
                twin_path = L.resolve(twin_cell, home, root)
                tl = doc_for(twin_path)
                if tl.state != "ok" or os.path.islink(twin_path):
                    continue
                if not L.has_dig(tl.data, row["key"]) or not L.has_dig(lf.data, row["key"]):
                    continue
                if args.no_fold_twins:
                    notes.append((twin_path, "twin left in place (--no-fold-twins): two files still declare the key"))
                    continue
                folded = fold_twin(lf.data, tl.data, row["key"], twin_path)
                changes.append(
                    Change(
                        path,
                        rid,
                        "carry the twin's entries across before it is retired"
                        + (f" ({', '.join(folded)})" if folded else " (nothing missing)"),
                        lambda d: None,
                    )
                )
                moves.append((twin_path, f"retire the duplicate authority {twin_path}"))
            continue

        if row.kind == KIND_GRANT:
            for path in paths:
                lf = doc_for(path)
                if lf.state != "ok":
                    continue
                if not args.prune_dangling_grants:
                    continue
                servers = set()
                for arow in rows:
                    if arow.kind != KIND_AUTHORITY:
                        continue
                    for apath in (
                        [os.path.join(p, arow["file"][len(L.REPO_PREFIX):]) for p in projects]
                        if arow["file"].startswith(L.REPO_PREFIX)
                        else [L.resolve(arow["file"], home, root)]
                    ):
                        servers |= L.declared_servers([doc_for(apath)])
                status, detail, offs = L.evaluate_grant(lf.data, row["key"], servers)
                if status != L.FAIL or not offs:
                    continue

                changes.append(
                    Change(path, rid, f"remove {len(offs)} dangling grant(s): {detail}", _prune_grant_fn(row["key"], set(offs)))
                )

    # ── plugin_dir: retire the declared duplicate (moved, never deleted) ────
    for row in rows:
        if row.kind != KIND_PLUGIN_DIR:
            continue
        retire = L.resolve(row["file"], home, root)
        keep = L.resolve(row["danger"], home, root)
        if not (os.path.isdir(retire) and os.path.isdir(keep)):
            continue
        moves.append((retire, f"retire the duplicate plugin implementation (the policy keeps {keep})"))

    # ── report ─────────────────────────────────────────────────────────────
    for path, reason in refused:
        print(f"REFUSED\t{path}\t{reason} — left untouched (§11.4.252: never write a file you cannot read)")
    for note_path, note in notes:
        print(f"NOTE\t{note_path}\t{note}")

    applied = 0
    by_file = {}
    for change in changes:
        by_file.setdefault(change.path, []).append(change)

    for path, file_changes in by_file.items():
        lf = doc_for(path)
        doc = lf.data if lf.state == "ok" else {}
        if lf.state == "ok":
            doc = json.loads(json.dumps(doc))  # work on a copy: never mutate the cache
        for change in file_changes:
            change.fn(doc)
        rendered = dump(doc)
        if lf.state == "ok":
            try:
                before = read_bytes(path).decode("utf-8")
            except (OSError, UnicodeDecodeError):
                before = None
            if before == rendered:
                continue
        for change in file_changes:
            print(f"{'APPLY' if do_apply else 'PLAN'}\t{change.rule}\t{path}\t{change.what}")
        if do_apply:
            if lf.state == "ok":
                bak = backup(path)
                print(f"BACKUP\t{bak}")
            atomic_write(path, rendered)
            applied += 1

    for twin_path, what in moves:
        if do_apply:
            target = f"{twin_path}.superseded.{utc_stamp()}"
            os.replace(twin_path, target)
            print(f"MOVED\t{twin_path}\t-> {target} (recoverable: mv it back)")
        else:
            print(f"PLAN\tRETIRE\t{twin_path}\t{what} (it is MOVED, never deleted)")
        applied += 1

    if not changes and not moves:
        print("SUMMARY\tUNCHANGED\tnothing to do — the stack already matches the declared posture")
        return 0

    if do_apply:
        print(f"SUMMARY\tAPPLIED\t{applied} file(s)/move(s) changed")
    else:
        print(
            f"SUMMARY\tDRY-RUN\t{len(changes) + len(moves)} planned change(s); nothing written. "
            f"Re-run with --apply to write."
        )
    if args.print_commands:
        print("")
        print("Apply command (the operator's explicit act):")
        print(
            "  python3 scripts/agent_stack/apply_agent_stack_policy.py --apply --home \"$HOME\" --root ."
        )
        print("Re-verify afterwards:")
        print("  python3 scripts/agent_stack/verify_agent_stack_policy.py --home \"$HOME\" --root .")
    return 0 if not refused else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
