import subprocess, sys, sqlite3, threading, tempfile, os
stub, N, out = sys.argv[1], int(sys.argv[2]), sys.argv[3]
fails = locks = 0
for i in range(N):
    d = tempfile.mkdtemp(prefix="st.", dir=out)
    os.mkdir(d + "/.codegraph")
    db = d + "/.codegraph/codegraph.db"
    stop = threading.Event()
    reads = [0]
    def reader():
        while not stop.is_set():
            try:
                c = sqlite3.connect("file:%s?mode=ro" % db, uri=True, timeout=0)
                c.execute("select count(*) from files").fetchone(); reads[0] += 1; c.close()
            except sqlite3.Error:
                pass
    t = threading.Thread(target=reader); t.start()
    r = subprocess.run(["node", stub, "index", d], env=dict(os.environ, STUB_SLEEP_MS="0", STUB_ROLE="runner"), capture_output=True, text=True)
    stop.set(); t.join()
    if r.returncode != 0:
        fails += 1
        print("run", i, "rc", r.returncode, (r.stderr.strip().splitlines() or [""])[:8])
    locks += os.path.exists(d + "/.codegraph/codegraph.lock")
print("runs=%d failed=%d stale_locks=%d" % (N, fails, locks))
