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
import hashlib, json, os, pwd, stat, subprocess, sys, tempfile, time

def sha(b): return hashlib.sha256(b).hexdigest()
def out(s): print(s)
def die(rc, msg): print(msg, file=sys.stderr); print("refused: " + msg if rc == 1 else "error: " + msg); sys.exit(rc)

def git(root, *a):
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}      # no inherited GIT_DIR, GIT_INDEX_FILE, ...
    env["GIT_OPTIONAL_LOCKS"] = "0"
    r = subprocess.run(["git", "-C", root] + list(a), capture_output=True, env=env)
    return r.returncode, r.stdout

MODE_KEY = "HELIX_CONSTITUTION_MODE"

def homes():
    """Every home directory the installer must never use as a root: $HOME and the passwd entry (HOME may be unset)."""
    hs = set()
    h = os.environ.get("HOME")
    if h: hs.add(os.path.realpath(h))
    try: hs.add(os.path.realpath(pwd.getpwuid(os.getuid()).pw_dir))
    except (KeyError, OSError): pass
    return hs

def mode_conflict(doc, trk_doc):
    """The context mode a settings.local.json would set when it differs from the tracked file (local overrides project)."""
    env = doc.get("env") if isinstance(doc, dict) else None
    want = (trk_doc.get("env") or {}).get(MODE_KEY)
    if isinstance(env, dict) and MODE_KEY in env and env[MODE_KEY] != want: return env[MODE_KEY]
    return None

def local_state(L, trk_doc):
    """(kind, detail) for settings.local.json: ok | absent | invalid | mode (it overrides the registered context mode)."""
    if not os.path.isfile(L): return "absent", None
    try: ld = json.load(open(L))
    except (ValueError, OSError): return "invalid", None
    if not isinstance(ld, dict): return "invalid", None
    mc = mode_conflict(ld, trk_doc)
    return ("mode", mc) if mc is not None else ("ok", None)

CTX_CMD = "/scripts/context/context_hook.sh"

def strip_ctx(doc):
    """doc without OUR context hooks (single hooks whose command runs /scripts/context/context_hook.sh; the tracked file registers them); the operator's other hooks, in the same group or not, stay. Returns (doc, number of hooks dropped)."""
    n = 0
    hk = doc.get("hooks") if isinstance(doc, dict) else None
    if not isinstance(hk, dict): return doc, 0
    new = {}
    for ev, groups in hk.items():
        if not isinstance(groups, list): new[ev] = groups; continue
        keep = []
        for g in groups:
            if not (isinstance(g, dict) and isinstance(g.get("hooks"), list)): keep.append(g); continue
            hs = [h for h in g["hooks"] if not (isinstance(h, dict) and CTX_CMD in str(h.get("command", "")))]
            n += len(g["hooks"]) - len(hs)
            if len(hs) == len(g["hooks"]): keep.append(g)
            elif hs: keep.append(dict(g, hooks=hs))
        if keep: new[ev] = keep
    d = dict(doc)
    if new: d["hooks"] = new
    else: d.pop("hooks", None)
    return d, n

def file_mode(path):
    try: return stat.S_IMODE(os.stat(path).st_mode)
    except OSError: return None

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
    hs = homes()
    if not hs: die(2, "cannot determine the home directory (HOME unset and no passwd entry): refusing to run")
    if root == "/" or any(root == h or h.startswith(root + os.sep) for h in hs):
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
    orig_mode_s = file_mode(S); orig_mode_l = file_mode(L)
    if mode == "check":
        if cur is None: out("state=absent"); out("next: --apply after the pull, or --prepare first when a local file exists"); return 1
        lk, ld = local_state(L, trk_doc)
        if lk == "mode": out("state=mode-override: .claude/settings.local.json sets env %s=%r, overriding the registered context mode" % (MODE_KEY, ld)); out("next: remove that key from settings.local.json"); return 1
        if lk == "invalid": out("state=local-invalid: .claude/settings.local.json is not a valid JSON object, so the effective mode cannot be read"); out("next: fix or move that file"); return 1
        if cur == trk: out("state=ok"); return 0
        out("state=" + ("modified" if in_head_index else "conflict")); out("next: --prepare (backs up, moves unknown keys to settings.local.json)"); return 1
    if mode == "apply":
        if cur is None:
            atomic_write(S, trk, 0o644); out("applied: materialised the tracked file from %s" % ref_used)
        elif cur != trk:
            out("refused: .claude/settings.json differs from the tracked file; run --prepare first"); return 1
        else: out("ok: tracked file present, bytes equal %s" % ref_used)
        if os.path.isfile(L):
            lk, mc = local_state(L, trk_doc)
            if lk == "invalid":
                out("refused: .claude/settings.local.json is not a valid JSON object, so the effective context mode cannot be read; fix or move it."); return 1
            if lk == "mode":
                out("refused: .claude/settings.local.json sets env %s=%r, which overrides the tracked value; the effective context mode is not the registered one. Remove that key from settings.local.json." % (MODE_KEY, mc)); return 1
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
    cur_doc, dropped_ctx = strip_ctx(cur_doc)    # an operator-edited context hook is never copied to the local file (it would run twice); the backup keeps it
    head_doc = None
    if in_head_index:                        # a locally modified TRACKED file: what HEAD already holds is tracked content, not a local setting
        rc, hb = git(root, "show", "HEAD:.claude/settings.json")
        if rc == 0:
            try: head_doc = json.loads(hb)
            except ValueError: head_doc = None
        if head_doc is None: out("refused: cannot read the tracked .claude/settings.json at HEAD; nothing changed"); return 1
        if git(root, "diff", "--cached", "--quiet", "HEAD", "--", ".claude/settings.json")[0] != 0:
            out("refused: .claude/settings.json has a staged change; unstage it (git restore --staged) and run --prepare again, nothing changed"); return 1
    rem = remainder(cur_doc, head_doc) if head_doc is not None else cur_doc
    rem = remainder(rem, trk_doc) if rem is not None else None
    new_loc = loc_doc
    if rem is not None:
        new_loc = union(loc_doc, rem)
        if new_loc is _CONFLICT: out("refused: a key differs between settings.json and the existing settings.local.json; resolve by hand, nothing changed"); return 1
    mc = mode_conflict(new_loc, trk_doc)
    if mc is not None:
        out("refused: settings.local.json would set env %s=%r, overriding the registered context mode; remove that key from the old file or from settings.local.json first, nothing changed" % (MODE_KEY, mc)); return 1
    # leaf coverage proof before anything is touched
    have = set(leaves(trk_doc)) | set(leaves(new_loc)) | (set(leaves(head_doc)) if head_doc is not None else set())
    lost = [l for l in set(leaves(cur_doc)) - have] + [l for l in set(leaves(loc_doc)) - set(leaves(new_loc))]
    if lost: out("refused: a key would be lost (%s); nothing changed" % "/".join(lost[0][:3])); return 1
    bparent = os.path.join(cdir, "backups")
    if os.path.islink(bparent): out("refused: .claude/backups is a symbolic link; nothing changed"); return 1
    bdir = os.path.join(bparent, "ctx-wp10-%s-%d" % (time.strftime("%Y%m%dT%H%M%SZ", time.gmtime()), os.getpid()))
    os.makedirs(bdir, mode=0o700)
    if not os.path.realpath(bdir).startswith(os.path.realpath(cdir) + os.sep): out("refused: the backup directory resolves outside .claude/; nothing changed"); return 1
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
    after_b = hb if in_head_index else None
    meta = {"orig_sha256": sha(cur), "had_local": loc_b is not None, "local_after_sha256": sha(new_loc_b) if new_loc_b is not None else (sha(loc_b) if loc_b is not None else None),
            "tracked_ref": ref_used, "was_tracked_in_index": in_head_index, "tracked_sha256": sha(trk),
            "settings_after_sha256": sha(after_b) if after_b is not None else None,
            "orig_mode_settings": orig_mode_s, "orig_mode_local": orig_mode_l}
    atomic_write(os.path.join(bdir, "meta.json"), (json.dumps(meta, indent=2) + "\n").encode(), 0o600)
    if in_head_index:                        # back to the HEAD bytes: a clean tracked file, so the pull can update it
        atomic_write(S, after_b, 0o644)
        if git(root, "diff", "--quiet", "HEAD", "--", ".claude/settings.json")[0] != 0:
            atomic_write(S, cur, file_mode(S) or 0o644); out("refused: .claude/settings.json would still differ from HEAD (a pull would be refused); restored the original, nothing else changed"); return 1
    else: os.unlink(S)
    out("backup=" + bdir)
    out("moved=%d top-level keys to .claude/settings.local.json" % (len(rem) if isinstance(rem, dict) else 0))
    if dropped_ctx: out("warning: %d context hook(s) in the old file were not moved (the tracked file registers them; an edited timeout or command is kept only in the backup)" % dropped_ctx)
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
    # everything is verified BEFORE any live file is written
    try:
        man = {}
        for l in open(os.path.join(backup, "manifest.sha256")).read().splitlines():
            if not l: continue
            h, n = l.split("  ", 1)
            if n not in ("settings.json", "settings.local.json") or n in man: raise ValueError(n)
            man[n] = h
        meta = json.load(open(os.path.join(backup, "meta.json")))
        want_names = {"settings.json"} | ({"settings.local.json"} if meta.get("had_local") else set())
        if set(man) != want_names: raise ValueError("manifest names")
        if man["settings.json"] != meta["orig_sha256"]: raise ValueError("settings.json hash")
        data = {}
        for n, h in man.items():
            data[n] = open(os.path.join(backup, n), "rb").read()
            if sha(data[n]) != h: raise ValueError(n)
    except (OSError, ValueError, KeyError, TypeError, AttributeError): out("refused: backup does not verify (%s)" % backup); return 1
    cur_l = open(L, "rb").read() if os.path.isfile(L) else None
    want = meta.get("local_after_sha256")
    if (sha(cur_l) if cur_l is not None else None) != want:
        out("refused: settings.local.json changed after prepare; not overwriting (compare with %s)" % backup); return 1
    # settings.json must still be what prepare (or the pull after it) left; an edit made since is never overwritten silently
    cur_s = open(S, "rb").read() if os.path.isfile(S) else None
    ok_s = {meta.get("settings_after_sha256"), meta.get("tracked_sha256")}
    if (sha(cur_s) if cur_s is not None else None) not in ok_s | {meta["orig_sha256"]}:
        out("refused: .claude/settings.json changed after prepare; not overwriting (compare with %s)" % backup); return 1
    ms = meta.get("orig_mode_settings"); ml = meta.get("orig_mode_local")
    orig = data["settings.json"]
    atomic_write(S, orig, ms if isinstance(ms, int) else (0o644 if meta.get("was_tracked_in_index") else 0o600))
    if meta.get("had_local"): atomic_write(L, data["settings.local.json"], ml if isinstance(ml, int) else 0o600)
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
