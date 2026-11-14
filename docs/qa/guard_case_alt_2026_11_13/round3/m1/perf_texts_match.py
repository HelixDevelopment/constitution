#!/usr/bin/env python3
"""perf_texts_match.py - find every timed check of the bypass suite and prove perf_cpu.py measures its texts (M1).

Purpose : M1 (review round 2) named one wall-clock check; the fix must cover the CLASS. This script reads
          test_guard_bypasses.py with ast (it never runs it) and takes a census of every timed check: a
          group of module-level statements on one source line (or one module-level `for` loop) is TIMED
          when it reads a clock (`.time()`, `.monotonic()`, `.perf_counter()`), calls `cpu_of`, calls
          `timed_check`, or passes a `limit=` keyword. In each timed group it finds the guard calls
          (`run`, `cpu_of`, `timed_check`, `r2`, `r3`), evaluates their text argument in a namespace that
          holds only the suite's string constants (loops are unrolled; their string assignments are
          evaluated per iteration), and compares each text's sha256 with the texts perf_cpu.py measures.
          FAIL: a timed group with no guard call text, a text that cannot be evaluated, a text with no
          perf_cpu match. Control needles: the census must find the reviewer's line ("8000 chained
          functions"); a text with one character changed must not match.
Usage   : python3 -I perf_texts_match.py SUITE_FILE PERF_CPU_FILE
Exit    : 0 when every timed group yields texts and every text matches; 1 otherwise.
Safety  : nothing is executed but string-building expressions; destructive words are only strings.
Evidence: gate-logic class (§11.4.289(C)(2)).
"""
import ast
import hashlib
import importlib.util
import sys

CLOCKS = ("time", "monotonic", "perf_counter")
GUARD_CALLS = {"run": 2, "cpu_of": 0, "timed_check": 2, "r2": 2, "r3": 2}  # name -> index of the text argument
CONSTS = ("_mut", "_mut_rm", "_mut_rm_arg", "_PAD", "_PADC", "_LINES", "big", "big2", "body", "MK1", "_BIG",
          "_HIDDEN", "_NEAR")


def sha(t):
    return hashlib.sha256(t.encode()).hexdigest()


def walk(node):
    """ast.walk that does not enter function or class definitions (their bodies run only when called)."""
    todo = [node]
    while todo:
        n = todo.pop()
        yield n
        for c in ast.iter_child_nodes(n):
            if not isinstance(c, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef, ast.Lambda)):
                todo.append(c)


def clock_read(n):
    return isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute) and n.func.attr in CLOCKS


def name_of(call):
    return call.func.id if isinstance(call, ast.Call) and isinstance(call.func, ast.Name) else None


def timed_call(call, clocked):
    nm = name_of(call)
    if nm not in GUARD_CALLS:
        return False
    return (nm in ("cpu_of", "timed_check") or any(k.arg == "limit" for k in call.keywords)
            or (nm == "run" and clocked))


def main():
    suite, perf = sys.argv[1], sys.argv[2]
    src = open(suite, encoding="utf-8").read()
    tree = ast.parse(src)
    ns = {"RM": "r" + "m", "HM": "/ho" + "me", "RF": "-r" + "f", "SRV": "/s" + "rv"}
    ns["TAIL"] = '\nexport HOME="$W/' + 'ho' + 'me"\n' + ns["RM"] + ' ' + ns["RF"] + ' "$HOME"'
    ns["wtail"] = lambda g: 'W="$2"\n' + g + ns["TAIL"]

    def ev(expr):
        # eval of one expression node taken from the suite file named on the command line (this repository's own
        # test, not outside input): the timed texts are built by string expressions, and the namespace holds only
        # the suite's string constants, so an expression that does anything else raises and is reported
        return eval(compile(ast.Expression(expr), suite, "eval"), ns)

    groups = []  # (line, [statements]) in source order; a for loop is a group of its own
    for node in tree.body:
        if groups and not isinstance(node, (ast.For, ast.FunctionDef)) and groups[-1][0] == node.lineno \
                and not isinstance(groups[-1][1][0], ast.For):
            groups[-1][1].append(node)
        else:
            groups.append((node.lineno, [node]))
    spec = importlib.util.spec_from_file_location("perf_cpu", perf)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    perf_hashes = {sha(t[5] + "\0" + (t[6] or "") + "\0" + t[3]): t[0] for t in mod.texts()}
    bad = n_groups = n_texts = 0
    first_text = None
    reviewer_line = False
    for line, stmts in groups:
        if isinstance(stmts[0], (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
            continue  # a definition: its body is timed only where it is called
        for st in stmts:  # keep the namespace as it is at this point of the suite
            if isinstance(st, ast.Assign) and len(st.targets) == 1 and isinstance(st.targets[0], ast.Name) \
                    and st.targets[0].id in CONSTS:
                try:
                    ns[st.targets[0].id] = ev(st.value)
                except Exception:  # not a string constant here (the name is reused): leave it unset
                    ns.pop(st.targets[0].id, None)
        clocked = any(clock_read(n) for st in stmts for n in walk(st))
        calls = [n for st in stmts for n in walk(st) if isinstance(n, ast.Call)]
        timed = [c for c in calls if timed_call(c, clocked)]
        if not clocked and not timed:
            continue
        n_groups += 1
        seg = "\n".join(ast.get_source_segment(src, st) for st in stmts)
        reviewer_line |= "8000 chained functions" in seg
        texts = []
        try:
            if isinstance(stmts[0], ast.For):
                loop = stmts[0]
                tgt = [loop.target.id] if isinstance(loop.target, ast.Name) else [e.id for e in loop.target.elts]
                for item in ev(loop.iter):
                    vals = [item] if len(tgt) == 1 else list(item)
                    ns.update(zip(tgt, vals))
                    for st in loop.body:
                        if isinstance(st, ast.Assign) and isinstance(st.targets[0], ast.Name):
                            try:
                                ns[st.targets[0].id] = ev(st.value)
                            except Exception:
                                pass
                    for c in [n for st in loop.body for n in walk(st) if isinstance(n, ast.Call)]:
                        if timed_call(c, clocked):
                            texts.append((c, ev(c.args[GUARD_CALLS[name_of(c)]])))
            else:
                texts = [(c, ev(c.args[GUARD_CALLS[name_of(c)]])) for c in timed]
        except Exception as e:
            print("line %d\tCANNOT EVALUATE: %s" % (line, e))
            bad += 1
            continue
        if not texts:
            print("line %d\tTIMED, BUT NO GUARD CALL FOUND" % line)
            bad += 1
            continue
        for c, text in texts:
            nm = name_of(c)
            kw = {k.arg: ast.literal_eval(k.value) for k in c.keywords if k.arg in ("tool", "path")}
            tool = kw.get("tool", "Bash")
            if nm == "run":
                tool = ast.literal_eval(c.args[0])
            hit = perf_hashes.get(sha(tool + "\0" + (kw.get("path") or "") + "\0" + text))
            n_texts += 1
            first_text = first_text or text
            print("line %d %s\t%s" % (line, nm, ("match: " + hit) if hit else "NO MATCH"))
            bad += hit is None
    needle = first_text is not None and sha("Bash\0\0" + first_text + "x") in perf_hashes
    print("timed groups: %d, timed texts: %d, unmatched or unevaluated: %d, perf texts: %d, "
          "census found the reviewer's line: %s, control needle (changed text) matched: %s"
          % (n_groups, n_texts, bad, len(perf_hashes), reviewer_line, needle))
    return 1 if bad or needle or not reviewer_line or not n_texts else 0


if __name__ == "__main__":
    sys.exit(main())
