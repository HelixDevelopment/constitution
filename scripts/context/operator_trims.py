#!/usr/bin/env python3
"""operator_trims.py — engine of scripts/context/operator_trims.sh (WP11, context-efficiency plan).

Purpose
    plan   measure, read-only, what each trim would remove from the operator's own files;
    apply  back up every touched file (verified), then write through a temp file and a rename;
    undo   restore a named backup, verifying every hash first;
    list   show the backups.

Targets (each opt-in on apply)
    --claude-md  the user-scope CLAUDE.md: the fenced anchor list under "## Anchor index" is replaced by a short pointer
                 to canon. Everything else in the file (the unconditional rules, the decision and CodeGraph sections) stays.
    --plugins    enabled -> false for plugins named with --disable-plugin, in the settings.json of the aliases named with
                 --alias (or --all-aliases). Plugin files are never edited. A plugin the project names is never disabled.
    --hooks      not possible: no setting reduces a hook text and plugin files are never edited; apply refuses.

Safety
    Never prints file content or setting values. Plan never writes. Apply refuses on any doubt before the first write.
    The real operator files are touched only when this tool is run against them by the operator; tests use fixture HOMEs.
    OPERATOR_TRIMS_FAULT is honoured only when OPERATOR_TRIMS_TESTING=1 (fault injection for the refusal-path tests).

Tokens: ceil(bytes / 4), an estimate; no Claude tokenizer is on the host.
Dependencies: python3 standard library only.
See also: docs/scripts/operator_trims.md, tests/context/test_operator_trims.sh
"""
import argparse
import hashlib
import json
import math
import os
import re
import signal
import stat
import sys
import time

POINTER_MARK = "<!-- ctx-wp11:anchor-pointer -->"
POINTER_LINES = [
    POINTER_MARK,
    "The per-anchor list is not inlined here (context trim, WP11). Anchors are `§11.4.N`; the canonical block of any",
    "anchor is one hop away: `grep -n '§11\\.4\\.<N> —' constitution/Constitution.md`, or the L1 index",
    "`constitution/progressive/index.md` in a checkout that carries it. Canon wins over any index.",
]
KNOWN_INTRO = [
    "",
    "One line per anchor, carrying the literal `11.4.N` token. Titles are",
    "abbreviated navigation labels, **not** the rule. Read the block in",
    "`constitution/Constitution.md` before relying on any of them.",
    "",
]
ANCHOR_LINE = re.compile(r"^11\.4\.\d+(\.[A-Za-z0-9]+)? \S")
MIN_ANCHOR_LINES = 20
ID_RE = re.compile(r"^[0-9]{8}T[0-9]{6}Z-[0-9a-f]{8}$")
TESTING = os.environ.get("OPERATOR_TRIMS_TESTING") == "1"
FAULT = os.environ.get("OPERATOR_TRIMS_FAULT", "") if TESTING else ""


class Refuse(Exception):
    pass


def est_tokens(n):
    return -(-n // 4)


def sha_bytes(b):
    return hashlib.sha256(b).hexdigest()


def read_bytes(p):
    with open(p, "rb") as f:
        return f.read()


def tilde(p, home):
    return "~" + p[len(home):] if home and (p == home or p.startswith(home + os.sep)) else p


def alias_of(cfg):
    b = os.path.basename(cfg)
    return "default" if b == ".claude" else (b[len(".claude-"):] if b.startswith(".claude-") else b)


# ------------------------------------------------------------------ discovery
def config_dirs(home):
    out = []
    try:
        names = sorted(os.listdir(home))
    except OSError:
        return out
    for n in names:
        if n == ".claude" or n.startswith(".claude-"):
            p = os.path.join(home, n)
            if os.path.isdir(p):
                out.append(p)
    return out


def group_by_real(cfgs, fname):
    """{realpath: [alias, ...]} for every cfg/fname that exists (a link to one file groups its aliases)."""
    g = {}
    for c in cfgs:
        p = os.path.join(c, fname)
        if os.path.isfile(p):
            g.setdefault(os.path.realpath(p), []).append(alias_of(c))
    return {k: sorted(v) for k, v in g.items()}


# ------------------------------------------------------------------ CLAUDE.md
def analyze_claude_md(data):
    """Return dict(status, new_bytes, reason). Never raises on content; refuses by status."""
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        return {"status": "unreadable", "reason": "not valid UTF-8", "new": None}
    if POINTER_MARK in text:
        return {"status": "already-trimmed", "reason": "pointer marker present", "new": data}
    lines = text.split("\n")
    heads = [i for i, l in enumerate(lines) if l == "## Anchor index"]
    if len(heads) != 1:
        return {"status": "not-applicable", "reason": "heading '## Anchor index' found %d times" % len(heads), "new": None}
    h = heads[0]
    fences = [i for i in range(h + 1, len(lines)) if lines[i] == "```"]
    if len(fences) < 2:
        return {"status": "doubt", "reason": "anchor list fence not found where expected", "new": None}
    o, c = fences[0], fences[1]
    if lines[h + 1:o] != KNOWN_INTRO:
        return {"status": "doubt", "reason": "text between the heading and the fence is not the known intro (it would be deleted)", "new": None}
    block = lines[o + 1:c]
    bad = [i for i, l in enumerate(block) if not ANCHOR_LINE.match(l)]
    if len(block) < MIN_ANCHOR_LINES or bad:
        return {"status": "doubt", "reason": "fenced block is not a pure anchor list (%d lines, %d odd, first odd line %d)"
                % (len(block), len(bad), (o + 2 + bad[0]) if bad else 0), "new": None}
    new_lines = lines[:h + 1] + [""] + POINTER_LINES + lines[c + 1:]
    return {"status": "trimmable", "reason": "", "new": "\n".join(new_lines).encode("utf-8"), "removed_lines": c - h}


def plan_claude_md(home):
    out = []
    for real, aliases in sorted(group_by_real(config_dirs(home), "CLAUDE.md").items()):
        try:
            data = read_bytes(real)
        except OSError as e:
            out.append({"path": tilde(real, home), "real": real, "status": "unreadable", "reason": e.strerror or "read error",
                        "aliases": aliases})
            continue
        r = analyze_claude_md(data)
        new = r["new"] if r["status"] == "trimmable" else data
        out.append({
            "path": tilde(real, home), "real": real, "aliases": aliases, "status": r["status"], "reason": r["reason"],
            "sha256_before": sha_bytes(data), "bytes_before": len(data), "bytes_after": len(new),
            "bytes_removed": len(data) - len(new), "est_tokens_before": est_tokens(len(data)),
            "est_tokens_after": est_tokens(len(new)), "est_tokens_saved": est_tokens(len(data)) - est_tokens(len(new)),
            "lines_removed": r.get("removed_lines", 0),
        })
    return out


# ------------------------------------------------------------------ settings.json / plugins / hooks
def _no_dups(pairs):
    d = {}
    for k, v in pairs:
        if k in d:
            raise ValueError("duplicate key")
        d[k] = v
    return d


def load_settings(real):
    data = read_bytes(real)
    obj = json.loads(data.decode("utf-8"), object_pairs_hook=_no_dups)
    if not isinstance(obj, dict):
        raise ValueError("not an object")
    return data, obj


def desc_bytes(path):
    try:
        with open(path, "rb") as f:
            head = f.read(4096).decode("utf-8", "replace")
    except OSError:
        return 0
    m = re.match(r"---\n(.*?)\n---", head, re.S)
    if not m:
        return 0
    fm = m.group(1)
    total = 0
    n = re.search(r"^name:\s*(.*)$", fm, re.M)
    if n:
        total += len(n.group(1).strip().encode())
    d = re.search(r"^description:\s*(.*?)(?=^\w[\w-]*:|\Z)", fm, re.S | re.M)
    if d:
        total += len(re.sub(r"\s+", " ", d.group(1)).strip().encode())
    return total


def plugin_surface(cfg, name):
    """Counts of the surface an enabled plugin adds, read from its installed files. Estimates, stated as such."""
    res = {"name": name, "found": False, "skills": 0, "agents": 0, "commands": 0, "mcp_servers": 0,
           "hook_commands": 0, "hook_command_bytes": 0, "listing_bytes_est": 0}
    root = None
    try:
        inst = json.load(open(os.path.join(cfg, "plugins", "installed_plugins.json")))
        for ent in inst.get("plugins", {}).get(name, []):
            p = ent.get("installPath")
            if p and os.path.isdir(p):
                root = p
                break
    except (OSError, ValueError, AttributeError):
        pass
    if not root:
        return res
    res["found"] = True
    lb = 0
    sk = os.path.join(root, "skills")
    if os.path.isdir(sk):
        for d in sorted(os.listdir(sk)):
            f = os.path.join(sk, d, "SKILL.md")
            if os.path.isfile(f):
                res["skills"] += 1
                lb += desc_bytes(f)
    for kind in ("agents", "commands"):
        d = os.path.join(root, kind)
        if os.path.isdir(d):
            for f in sorted(os.listdir(d)):
                if f.endswith(".md"):
                    res[kind] += 1
                    lb += desc_bytes(os.path.join(d, f))
    res["listing_bytes_est"] = lb
    for mf in (".mcp.json",):
        try:
            m = json.load(open(os.path.join(root, mf)))
            res["mcp_servers"] = len(m.get("mcpServers", m)) if isinstance(m, dict) else 0
        except (OSError, ValueError):
            pass
    try:
        hj = json.load(open(os.path.join(root, "hooks", "hooks.json")))
        for evs in (hj.get("hooks", {}) or {}).values():
            for g in evs:
                for h in g.get("hooks", []):
                    res["hook_commands"] += 1
                    res["hook_command_bytes"] += len(str(h.get("command", "")).encode())
    except (OSError, ValueError, AttributeError, TypeError):
        pass
    return res


def project_names_plugin(project_root, name):
    """True/False when text under <project>/.claude or its CLAUDE.md/AGENTS.md names the plugin (over-detects on
    purpose). None = cannot tell (root missing, a file unreadable or too large): the caller must treat it as kept."""
    if not project_root or not os.path.isdir(project_root):
        return None
    base = name.split("@")[0]
    norm = re.sub(r"[^A-Za-z0-9_-]", "_", base)  # a dotted name may be spelled with underscores in tool names (unconfirmed; over-detect)
    spell = {base, base.replace("-", "_"), norm, norm.replace("-", "_")}
    pats = [re.compile(r"(?<![\w-])" + re.escape(base) + r"@"), re.compile(r"(?<![\w-])" + re.escape(base) + r":[\w-]"),
            re.compile(r"plugin:" + re.escape(base) + r"(?![\w-])")]
    pats += [re.compile(r"mcp__plugin_" + re.escape(x) + r"_") for x in sorted(spell)]
    files = []
    c = os.path.join(project_root, ".claude")
    if os.path.lexists(c) and not os.path.isdir(c):
        return None  # a broken link or a plain file where the directory should be: cannot tell
    if os.path.isdir(c):
        failed = []
        seen = set()
        # follow linked directories (common under .claude) with a loop guard; any listing error means "cannot tell"
        for dp, dn, fn in os.walk(c, onerror=failed.append, followlinks=True):
            real = os.path.realpath(dp)
            if real in seen:
                dn[:] = []
                continue
            seen.add(real)
            for f in fn:
                files.append(os.path.join(dp, f))
        if failed:
            return None
    for f in ("CLAUDE.md", "AGENTS.md"):
        p = os.path.join(project_root, f)
        if os.path.isfile(p):
            files.append(p)
    for p in files:
        try:
            if not stat.S_ISREG(os.stat(p).st_mode):
                return None  # FIFO, socket or device: never opened (a read could hang); cannot tell
            if os.path.getsize(p) > 20_000_000:
                return None
            t = open(p, "rb").read().decode("utf-8", "replace")
        except OSError:
            return None
        if any(x.search(t) for x in pats):
            return True
    return False


def plan_settings(home, project_root):
    cfgs = config_dirs(home)
    groups = group_by_real(cfgs, "settings.json")
    cfg_of = {}
    for c in cfgs:
        p = os.path.join(c, "settings.json")
        if os.path.isfile(p):
            cfg_of.setdefault(os.path.realpath(p), c)
    files, surface, hooks_settings, hooks_plugins = [], {}, [], {}
    for real, aliases in sorted(groups.items()):
        ent = {"path": tilde(real, home), "real": real, "aliases": aliases}
        try:
            data, obj = load_settings(real)
        except (OSError, ValueError) as e:
            ent.update({"status": "unreadable", "reason": "parse/read error: %s" % type(e).__name__})
            files.append(ent)
            continue
        enabled = sorted(k for k, v in (obj.get("enabledPlugins") or {}).items() if v is True)
        ent.update({"status": "ok", "sha256_before": sha_bytes(data), "bytes": len(data), "enabled_plugins": enabled,
                    "keys_present": sorted(k for k in ("outputStyle", "hooks", "enabledPlugins") if k in obj)})
        files.append(ent)
        for ev, groups_ in (obj.get("hooks") or {}).items():
            for g in groups_ if isinstance(groups_, list) else []:
                for h in g.get("hooks", []) if isinstance(g, dict) else []:
                    hooks_settings.append({"command_bytes": len(str(h.get("command", "")).encode()), "alias_count": len(aliases)})
        for name in enabled:
            if name not in surface:
                surface[name] = plugin_surface(cfg_of[real], name)
                surface[name]["enabled_in"] = []
            surface[name]["enabled_in"] = sorted(set(surface[name]["enabled_in"]) | set(aliases))
    rows = []
    for name, s in sorted(surface.items()):
        s["named_by_project"] = project_names_plugin(project_root, name)
        s["usage_evidence"] = "UNCONFIRMED: use is not measured by this tool"
        rows.append(s)
    rows.sort(key=lambda r: (-r["listing_bytes_est"], r["name"]))
    return files, rows, hooks_settings


def plan(home, project_root):
    claude = plan_claude_md(home)
    sfiles, surface, hs = plan_settings(home, project_root)
    surf_total = sum(s["listing_bytes_est"] for s in surface)
    return {
        "schema": 1, "home": "~", "project_root": project_root or "",
        "token_basis": "ceil(bytes/4), estimate; no Claude tokenizer on this host",
        "claude_md": claude, "settings_files": sfiles,
        "plugins": {"surface": surface, "listing_bytes_total_est": surf_total,
                    "listing_est_tokens_total": est_tokens(surf_total),
                    "note": "listing_bytes_est counts name+description text of skills, agents and commands; MCP tool schemas are not measured"},
        "hooks": {"settings": hs, "reducible_by_setting": False,
                  "note": "no setting reduces a hook's output text and plugin files are never edited; hook output is not measured here"},
    }


def print_plan(p):
    w = print
    w("operator_trims plan (read-only). Tokens are estimates: bytes/4.")
    for c in p["claude_md"]:
        w("\n[claude-md] %s  aliases sharing it: %s" % (c["path"], ", ".join(c["aliases"])))
        w("  status: %s%s" % (c["status"], (" — " + c["reason"]) if c.get("reason") else ""))
        w("  apply this one with: apply --claude-md --file %s" % c["path"])
        if "bytes_before" in c:
            w("  bytes %d -> %d (remove %d, %d lines); est tokens %d -> %d (save %d per session)" % (
                c["bytes_before"], c["bytes_after"], c["bytes_removed"], c["lines_removed"], c["est_tokens_before"],
                c["est_tokens_after"], c["est_tokens_saved"]))
    w("\n[plugins] enabled plugin surface (usage evidence UNCONFIRMED for all)")
    for s in p["plugins"]["surface"]:
        w("  %-48s skills=%d agents=%d commands=%d mcp=%d hooks=%d listing~%dB in %d alias(es)%s" % (
            s["name"], s["skills"], s["agents"], s["commands"], s["mcp_servers"], s["hook_commands"], s["listing_bytes_est"],
            len(s["enabled_in"]), "  KEEP(named by project)" if s["named_by_project"] else ("  KEEP(project check impossible)" if s["named_by_project"] is None else "" if s["found"] else "  (files not found)")))
    w("  total listing text of all enabled plugins: ~%d B (~%d est tokens), once per session that enables them" % (
        p["plugins"]["listing_bytes_total_est"], p["plugins"]["listing_est_tokens_total"]))
    w("  settings files: %d, unreadable: %d" % (len(p["settings_files"]), sum(1 for f in p["settings_files"] if f["status"] != "ok")))
    w("\n[hooks] settings hooks: %d (command text bytes: %s)" % (len(p["hooks"]["settings"]), sum(h["command_bytes"] for h in p["hooks"]["settings"])))
    w("  " + p["hooks"]["note"])


# ------------------------------------------------------------------ writing
def fsync_dir(d):
    try:
        fd = os.open(d, os.O_RDONLY)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)
    except OSError:
        pass


def atomic_write(path, data, mode, *, fault_key=None, expect_before=None):
    """temp file in the same dir -> verify bytes -> (recheck target) -> chmod -> rename. Raises Refuse; the target is
    untouched on failure. expect_before: sha256 the target must still have just before the rename."""
    d = os.path.dirname(path)
    tmp = None
    try:
        tmp = os.path.join(d, ".trims-" + os.urandom(6).hex())  # name known before the file exists, so a signal cannot leak it
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        if FAULT == "oserror-mkstemp" and fault_key == "apply-second":
            raise OSError(28, "No space left on device")
        with os.fdopen(fd, "wb") as f:
            f.write(data if FAULT != "write-corrupt" or fault_key != "apply" else data + b"X")
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp, mode)
        if sha_bytes(read_bytes(tmp)) != sha_bytes(data) or stat.S_IMODE(os.stat(tmp).st_mode) != mode:
            raise Refuse("temp file did not verify (hash or mode); target untouched")
        if FAULT == "touch-in-atomic" and fault_key == "apply":
            with open(path, "ab") as f:
                f.write(b"\nedited inside the write window\n")
        if expect_before is not None and sha_bytes(read_bytes(path)) != expect_before:
            raise Refuse("target changed just before the rename; not overwritten")
        os.replace(tmp, path)
        tmp = None
        if FAULT == "interrupt-after-rename" and fault_key == "apply":
            raise KeyboardInterrupt()
        fsync_dir(d)
    except OSError as e:
        raise Refuse("write failed: %s" % (e.strerror or "error"))
    finally:
        if tmp and os.path.exists(tmp):
            os.unlink(tmp)
    if sha_bytes(read_bytes(path)) != sha_bytes(data):
        raise Refuse("target did not verify after rename")


def backup_root(home):
    return os.environ.get("HELIX_TRIMS_BACKUP_ROOT") or os.path.join(home, ".helix-operator-trims")


def write_private(path, data):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "wb") as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())
    os.chmod(path, 0o600)


def write_manifest(bdir, man):
    raw = json.dumps(man, sort_keys=True, indent=1).encode()
    mp = os.path.join(bdir, "manifest.json")
    sp = os.path.join(bdir, "manifest.sha256")
    for p, b in ((mp, raw), (sp, ("%s  manifest.json\n" % sha_bytes(raw)).encode())):
        tmp = p + ".new"
        write_private(tmp, b)
        os.replace(tmp, p)
    if sha_bytes(read_bytes(mp)) != sha_bytes(raw):
        raise Refuse("manifest did not verify")


def read_manifest(bdir):
    try:
        raw = read_bytes(os.path.join(bdir, "manifest.json"))
        want = read_bytes(os.path.join(bdir, "manifest.sha256")).decode().split()[0]
    except (OSError, IndexError):
        raise Refuse("manifest missing or unreadable")
    if sha_bytes(raw) != want:
        raise Refuse("manifest hash mismatch (tampered or damaged)")
    return json.loads(raw.decode())


# ------------------------------------------------------------------ apply
def settings_new_bytes(data, obj, names):
    text = data.decode("utf-8")
    new = text
    for n in names:
        pat = re.compile(r'("' + re.escape(n) + r'"\s*:\s*)true')
        if len(pat.findall(new)) != 1:
            raise Refuse("cannot edit '%s' unambiguously" % n)
        new = pat.sub(r"\1false", new)
    exp = json.loads(text, object_pairs_hook=_no_dups)
    for n in names:
        exp["enabledPlugins"][n] = False
    if json.loads(new, object_pairs_hook=_no_dups) != exp:
        raise Refuse("edited settings differ from the intended change")
    return new.encode("utf-8")


def build_changes(args, home, p):
    """Compute (changes, notes) or raise Refuse. A change = dict(kind, real, aliases, before bytes, after bytes, detail)."""
    changes = []
    if args.hooks:
        raise Refuse("--hooks is not possible: no setting reduces a hook text and plugin files are never edited")
    if not (args.claude_md or args.plugins):
        raise Refuse("no target selected (use --claude-md and/or --plugins)")
    if args.claude_md:
        if not p["claude_md"]:
            raise Refuse("no user-scope CLAUDE.md found")
        if not args.file:
            raise Refuse("--claude-md needs --file PATH naming ONE CLAUDE.md (plan lists them); one target at a time")
        want = os.path.realpath(args.file)
        sel_md = [c for c in p["claude_md"] if c["real"] == want]
        if not sel_md:
            raise Refuse("--file is not one of the CLAUDE.md files the plan lists")
        for c in sel_md:
            if c["status"] == "already-trimmed":
                continue
            if c["status"] != "trimmable":
                raise Refuse("CLAUDE.md %s: %s (%s)" % (c["path"], c["status"], c.get("reason", "")))
            data = read_bytes(c["real"])
            if sha_bytes(data) != c["sha256_before"]:
                raise Refuse("CLAUDE.md changed while planning")
            r = analyze_claude_md(data)
            if r["status"] != "trimmable":
                raise Refuse("CLAUDE.md no longer trimmable")
            changes.append({"kind": "claude-md", "real": c["real"], "aliases": c["aliases"], "before": data, "after": r["new"], "detail": []})
    if args.plugins:
        names = args.disable_plugin or []
        if not names:
            raise Refuse("--plugins needs at least one --disable-plugin NAME@MARKETPLACE")
        if not (args.alias or args.all_aliases):
            raise Refuse("--plugins needs --alias A (repeatable) or --all-aliases")
        surface = {s["name"]: s for s in p["plugins"]["surface"]}
        for n in names:
            if n not in surface:
                raise Refuse("plugin '%s' is not enabled in any readable settings file" % n)
            if surface[n]["named_by_project"] is None:
                raise Refuse("cannot tell whether the project names plugin '%s' (--project-root missing, or a file unreadable); not disabling" % n)
            if surface[n]["named_by_project"]:
                raise Refuse("plugin '%s' is named by the project; it is kept" % n)
        files = [f for f in p["settings_files"] if f["status"] == "ok"]
        bad = [f for f in p["settings_files"] if f["status"] != "ok"]
        want_alias = set(args.alias or [])
        bad_sel = [f for f in bad if args.all_aliases or want_alias & set(f["aliases"])]
        if bad_sel:
            raise Refuse("%d selected settings file(s) are unreadable (%s); fix them first, nothing changed"
                         % (len(bad_sel), ", ".join(sorted({a for f in bad_sel for a in f["aliases"]}))))
        want_alias = set(args.alias or [])
        sel = [f for f in files if args.all_aliases or want_alias & set(f["aliases"])]
        known = {a for f in files for a in f["aliases"]}
        if want_alias - known:
            raise Refuse("unknown alias: %s" % ", ".join(sorted(want_alias - known)))
        hit = set()
        for f in sel:
            data, obj = load_settings(f["real"])
            if sha_bytes(data) != f["sha256_before"]:
                raise Refuse("settings file changed while planning")
            todo = [n for n in names if (obj.get("enabledPlugins") or {}).get(n) is True]
            hit |= set(todo)
            if todo:
                changes.append({"kind": "settings", "real": f["real"], "aliases": f["aliases"], "before": data,
                                "after": settings_new_bytes(data, obj, todo), "detail": todo})
        miss = set(names) - hit
        if miss:
            raise Refuse("plugin(s) not enabled in the selected aliases: %s" % ", ".join(sorted(miss)))
    return changes


def check_expected(path, changes, home):
    try:
        ep = json.load(open(path))
    except (OSError, ValueError):
        raise Refuse("--expect-plan file unreadable")
    known = {}
    for c in ep.get("claude_md", []):
        known[c.get("real")] = c.get("sha256_before")
    for f in ep.get("settings_files", []):
        known[f.get("real")] = f.get("sha256_before")
    for ch in changes:
        if ch["real"] not in known:
            raise Refuse("%s is not in the proposal" % tilde(ch["real"], home))
        if known[ch["real"]] != sha_bytes(ch["before"]):
            raise Refuse("%s changed after the proposal was made" % tilde(ch["real"], home))


def do_apply(args, home):
    p = plan(home, args.project_root)
    changes = build_changes(args, home, p)
    if not changes:
        print("nothing to do (already trimmed or no change selected)")
        return 0
    if args.expect_plan:
        check_expected(args.expect_plan, changes, home)
    else:
        print("WARNING: no --expect-plan: this apply is bound only to a plan computed a moment ago, not to one you reviewed. "
              "Use 'plan --save FILE' and 'apply --expect-plan FILE'. Close running sessions first: they rewrite settings.", file=sys.stderr)
    for ch in changes:  # preflight: every target writable, mode known
        d = os.path.dirname(ch["real"])
        if not os.access(d, os.W_OK) or not os.access(ch["real"], os.W_OK):
            raise Refuse("%s is not writable; nothing changed" % tilde(ch["real"], home))
        ch["mode"] = stat.S_IMODE(os.stat(ch["real"]).st_mode)
    root = backup_root(home)
    if os.path.exists(root) and not os.path.isdir(root):
        raise Refuse("backup root is not a directory: %s" % tilde(root, home))
    if not os.path.isdir(root):
        os.makedirs(root, mode=0o700)
        os.chmod(root, 0o700)
    bid = time.strftime("%Y%m%dT%H%M%SZ", time.gmtime()) + "-" + os.urandom(4).hex()
    bdir = os.path.join(root, bid)
    os.mkdir(bdir, 0o700)
    os.chmod(bdir, 0o700)
    fdir = os.path.join(bdir, "files")
    os.mkdir(fdir, 0o700)
    os.chmod(fdir, 0o700)
    man = {"schema": 1, "id": bid, "tool": "operator_trims", "targets": []}
    for i, ch in enumerate(changes):
        bp = os.path.join(fdir, "%d.before" % i)
        ap = os.path.join(fdir, "%d.after" % i)
        write_private(bp, ch["before"] if FAULT != "backup-corrupt" else ch["before"] + b"X")
        write_private(ap, ch["after"])
        if read_bytes(bp) != ch["before"] or sha_bytes(read_bytes(bp)) != sha_bytes(ch["before"]):
            raise Refuse("backup of %s is not byte-identical; nothing changed (backup kept at %s)" % (tilde(ch["real"], home), bid))
        man["targets"].append({"n": i, "kind": ch["kind"], "path": ch["real"], "mode": "%o" % ch["mode"],
                               "sha256_before": sha_bytes(ch["before"]), "size_before": len(ch["before"]),
                               "sha256_after": sha_bytes(ch["after"]), "size_after": len(ch["after"]),
                               "aliases": ch["aliases"], "detail": ch["detail"]})
    write_manifest(bdir, man)  # written once, before any target is touched; never rewritten (undo must always work)
    print("backup: %s" % tilde(bdir, home))
    print("undo:   operator_trims.sh undo --backup %s" % bid)
    sys.stdout.flush()
    state = {i: "untouched" for i in range(len(changes))}
    old_handlers = {}

    termsigs = (signal.SIGTERM, signal.SIGHUP, signal.SIGINT)

    def _term(signum, frame):
        for s_ in termsigs:  # the first signal ends the writing: later ones (together with it) must not interrupt the rollback
            signal.signal(s_, signal.SIG_IGN)
        raise KeyboardInterrupt()
    for s in termsigs:
        old_handlers[s] = signal.signal(s, _term)
    failure = None
    try:
        for i, ch in enumerate(changes):
            if FAULT == "touch-before-write" and i == 0:
                with open(ch["real"], "ab") as f:
                    f.write(b"\nedited by someone else\n")
            if read_bytes(ch["real"]) != ch["before"]:
                raise Refuse("%s changed before it could be written" % tilde(ch["real"], home))
            if FAULT in ("write-fail-second", "rollback-fail", "signal-in-rollback") and i == 1:
                raise Refuse("injected write failure")
            if FAULT in ("rollback-fail-third", "stat-vanish-rollback") and i == 2:
                raise Refuse("injected write failure")
            if FAULT == "edit-first-then-fail-second" and i == 1:
                with open(changes[0]["real"], "ab") as f:
                    f.write(b"\nedited by someone else after our write\n")
                raise Refuse("injected write failure")
            if FAULT == "interrupt-second" and i == 1:
                raise KeyboardInterrupt()
            if FAULT == "sigterm-second" and i == 1:
                os.kill(os.getpid(), signal.SIGTERM)
            if FAULT == "sighup-second" and i == 1:
                os.kill(os.getpid(), signal.SIGHUP)
            if FAULT == "multisig-second" and i == 1:  # three termination signals pending at once, delivered together
                sset = {signal.SIGTERM, signal.SIGHUP, signal.SIGINT}
                signal.pthread_sigmask(signal.SIG_BLOCK, sset)
                for s_ in sorted(sset):
                    os.kill(os.getpid(), s_)
                signal.pthread_sigmask(signal.SIG_UNBLOCK, sset)
            state[i] = "write-started"
            atomic_write(ch["real"], ch["after"], ch["mode"], fault_key=("apply" if i == 0 else "apply-second"),
                         expect_before=sha_bytes(ch["before"]))
            state[i] = "written"
        for s in termsigs:  # all targets written: from here on no signal may leave a half-reported apply
            signal.signal(s, signal.SIG_IGN)
    except BaseException as e:  # Refuse, OSError, KeyboardInterrupt, SIGTERM, anything: roll back, never leave a partial apply
        failure = e
    if failure is not None:
        for s in termsigs:
            signal.signal(s, signal.SIG_IGN)
        if FAULT == "signal-in-rollback":
            os.kill(os.getpid(), signal.SIGHUP)  # must be ignored here
        for i, ch in enumerate(changes):
            if state[i] == "untouched":
                continue
            try:  # one target's trouble never stops the others
                if FAULT == "stat-vanish-rollback" and i == 0:
                    raise FileNotFoundError(2, "vanished")  # simulates a stat error inside the loop
                try:
                    cur = read_bytes(ch["real"])
                except OSError:
                    cur = None
                if cur is not None and sha_bytes(cur) == sha_bytes(ch["before"]) and stat.S_IMODE(os.stat(ch["real"]).st_mode) == ch["mode"]:
                    state[i] = "original (not changed)"
                    continue
                if cur is not None and sha_bytes(cur) != sha_bytes(ch["after"]) and sha_bytes(cur) != sha_bytes(ch["before"]):
                    state[i] = "left as is (changed by someone else; original is in backup %s)" % bid
                    continue
                if FAULT in ("rollback-fail", "rollback-fail-third"):
                    raise Refuse("injected rollback failure")
                atomic_write(ch["real"], ch["before"], ch["mode"])
                state[i] = "rolled back to original"
            except BaseException:
                state[i] = "STILL CHANGED - restore with: operator_trims.sh undo --backup %s" % bid
        for i, ch in enumerate(changes):
            print("target %-10s %s: %s" % (ch["kind"], tilde(ch["real"], home), state[i]))
        what = str(failure) if isinstance(failure, Refuse) else ("interrupted" if isinstance(failure, KeyboardInterrupt) else
                                                                  "unexpected %s" % type(failure).__name__)
        raise Refuse("%s; backup %s kept" % (what, bid))
    for t_ in man["targets"]:
        print("applied %-10s %s  bytes %d -> %d" % (t_["kind"], tilde(t_["path"], home), t_["size_before"], t_["size_after"]))
    mk = os.path.join(bdir, "applied")
    try:  # the marker is best effort: the targets ARE changed and undo works without it
        if FAULT == "marker-fail":
            raise OSError(28, "No space left on device")
        write_private(mk + ".new", ("applied %d target(s)\n" % len(changes)).encode())
        os.replace(mk + ".new", mk)
    except BaseException as e:
        print("WARNING: the targets above ARE changed, but the applied marker could not be written (%s); "
              "undo still works: operator_trims.sh undo --backup %s" % (type(e).__name__, bid))
    for s, h in old_handlers.items():
        signal.signal(s, h)
    return 0


# ------------------------------------------------------------------ undo / list
def first_diff_line(a, b):
    la, lb = a.split(b"\n"), b.split(b"\n")
    for i in range(max(len(la), len(lb))):
        if i >= len(la) or i >= len(lb) or la[i] != lb[i]:
            return i + 1
    return 0


def do_undo(args, home):
    bid = args.backup
    if not bid or not ID_RE.match(bid):
        raise Refuse("backup id must look like YYYYmmddTHHMMSSZ-xxxxxxxx")
    bdir = os.path.join(backup_root(home), bid)
    if not os.path.isdir(bdir):
        raise Refuse("no such backup: %s" % bid)
    man = read_manifest(bdir)
    plan_ = []
    for t in man["targets"]:
        bef = read_bytes(os.path.join(bdir, "files", "%d.before" % t["n"]))
        aft = read_bytes(os.path.join(bdir, "files", "%d.after" % t["n"]))
        if sha_bytes(bef) != t["sha256_before"] or sha_bytes(aft) != t["sha256_after"]:
            raise Refuse("backup file %d does not match its manifest hash (tampered or damaged); nothing restored" % t["n"])
        try:
            cur = read_bytes(t["path"])
        except OSError:
            raise Refuse("%s is unreadable; nothing restored" % tilde(t["path"], home))
        h = sha_bytes(cur)
        if h == t["sha256_before"]:
            plan_.append((t, bef, False))
        elif h == t["sha256_after"]:
            plan_.append((t, bef, True))
        else:
            raise Refuse("%s changed after apply (first difference at line %d of the applied version); nothing restored"
                         % (tilde(t["path"], home), first_diff_line(cur, aft)))
    done = 0
    for t, bef, need in plan_:
        if need:
            atomic_write(t["path"], bef, int(t["mode"], 8))
            done += 1
        elif stat.S_IMODE(os.stat(t["path"]).st_mode) != int(t["mode"], 8):
            os.chmod(t["path"], int(t["mode"], 8))
    for t, bef, _ in plan_:
        if sha_bytes(read_bytes(t["path"])) != t["sha256_before"] or stat.S_IMODE(os.stat(t["path"]).st_mode) != int(t["mode"], 8):
            raise Refuse("restored file %s did not verify" % tilde(t["path"], home))
    print("restored %d file(s); %d already original" % (done, len(plan_) - done))
    return 0


def do_list(args, home):
    root = backup_root(home)
    if not os.path.isdir(root):
        print("no backups")
        return 0
    for n in sorted(os.listdir(root)):
        if ID_RE.match(n):
            try:
                m = read_manifest(os.path.join(root, n))
                print("%s  targets=%d applied=%s" % (n, len(m["targets"]), os.path.exists(os.path.join(root, n, "applied"))))
            except (Refuse, ValueError):
                print("%s  UNREADABLE manifest" % n)
    return 0


# ------------------------------------------------------------------ main
def main(argv):
    ap = argparse.ArgumentParser(prog="operator_trims.sh")
    ap.add_argument("mode", choices=["plan", "apply", "undo", "list"])
    ap.add_argument("--home")
    ap.add_argument("--project-root")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--save")
    ap.add_argument("--claude-md", action="store_true")
    ap.add_argument("--plugins", action="store_true")
    ap.add_argument("--hooks", action="store_true")
    ap.add_argument("--alias", action="append")
    ap.add_argument("--all-aliases", action="store_true")
    ap.add_argument("--disable-plugin", action="append")
    ap.add_argument("--expect-plan")
    ap.add_argument("--file")
    ap.add_argument("--backup")
    try:
        args = ap.parse_args(argv)
    except SystemExit as e:
        return 2 if e.code else 0
    home = args.home or os.environ.get("HOME")
    if not home or not os.path.isdir(home):
        print("operator_trims: HOME is not set or not a directory", file=sys.stderr)
        return 2
    home = os.path.realpath(home)
    if args.project_root is None:
        args.project_root = os.getcwd()
    try:
        if args.mode == "plan":
            p = plan(home, args.project_root)
            if args.save:
                if os.path.exists(args.save):
                    raise Refuse("--save target exists; not overwriting")
                fd = os.open(args.save, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
                with os.fdopen(fd, "w") as f:
                    json.dump(p, f, sort_keys=True)
            if args.json:
                print(json.dumps(p, sort_keys=True, indent=1))
            else:
                print_plan(p)
            if not p["claude_md"] and not p["settings_files"]:
                print("operator_trims: nothing found under HOME to measure", file=sys.stderr)
                return 2
            return 0
        if args.mode == "apply":
            return do_apply(args, home)
        if args.mode == "undo":
            if not args.backup:
                print("operator_trims: undo needs --backup ID", file=sys.stderr)
                return 2
            return do_undo(args, home)
        return do_list(args, home)
    except Refuse as e:
        print("REFUSED: %s" % e, file=sys.stderr)
        return 1
    except Exception as e:  # never a traceback that reads as a refusal or a pass
        print("operator_trims: unexpected %s; nothing was concluded" % type(e).__name__, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
