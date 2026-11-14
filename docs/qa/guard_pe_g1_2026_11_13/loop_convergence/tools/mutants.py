"""Own mutants of the loop-narrowing rule; each must make test_guard_loop_narrowing.py fail."""
import os, re, subprocess, sys
REPO, OUT = sys.argv[1], sys.argv[2]
G = os.path.join(REPO, "scripts/hooks/guard-destructive-paths.py")
T = os.path.join(REPO, "scripts/hooks/test_guard_loop_narrowing.py")
src = open(G).read()
def body_return(fn, val):
    # insert "return <val>" as the first statement after the docstring of fn
    m = re.search(r"def %s\([^)]*\):\n    \"\"\".*?\"\"\"\n" % fn, src, re.S)
    assert m, fn
    return src[:m.end()] + "    return %s\n" % val + src[m.end():]
M = {
 "M1_data_consumer_true": body_return("_data_consumer", "True"),
 "M2_edge_names_empty": body_return("_edge_names", "set()"),
 "M3_strict_false": src.replace('r.strict = _seg_kind(seg, ws, rest or [], head, producer, _NCTX[0]) == "all"', "r.strict = False"),
 "M4_skip_c3_check": src.replace("if any(_world_key(w, rel) not in kinv for w in c3):", "if False:"),
 "M5_posrel_empty": src.replace("        posrel = posrel | new\n", "        break\n"),
 "M6_inner_rel_empty": body_return("_inner_rel", "(frozenset(), {})"),
}
STRICT = 'r.strict = _seg_kind(seg, ws, rest or [], head, producer, _NCTX[0]) == "all"'
M["M7_strict_false_and_inner_empty"] = M["M6_inner_rel_empty"].replace(STRICT, "r.strict = False")
M["M8_strict_false_and_edges_empty"] = M["M2_edge_names_empty"].replace(STRICT, "r.strict = False")

for k, s in M.items():
    assert s != src, k
    p = os.path.join(OUT, k + ".py"); open(p, "w").write(s)
    r = subprocess.run([sys.executable, "-I", T], env=dict(os.environ, GUARD=p, LN_JOBS="2"), capture_output=True, text=True, timeout=3000)
    fails = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
    tail = [l for l in r.stdout.splitlines() if "pass=" in l]
    print("%s rc=%d %s killed=%s first=%s" % (k, r.returncode, tail, r.returncode != 0, (fails[:2] or r.stderr.splitlines()[-1:])), flush=True)
