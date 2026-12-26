#!/usr/bin/env python3
"""carrier_generate.py — generate the thin governance carriers and move between carrier forms (WP5b).

Purpose
    Context-efficiency plan (docs/superpowers/plans/2026-12-24-context-efficiency.md, WP5b, section 2.6).
    A governance carrier (CLAUDE.md, AGENTS.md, GEMINI.md, QWEN.md) has a declared form in
    config/carrier_forms.tsv:
      full   the root file IS the full text; carriers/full/<STEM>.full.md is a symbolic link to it
      core   generated thin root file: header + L0 core + L1 index; carriers/full/<STEM>.full.md is the
             real file holding the full text
      cards  as core, plus every L2 card (progressive/cards.json, verbatim)
    This tool derives the thin text as a pure function of progressive/core.md, progressive/index.md and
    progressive/cards.json (themselves generated from Constitution.md by build_layers.py), and moves a
    checkout between forms ATOMICALLY across the carriers. This pull request ships the tool only: no
    committed carrier is switched (the flip is WP9). Run it on a scratch clone to see the thin form.

Usage
    carrier_generate.py --form full|core|cards --carrier NAME|all  --write | --check | --emit DIR
                        [--root DIR] [--skip-layer-check]
      --check    exit 0 when the root files and config/carrier_forms.tsv already are in the target form
                 (for `full`: each root file equals its full text); 1 on drift; nothing is written
      --emit DIR print nothing, write the thin text of the target form to DIR/<NAME> (form core|cards only);
                 the checkout is not touched
      --write    switch the selected carriers to the target form and update carrier_forms.tsv, as one unit:
                 every new file is staged first, then renamed in; any failure restores every carrier and the
                 declaration to the bytes they had. `full` restores the root file from carriers/full.
    NAME is a carrier file name (CLAUDE.md, AGENTS.md, GEMINI.md, QWEN.md) or `all`.

Rules (§11.4.157 as amended by WP5a)
    - A move that takes a carrier away from `full`, or back to it, must cover all four carriers (--carrier all).
      A move between core and cards may be per carrier. A tree whose carriers are partly full is refused.
    - Unless --skip-layer-check, build_layers.py --check must pass first: a stale layer set would make a
      stale thin carrier.
    - The thin text holds no date, revision, session id or host path; running twice gives the same bytes.
    - Thin text size must fit config/context/layer_limits.json (core_form_limit_bytes / cards_form_limit_bytes).
    - After a write, scripts/gates/lib/carrier_body.sh --check must pass, else the whole write is undone.

Exit codes
    0 done / in the target form   1 --check drift, or a refused move (lockstep, size limit, post-check)
    2 an unreadable or inconsistent input, or a write that failed and was undone   64 usage

Env (test hook, never set in production): HELIX_CARRIER_GENERATE_FAIL_AFTER=N fails the write after N
    carriers were switched, to prove the rollback.
Side effects: --write rewrites the four root carriers, carriers/full/*.full.md and config/carrier_forms.tsv.
Deps: python3 standard library, bash (post-check), scripts/context/build_layers.py.
Classification: universal (§11.4.17).
"""
import os
import subprocess
import sys

CARRIERS = ["CLAUDE.md", "AGENTS.md", "GEMINI.md", "QWEN.md"]
FORMS = ("full", "core", "cards")


class Refused(Exception):
    """A precondition does not hold; nothing was changed (exit 1)."""


class Broken(Exception):
    """An unreadable or inconsistent input, or a failed write that was undone (exit 2)."""


def read_bytes(path):
    try:
        with open(path, "rb") as fh:
            return fh.read()
    except OSError as exc:
        raise Broken("cannot read %s: %s" % (path, exc))


def stem(name):
    return name[:-3]


def full_rel(name):
    return "carriers/full/%s.full.md" % stem(name)


def parse_forms(root):
    """Return (lines, {name: form}) of config/carrier_forms.tsv; every carrier needs exactly one row."""
    path = os.path.join(root, "config", "carrier_forms.tsv")
    text = read_bytes(path).decode("utf-8")
    lines = text.split("\n")
    forms = {}
    for ln in lines:
        if not ln or ln.startswith("#"):
            continue
        cols = ln.split("\t")
        if len(cols) != 3:
            raise Broken("%s: a row without 3 TAB columns: %r" % (path, ln))
        if cols[0] in forms:
            raise Broken("%s: duplicate row for %s" % (path, cols[0]))
        if cols[1] not in FORMS:
            raise Broken("%s: unknown form %r for %s" % (path, cols[1], cols[0]))
        if cols[2] != full_rel(cols[0]):
            raise Broken("%s: %s must declare %s, not %s" % (path, cols[0], full_rel(cols[0]), cols[2]))
        forms[cols[0]] = cols[1]
    missing = [c for c in CARRIERS if c not in forms]
    if missing:
        raise Broken("%s: no row for %s" % (path, ", ".join(missing)))
    extra = [c for c in forms if c not in CARRIERS]
    if extra:
        raise Broken("%s: row(s) for non-carrier %s" % (path, ", ".join(extra)))
    return lines, forms


def render_forms(lines, forms):
    out = []
    for ln in lines:
        if ln and not ln.startswith("#"):
            cols = ln.split("\t")
            ln = "\t".join([cols[0], forms[cols[0]], cols[2]])
        out.append(ln)
    return "\n".join(out).encode("utf-8")


def thin_text(root, name, form):
    """The thin carrier text: a pure function of the three generated layer files."""
    core = read_bytes(os.path.join(root, "progressive", "core.md")).decode("utf-8")
    index = read_bytes(os.path.join(root, "progressive", "index.md")).decode("utf-8")
    head = (
        "# Helix Constitution — Universal %s\n\n"
        "> Generated thin carrier (form: %s). Do not edit; regenerate with scripts/context/carrier_generate.py.\n"
        "> The full text of every anchor is at `%s`; canon is `Constitution.md`.\n\n"
    ) % (name, form, full_rel(name))
    body = head + core.rstrip("\n") + "\n\n" + index.rstrip("\n") + "\n"
    if form == "cards":
        cards = read_bytes(os.path.join(root, "progressive", "cards.json")).decode("utf-8")
        body += "\n## L2 cards\n\nOne card per anchor, verbatim from canon (progressive/cards.json).\n\n" \
                + cards.rstrip("\n") + "\n"
    return body.encode("utf-8")


def load_limits(root):
    import json
    return json.loads(read_bytes(os.path.join(root, "config", "context", "layer_limits.json")).decode("utf-8"))


def layer_check(root):
    script = os.path.join(root, "scripts", "context", "build_layers.py")
    r = subprocess.run([sys.executable, "-I", script, "--check",
                        "--source", os.path.join(root, "Constitution.md"),
                        "--out", os.path.join(root, "progressive"),
                        "--config", os.path.join(root, "config", "context")],
                       capture_output=True, text=True)
    if r.returncode != 0:
        raise Broken("build_layers.py --check failed (rc %d): %s" % (r.returncode, (r.stdout + r.stderr).strip()[-300:]))


def current_full_bytes(root, name, form):
    """The bytes of the full text of a carrier in its CURRENT form."""
    if form == "full":
        return read_bytes(os.path.join(root, name))
    return read_bytes(os.path.join(root, full_rel(name)))


def plan(root, forms, form, names):
    """For each selected carrier: the new root bytes and the new full-path action."""
    states = [forms[c] for c in CARRIERS]
    nfull = states.count("full")
    if 0 < nfull < 4:
        raise Refused("carriers are partly full (%s): refusing to move (§11.4.157 lockstep)"
                      % ", ".join("%s=%s" % (c, forms[c]) for c in CARRIERS))
    changes_fullness = any((forms[n] == "full") != (form == "full") for n in names)
    if changes_fullness and sorted(names) != sorted(CARRIERS):
        raise Refused("a move away from or back to `full` must cover all four carriers (--carrier all)")
    limits = load_limits(root)
    out = {}
    for n in names:
        full = current_full_bytes(root, n, forms[n])
        if form == "full":
            out[n] = {"root": full, "full": "link"}
        else:
            thin = thin_text(root, n, form)
            lim = limits["cards_form_limit_bytes"] if form == "cards" else limits["core_form_limit_bytes"]
            if len(thin) > lim:
                raise Refused("%s thin text %d B exceeds the %s limit %d B" % (n, len(thin), form, lim))
            out[n] = {"root": thin, "full": full}
    return out


def snapshot(root, name):
    """Everything needed to restore one carrier: root bytes + mode, and the full-path state."""
    rp = os.path.join(root, name)
    fp = os.path.join(root, full_rel(name))
    snap = {"root": read_bytes(rp), "root_mode": os.stat(rp).st_mode & 0o7777}
    if os.path.islink(fp):
        snap["full"] = ("link", os.readlink(fp))
    elif os.path.isfile(fp):
        snap["full"] = ("file", read_bytes(fp), os.stat(fp).st_mode & 0o7777)
    else:
        raise Broken("%s is neither a link nor a regular file" % fp)
    return snap


def put_file(path, data, mode):
    tmp = path + ".tmp-cg"
    with open(tmp, "wb") as fh:
        fh.write(data)
        fh.flush()
        os.fsync(fh.fileno())
    os.chmod(tmp, mode)
    os.replace(tmp, path)


def put_link(path, target):
    tmp = path + ".tmp-cg"
    if os.path.lexists(tmp):
        os.unlink(tmp)
    os.symlink(target, tmp)
    os.replace(tmp, path)


def restore(root, name, snap):
    put_file(os.path.join(root, name), snap["root"], snap["root_mode"])
    fp = os.path.join(root, full_rel(name))
    if snap["full"][0] == "link":
        put_link(fp, snap["full"][1])
    else:
        put_file(fp, snap["full"][1], snap["full"][2])


def apply_one(root, name, spec, snap):
    fp = os.path.join(root, full_rel(name))
    if spec["full"] == "link":
        # back to full: root keeps the full bytes, the full path becomes the link again
        put_file(os.path.join(root, name), spec["root"], snap["root_mode"])
        put_link(fp, "../../" + name)
    else:
        mode = snap["root_mode"]
        put_file(fp, spec["full"], mode)          # the full text becomes a real file (or is rewritten)
        put_file(os.path.join(root, name), spec["root"], mode)


def write(root, forms_lines, forms, form, names, spec):
    snaps = {n: snapshot(root, n) for n in names}
    cfg = os.path.join(root, "config", "carrier_forms.tsv")
    cfg_old = read_bytes(cfg)
    fail_after = int(os.environ.get("HELIX_CARRIER_GENERATE_FAIL_AFTER", "-1"))
    done = []
    try:
        for i, n in enumerate(names):
            if fail_after >= 0 and i >= fail_after:
                raise OSError("injected failure after %d carrier(s)" % i)
            apply_one(root, n, spec[n], snaps[n])
            done.append(n)
        new_forms = dict(forms)
        for n in names:
            new_forms[n] = form
        put_file(cfg, render_forms(forms_lines, new_forms), 0o644)
        post = subprocess.run(["bash", os.path.join(root, "scripts", "gates", "lib", "carrier_body.sh"),
                               "--check", root], capture_output=True, text=True)
        if post.returncode != 0:
            raise OSError("carrier_body --check failed after the write: " + post.stderr.strip()[-300:])
    except Exception as exc:  # undo everything, in reverse order, then report
        errs = []
        for n in reversed(done + ([names[len(done)]] if len(done) < len(names) else [])):
            try:
                restore(root, n, snaps[n])
            except Exception as e2:  # keep going: restore as much as possible
                errs.append("%s: %s" % (n, e2))
        try:
            put_file(cfg, cfg_old, 0o644)
        except Exception as e2:
            errs.append("carrier_forms.tsv: %s" % e2)
        msg = "write failed and was undone: %s" % exc
        if errs:
            msg += " (RESTORE ERRORS: %s)" % "; ".join(errs)
        raise Broken(msg)


def main(argv):
    form = carrier = mode = outdir = None
    root = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    skip_layer = False
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in ("-h", "--help"):
            print(__doc__)
            return 0
        if a in ("--form", "--carrier", "--root", "--emit"):
            if i + 1 >= len(argv):
                print("carrier_generate: %s needs a value" % a, file=sys.stderr)
                return 64
            v = argv[i + 1]
            i += 2
            if a == "--form":
                form = v
            elif a == "--carrier":
                carrier = v
            elif a == "--root":
                root = os.path.abspath(v)
            else:
                mode, outdir = "emit", v
            continue
        if a in ("--write", "--check"):
            mode = a[2:]
        elif a == "--skip-layer-check":
            skip_layer = True
        else:
            print("carrier_generate: unknown argument %r" % a, file=sys.stderr)
            return 64
        i += 1
    if form not in FORMS or carrier is None or mode is None:
        print("carrier_generate: need --form full|core|cards, --carrier NAME|all and --write|--check|--emit DIR",
              file=sys.stderr)
        return 64
    names = list(CARRIERS) if carrier == "all" else [carrier]
    if any(n not in CARRIERS for n in names):
        print("carrier_generate: unknown carrier %r" % carrier, file=sys.stderr)
        return 64
    if mode == "emit" and form == "full":
        print("carrier_generate: --emit needs form core or cards", file=sys.stderr)
        return 64
    try:
        lines, forms = parse_forms(root)
        if form != "full" and not skip_layer:
            layer_check(root)
        if mode == "emit":
            os.makedirs(outdir, exist_ok=True)
            for n in names:
                with open(os.path.join(outdir, n), "wb") as fh:
                    fh.write(thin_text(root, n, form))
            return 0
        spec = plan(root, forms, form, names)
        if mode == "check":
            bad = []
            for n in names:
                if forms[n] != form:
                    bad.append("%s is declared %s, not %s" % (n, forms[n], form))
                elif read_bytes(os.path.join(root, n)) != spec[n]["root"]:
                    bad.append("%s differs from the generated %s form" % (n, form))
            if bad:
                print("carrier_generate: DRIFT: " + "; ".join(bad))
                return 1
            print("carrier_generate: %s in form %s" % (",".join(names), form))
            return 0
        write(root, lines, forms, form, names, spec)
        print("carrier_generate: wrote form %s for %s" % (form, ",".join(names)))
        return 0
    except Refused as exc:
        print("carrier_generate: REFUSED: %s" % exc, file=sys.stderr)
        return 1
    except Broken as exc:
        print("carrier_generate: ERROR: %s" % exc, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
