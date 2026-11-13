import json, subprocess, sys, time
B, F = sys.argv[1], sys.argv[2]
t = "\n".join("f%d() { f%d; }" % (i, i + 1) for i in range(8000))
js = json.dumps({"tool_name": "Bash", "tool_input": {"command": t}})
res = {"base": [], "fix": []}
for _ in range(5):
    for k, g in (("base", B), ("fix", F)):
        t0 = time.time(); p = subprocess.run([sys.executable, "-I", g], input=js, capture_output=True, text=True); res[k].append((round(time.time() - t0, 2), p.returncode))
for k, v in res.items():
    print(k, v, "median", sorted(x[0] for x in v)[2])
