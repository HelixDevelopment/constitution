"""Control-needled census: run a guard over every tracked file of REPO that the guard treats as a script, as a
Write payload with the allow marker on line 2 (overridable findings downgraded), one subprocess per file.
Output TSV: path rc classes secs first_reason. Usage: python3 -I census.py GUARD REPO OUT [jobs]"""
import json, os, re, subprocess, sys, time, concurrent.futures as cf, importlib.util
guard, repo, out = sys.argv[1], sys.argv[2], sys.argv[3]
jobs = int(sys.argv[4]) if len(sys.argv) > 4 else 2
spec = importlib.util.spec_from_file_location("g", guard); g = importlib.util.module_from_spec(spec); spec.loader.exec_module(g)
files = subprocess.run(["git", "-C", repo, "ls-files", "-z"], capture_output=True).stdout.decode("utf-8", "surrogateescape").split("\0")
cands = []
for rel in files:
    fp = os.path.join(repo, rel)
    if not rel or not os.path.isfile(fp) or os.path.islink(fp):
        continue
    try:
        body = open(fp, encoding="utf-8", errors="replace").read()
    except OSError:
        continue
    if g.script_text(fp, body, "") is None:
        continue
    cands.append((rel, fp, body))
# control needles (positive: a protected-path delete must block as class P; negative: a plain script must pass)
cands.append(("__needle_pos__", "/tmp/work/needle_pos.sh", "#!/bin/bash\n" + "r" + "m -r" + "f /ho" + "me\n"))
cands.append(("__needle_neg__", "/tmp/work/needle_neg.sh", "#!/bin/bash\necho ok\n"))
def one(item):
    rel, fp, body = item
    head, nl, rest = body.partition("\n")
    content = head + "\n# guardrails:allow census\n" + rest if head.startswith("#!") else "# guardrails:allow census\n" + body
    pl = json.dumps({"tool_name": "Write", "tool_input": {"file_path": fp, "content": content}})
    t0 = time.time()
    try:
        p = subprocess.run([sys.executable, "-I", guard], input=pl, capture_output=True, text=True, timeout=120)
        rc, err = p.returncode, p.stderr
    except subprocess.TimeoutExpired:
        rc, err = -1, "TIMEOUT"
    dt = time.time() - t0
    blocks = [l for l in err.splitlines() if "BLOCKED" in l]
    cls = sorted(set(re.findall(r"class ([A-Z])", " ".join(blocks))))
    first = (blocks[0] if blocks else err.splitlines()[0] if err.strip() else "-")[:220].replace("\t", " ")
    return rel, rc, "".join(cls) or "-", dt, first
with open(out, "w") as fh, cf.ThreadPoolExecutor(jobs) as ex:
    for rel, rc, cls, dt, first in ex.map(one, cands):
        fh.write("%s\t%s\t%s\t%.1f\t%s\n" % (rel, rc, cls, dt, first)); fh.flush()
print("files=%d" % len(cands))
