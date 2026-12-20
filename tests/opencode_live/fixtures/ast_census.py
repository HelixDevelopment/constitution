#!/usr/bin/env python3
"""AST census of the OpenCode matrix driver (the instrument the ROUND5_RESCOPE doc cites; §11.4.273 control needles).

Run: python3 -I tests/opencode_live/fixtures/ast_census.py [DRIVER]
Counts, by AST node (never by text search):
  popen       calls whose callee is `subprocess.Popen`
  run_calls   calls of the module function `run(...)` (excluding its definition and `subprocess.run`)
  cwd_kw      Popen calls that pass `cwd=` (every child must; the count must equal popen)
  env_kw      Popen calls that pass `env=` (every child must; the count must equal popen)
  knob_get    `os.environ.get("OC_...")` reads, split: with an `or` fallback / without (each no-fallback knob must be decided)
Control needles: the census of a fixture source with exactly one of each node kind must print 1 for every counter; a
fixture with none must print 0 (so a blind walker cannot report a clean result).
Prints `key=value` lines; exit 0 when the needles pass and every Popen passes cwd= and env=.
"""
import ast, pathlib, sys

HERE = pathlib.Path(__file__).resolve().parent


def census(src: str) -> dict:
    tree = ast.parse(src)
    parent = {c: p for p in ast.walk(tree) for c in ast.iter_child_nodes(p)}
    out = {"popen": 0, "run_calls": 0, "cwd_kw": 0, "env_kw": 0, "knob_get_fallback": 0, "knob_get_no_fallback": 0}
    nofb = []
    for n in ast.walk(tree):
        if not isinstance(n, ast.Call):
            continue
        f = n.func
        if isinstance(f, ast.Attribute) and f.attr == "Popen" and isinstance(f.value, ast.Name) and f.value.id == "subprocess":
            out["popen"] += 1
            kws = {k.arg for k in n.keywords}
            out["cwd_kw"] += "cwd" in kws
            out["env_kw"] += "env" in kws
        elif isinstance(f, ast.Name) and f.id == "run":
            out["run_calls"] += 1
        elif (isinstance(f, ast.Attribute) and f.attr == "get" and isinstance(f.value, ast.Attribute) and f.value.attr == "environ"
              and n.args and isinstance(n.args[0], ast.Constant) and str(n.args[0].value).startswith("OC_")):
            p = parent.get(n)
            if isinstance(p, ast.BoolOp) and isinstance(p.op, ast.Or) and p.values[0] is n:
                out["knob_get_fallback"] += 1
            else:
                out["knob_get_no_fallback"] += 1
                nofb.append(n.args[0].value)
    out["no_fallback_names"] = ",".join(sorted(nofb))
    return out


NEEDLE_ONE = """
import os, subprocess
subprocess.Popen(["x"], cwd="/", env={})
run(["x"])
a = os.environ.get("OC_A") or "d"
b = os.environ.get("OC_B", "d")
"""


def main() -> int:
    drv = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else HERE.parents[2] / "scripts/testing/opencode_live_matrix.py"
    one, zero = census(NEEDLE_ONE), census("x = 1\n")
    needles_ok = all(one[k] == 1 for k in ("popen", "run_calls", "cwd_kw", "env_kw", "knob_get_fallback", "knob_get_no_fallback")) \
        and all(zero[k] == 0 for k in ("popen", "run_calls", "knob_get_fallback", "knob_get_no_fallback"))
    c = census(drv.read_text())
    for k, v in c.items():
        print(f"{k}={v}")
    print(f"needles={'ok' if needles_ok else 'FAILED'}")
    return 0 if needles_ok and c["cwd_kw"] == c["popen"] and c["env_kw"] == c["popen"] else 1


if __name__ == "__main__":
    sys.exit(main())
