#!/usr/bin/env python3
"""scripts/context/install_context_hooks.py -- engine of install_context_hooks.sh (context-efficiency WP10).

Purpose : make the tracked project .claude/settings.json (context hooks, mode dual) arrive in a checkout without losing any
          local setting. --check reports the state, --prepare backs an untracked/modified file up verifiably and moves every
          key the tracked file does not hold into .claude/settings.local.json (ignored), --apply materialises or verifies the
          tracked file after the pull, --undo restores the original bytes from a backup.
Usage   : install_context_hooks.sh --check|--prepare|--apply|--undo [--root DIR] [--from REF] [--backup DIR]
Exit    : 0 done | 1 refused or not ready (named reason on stdout) | 2 usage or unreadable input, nothing changed.
Side-effects: only under <root>/.claude/ (settings.json, settings.local.json, backups/). Never reads or writes the user's HOME
          settings; refuses a root that is HOME or an ancestor of HOME. Python standard library only; no network.
"""
import hashlib, json, os, subprocess, sys, tempfile, time

def sha(b): return hashlib.sha256(b).hexdigest()
def out(s): print(s)
def die(rc, msg): print(msg, file=sys.stderr); print("refused: " + msg if rc == 1 else "error: " + msg); sys.exit(rc)

def git(root, *a):
    r = subprocess.run(["git", "-C", root] + list(a), capture_output=True, env={**os.environ, "GIT_OPTIONAL_LOCKS": "0"})
    return r.returncode, r.stdout

def atomic_write(path, data, mode):
    d = os.path.dirname(path); os.makedirs(d, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".ictx.", dir=d)
    try:
        with os.fdopen(fd, "wb") as f: f.write(data); f.flush(); os.fsync(f.fileno())
        os.chmod(tmp, mode); os.replace(tmp, path)
    except BaseException:
        try: os.unlink(tmp)
        except OSError: pass
        raise

def leaves(v, p=()):
    if isinstance(v, dict):
        for k, x in v.items(): yield from leaves(x, p + (k,))
    elif isinstance(v, list):
        for x in v: yield p + ("[]", json.dumps(x, sort_keys=True))
    else: yield p + (json.dumps(v),)

def remainder(loc, trk):
    """The part of loc that trk does not already hold (None when nothing)."""
    if isinstance(loc, dict) and isinstance(trk, dict):
        r = {}
        for k, v in loc.items():
            if k not in trk: r[k] = v
            else:
                x = remainder(v, trk[k])
                if x is not None: r[k] = x
        return r or None
    if isinstance(loc, list) and isinstance(trk, list):
        r = [e for e in loc if e not in trk]
        return r or None
    return None if loc == trk else loc

def union(a, b):
    """a with b added; None on a scalar conflict (a differs from b)."""
    if isinstance(a, dict) and isinstance(b, dict):
        r = dict(a)
        for k, v in b.items():
            if k in r:
                u = union(r[k], v)
                if u is _CONFLICT: return _CONFLICT
                r[k] = u
            else: r[k] = v
        return r
    if isinstance(a, list) and isinstance(b, list):
        return a + [e for e in b if e not in a]
    return a if a == b else _CONFLICT
_CONFLICT = object()

def scalar_overrides(rem, trk, p=""):
    if isinstance(rem, dict) and isinstance(trk, dict):
        for k, v in rem.items():
            if k in trk: yield from scalar_overrides(v, trk[k], p + "." + k if p else k)
    elif not isinstance(rem, (dict, list)) and not isinstance(trk, (dict, list)): yield p

def main(argv):
    mode = None; root = None; ref = None; backup = None
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in ("--check", "--prepare", "--apply", "--undo"):
            if mode: die(2, "one of --check --prepare --apply --undo only")
            mode = a[2:]
        elif a in ("--root", "--from", "--backup"):
            if i + 1 >= len(argv): die(2, a + " needs a value")
            v = argv[i + 1]; i += 1
            if a == "--root": root = v
            elif a == "--from": ref = v
            else: backup = v
        else: die(2, "unknown argument '%s'" % a)
        i += 1
    if not mode: die(2, "usage: install_context_hooks.sh --check|--prepare|--apply|--undo [--root DIR] [--from REF] [--backup DIR]")
    root = os.path.realpath(root or os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", ".."))
    home = os.path.realpath(os.environ.get("HOME", "/nonexistent-home"))
    if root == "/" or root == home or home.startswith(root + os.sep):
        die(2, "root %s is HOME or an ancestor of it" % root)
    rc, top = git(root, "rev-parse", "--show-toplevel")
    if rc != 0 or os.path.realpath(top.decode().strip()) != root: die(2, "root %s is not the top of a git work tree" % root)
    cdir = os.path.join(root, ".claude")
    if os.path.islink(cdir): die(1, ".claude is a symbolic link")
    S = os.path.join(cdir, "settings.json"); L = os.path.join(cdir, "settings.local.json")
    if os.path.islink(S) or os.path.islink(L): die(1, "a settings file is a symbolic link")
    if mode == "undo": return undo(root, cdir, S, L, backup)
    # tracked text at REF
    refs = [ref] if ref else ["@{upstream}", "HEAD"]
    trk = None
    for r in refs:
        rc, data = git(root, "show", r + ":.claude/settings.json")
        if rc == 0: trk = data; ref_used = r; break
    if trk is None: die(2, ".claude/settings.json is not tracked at %s" % " or ".join(refs))
    try: trk_doc = json.loads(trk)
    except ValueError: die(2, "tracked settings.json at %s is not valid JSON" % ref_used)
    rc, _ = git(root, "ls-files", "--error-unmatch", ".claude/settings.json")
    in_head_index = rc == 0
    cur = open(S, "rb").read() if os.path.isfile(S) else None
    if mode == "check":
        if cur is None: out("state=absent"); out("next: --apply after the pull, or --prepare first when a local file exists"); return 1
        if cur == trk: out("state=ok"); return 0
        out("state=" + ("modified" if in_head_index else "conflict")); out("next: --prepare (backs up, moves unknown keys to settings.local.json)"); return 1
    if mode == "apply":
        if cur is None:
            atomic_write(S, trk, 0o644); out("applied: materialised the tracked file from %s" % ref_used)
        elif cur != trk:
            out("refused: .claude/settings.json differs from the tracked file; run --prepare first"); return 1
        else: out("ok: tracked file present, bytes equal %s" % ref_used)
        gate = os.path.join(root, "scripts", "gates", "cm_context_hooks_registered.sh")
        if os.path.isfile(gate):
            r = subprocess.run(["bash", gate, root], capture_output=True, text=True)
            out(r.stdout.strip().splitlines()[-1] if r.stdout.strip() else "gate: no output")
            if r.returncode != 0: out("refused: gate cm_context_hooks_registered rc=%d" % r.returncode); return 1
        else: out("note: gate cm_context_hooks_registered.sh is not in this tree; registration not checked")
        out("note: the mode comes from env HELIX_CONSTITUTION_MODE in the tracked file; a live session must show a HELIX-CTX DUAL line")
        return 0
    # prepare
    if cur is None: out("state=absent: nothing to prepare"); return 0
    try: cur_doc = json.loads(cur)
    except ValueError: out("refused: .claude/settings.json is not valid JSON; nothing changed (fix or move it by hand)"); return 1
    if not isinstance(cur_doc, dict): out("refused: .claude/settings.json is not a JSON object"); return 1
    loc_b = open(L, "rb").read() if os.path.isfile(L) else None
    loc_doc = {}
    if loc_b is not None:
        try: loc_doc = json.loads(loc_b)
        except ValueError: out("refused: .claude/settings.local.json is not valid JSON; nothing changed"); return 1
        if not isinstance(loc_doc, dict): out("refused: .claude/settings.local.json is not a JSON object"); return 1
    rem = remainder(cur_doc, trk_doc)
    new_loc = loc_doc
    if rem is not None:
        new_loc = union(loc_doc, rem)
        if new_loc is _CONFLICT: out("refused: a key differs between settings.json and the existing settings.local.json; resolve by hand, nothing changed"); return 1
    # leaf coverage proof before anything is touched
    have = set(leaves(trk_doc)) | set(leaves(new_loc))
    lost = [l for l in set(leaves(cur_doc)) - have] + [l for l in set(leaves(loc_doc)) - set(leaves(new_loc))]
    if lost: out("refused: a key would be lost (%s); nothing changed" % "/".join(lost[0][:3])); return 1
    bdir = os.path.join(cdir, "backups", "ctx-wp10-%s-%d" % (time.strftime("%Y%m%dT%H%M%SZ", time.gmtime()), os.getpid()))
    os.makedirs(bdir, mode=0o700)
    atomic_write(os.path.join(bdir, "settings.json"), cur, 0o600)
    man = ["%s  settings.json" % sha(cur)]
    if loc_b is not None:
        atomic_write(os.path.join(bdir, "settings.local.json"), loc_b, 0o600); man.append("%s  settings.local.json" % sha(loc_b))
    atomic_write(os.path.join(bdir, "manifest.sha256"), ("\n".join(man) + "\n").encode(), 0o600)
    for line in man:
        h, n = line.split("  ")
        if sha(open(os.path.join(bdir, n), "rb").read()) != h: out("refused: backup did not verify; nothing changed"); return 1
    new_loc_b = None
    if rem is not None:
        new_loc_b = (json.dumps(new_loc, indent=2) + "\n").encode()
        atomic_write(L, new_loc_b, 0o600)
        if sha(open(L, "rb").read()) != sha(new_loc_b): out("refused: settings.local.json write did not verify"); return 1
    meta = {"orig_sha256": sha(cur), "had_local": loc_b is not None, "local_after_sha256": sha(new_loc_b) if new_loc_b is not None else (sha(loc_b) if loc_b is not None else None),
            "tracked_ref": ref_used, "was_tracked_in_index": in_head_index}
    atomic_write(os.path.join(bdir, "meta.json"), (json.dumps(meta, indent=2) + "\n").encode(), 0o600)
    if in_head_index: atomic_write(S, trk, 0o644)
    else: os.unlink(S)
    out("backup=" + bdir)
    out("moved=%d top-level keys to .claude/settings.local.json" % (len(rem) if isinstance(rem, dict) else 0))
    for p in scalar_overrides(rem, trk_doc): out("warning: settings.local.json overrides the tracked value of " + p)
    out("undo: bash scripts/context/install_context_hooks.sh --undo --backup " + bdir)
    return 0

def undo(root, cdir, S, L, backup):
    if not backup:
        bs = os.path.join(cdir, "backups")
        c = sorted(d for d in os.listdir(bs)) if os.path.isdir(bs) else []
        if not c: die(2, "no backup found under %s" % bs)
        backup = os.path.join(bs, c[-1])
    backup = os.path.realpath(backup)
    if not os.path.isdir(backup): die(2, "backup %s is not a directory" % backup)
    try:
        man = [l.split("  ") for l in open(os.path.join(backup, "manifest.sha256")).read().splitlines() if l]
        meta = json.load(open(os.path.join(backup, "meta.json")))
        for h, n in man:
            if sha(open(os.path.join(backup, n), "rb").read()) != h: raise ValueError(n)
    except (OSError, ValueError, KeyError): out("refused: backup does not verify (%s)" % backup); return 1
    cur_l = open(L, "rb").read() if os.path.isfile(L) else None
    want = meta.get("local_after_sha256")
    if (sha(cur_l) if cur_l is not None else None) != want:
        out("refused: settings.local.json changed after prepare; not overwriting (compare with %s)" % backup); return 1
    orig = open(os.path.join(backup, "settings.json"), "rb").read()
    atomic_write(S, orig, 0o600 if not meta.get("was_tracked_in_index") else 0o644)
    if meta.get("had_local"): atomic_write(L, open(os.path.join(backup, "settings.local.json"), "rb").read(), 0o600)
    elif cur_l is not None: os.unlink(L)
    if sha(open(S, "rb").read()) != meta["orig_sha256"]: out("refused: restored file does not match the backup hash"); return 1
    out("restored settings.json sha256=" + meta["orig_sha256"])
    out("restored settings.local.json: " + ("original bytes" if meta.get("had_local") else "removed (did not exist before prepare)"))
    return 0

if __name__ == "__main__":
    try: sys.exit(main(sys.argv[1:]))
    except SystemExit: raise
    except Exception as e:  # never a traceback read as success
        print("error: %s: %s" % (type(e).__name__, e)); sys.exit(2)
