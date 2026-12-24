#!/usr/bin/env python3
"""cm_exported_doc_visually_validated_html_helper_test.py — tests of scripts/gates/lib/html_first_h1.py (g6 structural replacement).

What it proves
  1. ORACLE: for every row of cm_exported_doc_visually_validated_html_expect.tsv the helper's identity (ASCII-case-folded) equals the
     hand-written one, or exits 3 for NONE; the committed TSV equals the builder's emitted table (sha256 per row).
  2. DETERMINISM (§11.4.50): three runs over every row give identical bytes.
  3. CONTRACT: exit 3 / exit 2 (missing file, byte cap, tinyhtml5 floor), one clean line, the encoding evidence line on stderr.
  4. SECOND WALKER: html5lib (SAME LINEAGE as tinyhtml5: an independent walker only, DN-4) parsed with useChardet=False and the same
     utf-8 default agrees with the helper on every row; SKIPPED with a reason when html5lib is absent.
  5. MUTANTS: every in-process mutant of the helper source is KILLED by at least one row or behaviour check; the declared-equivalent ones
     must SURVIVE every check (an unproven equivalence is a FAIL).
Usage: python3 -I cm_exported_doc_visually_validated_html_helper_test.py [--no-html5lib]
Exit: 0 all pass, 1 a check failed, 2 the instrument could not run. Output: one `PASS|FAIL|SKIP <check>` line each, then a summary.
Side effects: none outside memory and one temp directory (removed). Dependencies: python3 >= 3.8, tinyhtml5 (html5lib optional).
"""
import hashlib
import importlib.util
import io
import os
import re
import subprocess
import sys
import tempfile
import shutil
import types

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.join(HERE, "lib")
HELPER = os.path.join(LIB, "html_first_h1.py")
BUILDER = os.path.join(LIB, "html_identity_fixtures.py")
TSV = os.path.join(HERE, "cm_exported_doc_visually_validated_html_expect.tsv")

results = []  # (status, name, detail)


def rec(status, name, detail=""):
    results.append((status, name, detail))
    print("%s %s%s" % (status, name, (" — " + detail) if detail else ""))


def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def fold(s):
    # host-limit: constant ASCII code point range for case folding, not a host limit
    return s.translate({c: c + 32 for c in range(65, 91)})


def load_source_module(src, name):
    mod = types.ModuleType(name)
    mod.__file__ = HELPER
    exec(compile(src, HELPER, "exec"), mod.__dict__)
    return mod


def read_rows():
    rows = []
    with open(TSV, encoding="utf-8") as f:
        for ln in f:
            ln = ln.rstrip("\n")
            if ln:
                rows.append(ln.split("\t"))
    return rows  # name, src, identity, verdict, sha, vis, why


def row_check(mod, tinyhtml5, name, ident, data):
    """-> None when the module agrees with the oracle row, else a reason. Exceptions are disagreements."""
    try:
        got = mod.identity(tinyhtml5, data)[0]
    except BaseException as e:  # RecursionError is a BaseException subclass? (it is an Exception) - keep both
        return "raised %s" % type(e).__name__
    if ident == "-":
        return None
    if ident == "NONE":
        return None if got is None else "found %r, expected NONE" % got[:40]
    if got is None:
        return "found NONE, expected %r" % ident
    # one clean line, ASCII-case-folded compare
    if "\n" in got or "\x00" in got:
        return "not one clean line: %r" % got[:40]
    return None if fold(got) == ident else "got %r, expected %r" % (fold(got)[:40], ident)


def all_rows_ok(mod, tinyhtml5, rows, data_by_name):
    bad = []
    for r in rows:
        why = row_check(mod, tinyhtml5, r[0], r[2], data_by_name[r[0]])
        if why:
            bad.append("%s: %s" % (r[0], why))
    return bad


def main(argv):
    use_h5l = "--no-html5lib" not in argv
    builder = load(BUILDER, "fixtures_builder")
    rows = read_rows()
    data_by_name = {r[0]: r[2] for r in builder.ROWS}
    # 0. the oracle file equals the builder
    emitted = "\n".join(builder.tsv_lines()) + "\n"
    if open(TSV, encoding="utf-8").read() != emitted:
        rec("FAIL", "oracle-tsv-equals-builder", "regenerate with html_identity_fixtures.py --tsv")
        return 2
    rec("PASS", "oracle-tsv-equals-builder", "%d rows" % len(rows))
    for r in rows:
        if hashlib.sha256(data_by_name[r[0]]).hexdigest() != r[4]:
            rec("FAIL", "fixture-sha256", r[0])
            return 2
    rec("PASS", "fixture-sha256", "every row's bytes match its recorded sha256")

    helper = load(HELPER, "helper_real")
    tinyhtml5, ver = helper.load_parser()
    rec("PASS", "helper-imports", "tinyhtml5 %s from %s" % (ver, getattr(tinyhtml5, "__file__", "?")))

    # 1. oracle rows, in-process
    bad = all_rows_ok(helper, tinyhtml5, rows, data_by_name)
    rec("PASS" if not bad else "FAIL", "oracle-rows-in-process", "%d rows" % len(rows) if not bad else "; ".join(bad[:6]))

    tmp = tempfile.mkdtemp(prefix="cmxdvv_helper_test.")
    try:
        files = {}
        for r in rows:
            p = os.path.join(tmp, r[0] + ".html")
            with open(p, "wb") as f:
                f.write(data_by_name[r[0]])
            files[r[0]] = p

        def run(path, extra_env=None, args=()):
            env = {"PATH": os.environ.get("PATH", ""), "LC_ALL": "C"}
            if extra_env:
                env.update(extra_env)
            return subprocess.run([sys.executable, "-I", HELPER, *args, path] if path else [sys.executable, "-I", HELPER, *args],
                                  # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
                                  capture_output=True, env=env, timeout=120)

        # 2. exit codes and determinism through the real process, three runs
        sub_bad = []
        outs = []
        for rep in range(3):
            cur = {}
            for r in rows:
                p = run(files[r[0]])
                cur[r[0]] = (p.returncode, p.stdout)
            outs.append(cur)
        if not (outs[0] == outs[1] == outs[2]):
            rec("FAIL", "determinism-3-runs", "outputs differ between runs")
        else:
            rec("PASS", "determinism-3-runs", "%d rows x 3 identical" % len(rows))
        for r in rows:
            rc, out = outs[0][r[0]]
            if r[2] == "NONE":
                if rc != 3 or out:
                    sub_bad.append("%s rc=%s" % (r[0], rc))
            elif rc != 0:
                sub_bad.append("%s rc=%s" % (r[0], rc))
            elif r[2] != "-" and fold(out.decode("utf-8").rstrip("\n")) != r[2]:
                sub_bad.append("%s differs" % r[0])
            elif out.count(b"\n") != 1:
                sub_bad.append("%s not one line" % r[0])
        rec("PASS" if not sub_bad else "FAIL", "process-exit-codes-and-one-line", "; ".join(sub_bad[:6]))

        # 3. contract
        p = run(os.path.join(tmp, "absent.html"))
        rec("PASS" if p.returncode == 2 and not p.stdout else "FAIL", "missing-file-is-exit-2", "rc=%s" % p.returncode)
        p = run(files["n_deep_div"], {"CMXDVV_HTML_MAX_BYTES": "1000"})
        rec("PASS" if p.returncode == 2 and b"byte cap" in p.stderr else "FAIL", "byte-cap-is-exit-2", "rc=%s" % p.returncode)
        # the DEFAULT byte cap (round-6 review F3): 8388608 bytes, no environment — one byte over is refused naming that value, a 3 MiB file
        # (above the largest tracked twin, Constitution.html 2.66 MB) is parsed
        cap_over = os.path.join(tmp, "cap_over.html")
        with open(cap_over, "wb") as f:
            f.write(b"<h1>Alpha</h1>" + b"y" * (8388609 - 14))
        p = run(cap_over, {})
        rec("PASS" if p.returncode == 2 and b"byte cap 8388608" in p.stderr else "FAIL", "default-byte-cap-is-8388608-over-is-exit-2", "rc=%s" % p.returncode)
        cap_mid = os.path.join(tmp, "cap_mid.html")
        with open(cap_mid, "wb") as f:
            # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
            f.write(b"<h1>Alpha</h1>" + b"y" * (3 * 1024 * 1024))
        p = run(cap_mid, {})
        rec("PASS" if p.returncode == 0 and p.stdout.strip().lower() == b"alpha" else "FAIL", "default-byte-cap-admits-3MiB", "rc=%s" % p.returncode)
        p = run(files["c_abrupt"], {"CMXDVV_TINYHTML5_MIN": "99.0.0"})
        rec("PASS" if p.returncode == 2 and b"floor" in p.stderr else "FAIL", "version-floor-is-exit-2", "rc=%s" % p.returncode)
        p = run(files["c_abrupt"], {"CMXDVV_HTML_MAX_BYTES": "abc"})
        rec("PASS" if p.returncode == 2 else "FAIL", "bad-cap-value-is-exit-2", "rc=%s" % p.returncode)
        p = run(None, args=("--selfcheck",))
        rec("PASS" if p.returncode == 0 and b"selfcheck ok" in p.stdout else "FAIL", "selfcheck-ok", p.stdout.decode()[:60].strip())
        p = run(None, args=("--version",))
        rec("PASS" if p.returncode == 0 and p.stdout.startswith(b"tinyhtml5 ") and b"interpreter " in p.stdout else "FAIL", "version-line", p.stdout.decode()[:80].replace("\n", " | "))
        p = run(files["n_nonascii_nometa"])
        rec("PASS" if b"source=default" in p.stderr and b"encoding=utf-8" in p.stderr else "FAIL", "evidence-default-utf8", p.stderr.decode()[-80:].strip())
        p = run(files["n_meta1251"])
        rec("PASS" if b"source=meta" in p.stderr and b"windows-1251" in p.stderr else "FAIL", "evidence-meta-1251", p.stderr.decode()[-90:].strip())
        p = run(files["n_bom_utf8"])
        rec("PASS" if b"source=bom" in p.stderr else "FAIL", "evidence-bom", p.stderr.decode()[-80:].strip())
        # selfcheck refuses a wrong parser (monkeypatched identity)
        saved = helper.identity
        helper.identity = lambda t, d: ("wrong", "utf-8", "default")
        try:
            helper.selfcheck(tinyhtml5)
            sc = "selfcheck accepted a wrong parser"
        except SystemExit as e:
            sc = "" if e.code == 2 else "exit %s" % e.code
        finally:
            helper.identity = saved
        rec("PASS" if not sc else "FAIL", "selfcheck-refuses-wrong-parser", sc)
        # an exception inside the parser is exit 2, never 3
        saved_pb = helper.parse_bytes
        def boom(t, d):
            raise ValueError("boom")
        helper.parse_bytes = boom
        sys.argv = ["x", files["c_abrupt"]]
        old_err = sys.stderr
        sys.stderr = io.StringIO()
        try:
            try:
                rc_boom = helper.main(sys.argv)
            except SystemExit as e:
                rc_boom = e.code
        finally:
            sys.stderr = old_err
            helper.parse_bytes = saved_pb
        rec("PASS" if rc_boom == 2 else "FAIL", "parser-exception-is-exit-2", "rc=%s" % rc_boom)

        # 4. second walker (same lineage)
        if use_h5l:
            try:
                import html5lib
            except ImportError:
                rec("SKIP", "html5lib-second-walker", "html5lib is not installed")
                html5lib = None
            if html5lib is not None:
                def h5l_identity(data):
                    root = html5lib.parse(data, treebuilder="etree", namespaceHTMLElements=False, useChardet=False, default_encoding="utf-8")
                    # independent walker: recursive over a local copy of the rules, prune template, skip title class
                    sys.setrecursionlimit(20000)  # restored after the loop below
                    def txt(e):
                        out = []
                        def rec_(x):
                            if isinstance(x.tag, str) and x.tag != "template":
                                if x.text:
                                    out.append(x.text)
                                for c in x:
                                    rec_(c)
                                    if c.tail:
                                        out.append(c.tail)
                        rec_(e)
                        return [w for w in re.split("[ \t\n\f\r]+", "".join(out)) if w]
                    def walk(x):
                        if not isinstance(x.tag, str) or x.tag == "template":
                            return None
                        cls = x.get("class")
                        toks = [] if cls is None else [t.lower() for t in cls.translate({ord(c): " " for c in "\t\n\f\r "}).split(" ") if t]
                        if x.tag == "h1" and "title" not in toks:
                            return x
                        for c in x:
                            r = walk(c)
                            if r is not None:
                                return r
                        return None
                    h = walk(root)
                    return None if h is None else " ".join(txt(h))
                dis = []
                _rl = sys.getrecursionlimit()
                for r in rows:
                    if r[2] == "-" or r[0] in ("n_deep_div", "n_deep_text"):
                        continue
                    got = h5l_identity(data_by_name[r[0]])
                    want = None if r[2] == "NONE" else r[2]
                    if (None if got is None else fold(got)) != want:
                        dis.append("%s: html5lib %r vs %r" % (r[0], got, want))
                sys.setrecursionlimit(_rl)
                rec("PASS" if not dis else "FAIL", "html5lib-second-walker", "same lineage, independent walker; %d disagreement(s)%s" % (len(dis), (": " + "; ".join(dis[:5])) if dis else ""))
    finally:
        shutil.rmtree(tmp, ignore_errors=True)

    # 5. mutants of the helper source, applied in-process
    src = open(HELPER, encoding="utf-8").read()
    recursive_text = (
        "def text_of(h1):\n"
        "    def rec(e):\n"
        "        out = []\n"
        "        if isinstance(e.tag, str) and e.tag != 'template':\n"
        "            if e.text: out.append(e.text)\n"
        "            for c in e:\n"
        "                out.append(rec(c))\n"
        "                if c.tail: out.append(c.tail)\n"
        "        return ''.join(out)\n"
        "    return rec(h1)\n\nGOLDEN = [")
    mutants = [
        ("M01-no-title-skip", [('if el.tag == "h1" and not is_title(el):', 'if el.tag == "h1":')], False),
        ("M02-last-h1-not-first", [('if el.tag == "h1" and not is_title(el):\n            return el', 'if el.tag == "h1" and not is_title(el):\n            found.append(el)'),
                                  ('    stack = [root]\n    while stack:\n        el = stack.pop()\n        if not isinstance(el.tag, str):\n            continue\n        if el.tag == "template":',
                                   '    found = []\n    stack = [root]\n    while stack:\n        el = stack.pop()\n        if not isinstance(el.tag, str):\n            continue\n        if el.tag == "template":'),
                                  ('        stack.extend(reversed(list(el)))\n    return None', '        stack.extend(reversed(list(el)))\n    return found[-1] if found else None')], False),
        ("M03-comment-text-included", [('if not isinstance(x.tag, str) or x.tag == "template":', 'if x.tag == "template":')], False),
        ("M04-class-not-lowercased", [('toks = [t.lower() for t in cls', 'toks = [t for t in cls')], False),
        ("M05-exit3-as-0", [('    if ident is None:\n        return 3', '    if ident is None:\n        return 0')], False),
        ("M06-exception-as-exit3", [('        fail("the parser raised %s: %s" % (type(e).__name__, e))', '        return 3')], False),
        ("M07-no-template-prune-search", [('        if el.tag == "template":\n            continue\n        if el.tag == "h1"', '        if el.tag == "h1"')], False),
        ("M08-no-template-prune-text", [('or x.tag == "template":\n            continue\n        kids', ':\n            continue\n        kids')], False),
        ("M09-comment-tail-dropped", [('            if c.tail:\n                stack.append(("t", c.tail))', '            if c.tail and isinstance(c.tag, str):\n                stack.append(("t", c.tail))')], False),
        ("M10-str-split-not-ascii-ws", [('cls.translate(ASCII_WS_TABLE).split(" ")', 'cls.split()')], False),
        ("M11-default-encoding-removed", [('parser.parse(data, default_encoding="utf-8")', 'parser.parse(data)')], False),
        ("M12-recursive-text-walk", [('GOLDEN = [', recursive_text)], False),
        ("M13-namespace-html-true", [('parser = HTMLParser(namespace_html_elements=False)', 'parser = HTMLParser(namespace_html_elements=True)')], False),
        ("M14-fixed-string-control", [('return collapse(text_of(el)), enc, source', 'return "fixed", enc, source')], False),
        ("M15-no-whitespace-collapse", [('return collapse(text_of(el)), enc, source', 'return text_of(el), enc, source')], False),
        ("M16-no-byte-cap", [('if len(data) > cap:', 'if False:')], False),
        ("M17-version-floor-ignored", [('if version_tuple(ver) < version_tuple(floor):', 'if False:')], False),
        ("M18-selfcheck-ignored", [('        if got != want:', '        if False:')], False),
        ("M20-default-cap-lowered", [('DEFAULT_MAX_BYTES = 8388608', 'DEFAULT_MAX_BYTES = 1048576')], False),
        ("M19-nbsp-is-separator-in-text", [('def collapse(s):\n    return " ".join(p for p in s.translate(ASCII_WS_TABLE).split(" ") if p)', 'def collapse(s):\n    return " ".join(s.split())')], True),
    ]
    # M19 is declared EQUIVALENT with reason: the gate normaliser folds U+00A0 to a space on both sides, so collapsing it in the helper
    # changes the line but never the verdict; the oracle compares the helper line, so it is NOT equivalent at this level — it must be
    # KILLED by n_ent_nbsp (the row pins the NBSP). The flag is therefore False below; kept here as documentation.
    mutants[-1] = (mutants[-1][0], mutants[-1][1], False)
    survivors = []
    for mname, edits, equivalent in mutants:
        msrc = src
        ok = True
        for old, new in edits:
            if msrc.count(old) != 1:
                rec("FAIL", "mutant-applies:" + mname, "old text occurs %d times (must be exactly once)" % msrc.count(old))
                ok = False
                break
            msrc = msrc.replace(old, new, 1)
        if not ok:
            continue
        print("mutant", mname, flush=True)
        mod = load_source_module(msrc, "mutant_" + mname.replace("-", "_"))
        killers = []
        try:
            mt, _ = mod.load_parser()
        except SystemExit:
            killers.append("load")
            mt = tinyhtml5
        bad = all_rows_ok(mod, mt, rows, data_by_name)
        killers.extend(b.split(":")[0] for b in bad[:4])
        # behaviour checks
        with tempfile.TemporaryDirectory(prefix="cmxdvv_mut.") as td:
            big = os.path.join(td, "big.html")
            with open(big, "wb") as f:
                f.write(b"<h1>x</h1>" + b"y" * 5000)
            ok_html = os.path.join(td, "ok.html")
            with open(ok_html, "wb") as f:
                f.write(b"<h1>Alpha</h1>")
            def call(fileargs, env):
                saved_env = dict(os.environ)
                os.environ.update(env)
                sys.stderr, old = io.StringIO(), sys.stderr
                try:
                    try:
                        return mod.main(["x"] + fileargs)
                    except SystemExit as e:
                        return e.code
                    except BaseException as e:
                        return "raised " + type(e).__name__
                finally:
                    sys.stderr = old
                    os.environ.clear(); os.environ.update(saved_env)
            noh1 = os.path.join(td, "noh1.html")
            with open(noh1, "wb") as f:
                f.write(b"<p>no heading</p>")
            if call([noh1], {}) != 3:
                killers.append("no-h1-exit3")
            if call([big], {"CMXDVV_HTML_MAX_BYTES": "1000"}) != 2:
                killers.append("byte-cap")
            mid_html = os.path.join(td, "mid.html")
            with open(mid_html, "wb") as f:
                # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
                f.write(b"<h1>x</h1>" + b"y" * (3 * 1024 * 1024))
            if call([mid_html], {}) != 0:
                killers.append("default-cap-3MiB")
            if call([ok_html], {"CMXDVV_TINYHTML5_MIN": "99.0.0"}) != 2:
                killers.append("version-floor")
            mod_pb = mod.parse_bytes
            def boom(t, d):
                raise ValueError("boom")
            mod.parse_bytes = boom
            if call([ok_html], {}) != 2:
                killers.append("parser-exception")
            mod.parse_bytes = mod_pb
            mod_id = mod.identity
            mod.identity = lambda t, d: ("wrong", "utf-8", "default")
            try:
                mod.selfcheck(mt)
                killers.append("selfcheck-wrong-parser")
            except SystemExit:
                pass
            finally:
                mod.identity = mod_id
        killed = bool(killers)
        # NOTE: the inverse of the above — a behaviour check that FAILS on the real module — would have shown up earlier as a real FAIL.
        if equivalent:
            rec("PASS" if not killed else "FAIL", "mutant-equivalent-survives:" + mname, "killed by %s" % killers[:3] if killed else "survived, as declared")
        else:
            rec("PASS" if killed else "FAIL", "mutant-killed:" + mname, ("killed by " + ", ".join(killers[:3])) if killed else "SURVIVED")
            if not killed:
                survivors.append(mname)

    n_fail = sum(1 for r in results if r[0] == "FAIL")
    n_skip = sum(1 for r in results if r[0] == "SKIP")
    print("html-helper-test: %d checks, %d FAIL, %d SKIP, mutants=%d survivors=%d" % (len(results), n_fail, n_skip, len(mutants), len(survivors)))
    return 1 if n_fail else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
