import json, subprocess, sys, os, concurrent.futures as cf
GUARD = sys.argv[3]; root = sys.argv[1]; out = sys.argv[2]
files = subprocess.run(["git","-C",root,"ls-files","*.sh","*.bash"],capture_output=True,text=True).stdout.split()
def one(f):
    p = os.path.join(root, f)
    try: txt = open(p, encoding="utf-8", errors="surrogateescape").read()
    except Exception as e: return f, -1, str(e)
    try: js = json.dumps({"tool_name":"Write","tool_input":{"file_path":p,"content":txt},"cwd":root})
    except Exception as e: return f, -2, str(e)
    r = subprocess.run([sys.executable,"-I",GUARD],input=js,capture_output=True,text=True,env={"PATH":"/usr/bin:/bin","HOME":"/home/milosvasic"},timeout=300)
    return f, r.returncode, " | ".join(r.stderr.strip().split("\n"))[:600]
with cf.ThreadPoolExecutor(3) as ex, open(out,"w") as o:
    for f, rc, msg in ex.map(one, files):
        o.write("%d\t%s\t%s\n" % (rc, f, msg))
