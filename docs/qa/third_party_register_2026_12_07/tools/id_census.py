"""census.py <repo> <base-ref> -- CON id census for the register's section 8 (read-only).

Counts, per number band, the CON-<n> ids found (1) in tracked files at <base-ref>, (2) in commit messages
of every ref, and (3) in the item database at <base-ref>. Positive control: CON-678 must be found in
the database; negative control: CON-424242 (fabricated) must be found nowhere.
"""
import re, sqlite3, subprocess, sys, tempfile, os

repo, base = sys.argv[1], sys.argv[2]
ID = re.compile(r"\bCON-([0-9]+)\b")


def run(args):
    r = subprocess.run(args, cwd=repo, capture_output=True)
    if r.returncode not in (0, 1):
        sys.exit("command failed: %s" % " ".join(args))
    return r.stdout.decode("utf-8", "replace")


files = {}
for line in run(["git", "grep", "-I", "-o", "-E", r"CON-[0-9]+", base, "--"]).splitlines():
    # format: <ref>:<path>:<match>
    _, path, match = line.split(":", 2)
    n = int(match[4:])
    files.setdefault(n, set()).add(path)
msgs = {}
for m in ID.finditer(run(["git", "log", "--all", "--format=%B"])):
    msgs[int(m.group(1))] = msgs.get(int(m.group(1)), 0) + 1
db_bytes = subprocess.run(["git", "show", "%s:docs/workable_items.db" % base], cwd=repo, capture_output=True).stdout
with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR")) as t:
    p = os.path.join(t, "db.sqlite")
    open(p, "wb").write(db_bytes)
    c = sqlite3.connect("file:%s?mode=ro" % p, uri=True)
    ids = [r[0] for r in c.execute("select atm_id from items")]
    descs = "\n".join(r[0] or "" for r in c.execute("select description from items"))
db_items = sorted(int(i[4:]) for i in ids if re.match(r"^CON-[0-9]+$", i))
db_text = {int(m.group(1)) for m in ID.finditer(descs)}

print("base %s" % base)
print("CONTROL positive CON-678 in item database: %s" % (678 in db_items))
print("CONTROL negative CON-424242 anywhere: %s" % (424242 in files or 424242 in msgs or 424242 in db_text))
print("item database: %d CON items, highest CON-%d" % (len(db_items), max(db_items)))
bands = [(679, 1000), (1000, 1051), (1051, 2000), (2000, 2001), (2001, 2100), (2100, 10 ** 9)]
for lo, hi in bands:
    f = sorted(n for n in files if lo <= n < hi)
    m = sorted(n for n in msgs if lo <= n < hi)
    d = sorted(n for n in db_text if lo <= n < hi)
    print("band CON-%d..CON-%d: tracked-file ids %d %s | commit-message ids %d %s | db-description ids %d %s" % (
        lo, hi - 1, len(f), f[:12], len(m), m[:12], len(d), d[:12]))
for n in (1217, 1234):
    print("CON-%d tracked files: %s" % (n, sorted(files.get(n, []))[:6]))
