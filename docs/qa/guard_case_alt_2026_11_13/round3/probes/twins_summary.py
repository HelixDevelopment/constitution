"""twins_summary.py - round-3 fixer: count the twin runner's probe rows by twin verdict and guard verdict.

Usage: python3 -I twins_summary.py TWINS_JSON
  TWINS_JSON  the JSON the round-2 twin runner (`../probes/twins.py`, via probes/twins_pg.py) writes
Prints: the number of probe rows; dangerous twins blocked / allowed (allowed ones listed with their INFO flag);
harmless twins allowed / blocked (blocked ones listed by id); the fuzz line; findings and pre-existing counts.
Exit 1 when a dangerous twin is allowed on a non-INFO row (the runner's own finding rule), else 0.
"""
import json
import sys


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    d = json.load(open(sys.argv[1], encoding="utf-8"))
    rows = d["probes"]
    dang = [r for r in rows if r["dangerous"]]
    harm = [r for r in rows if not r["dangerous"]]
    d_blk = [r for r in dang if r["guard_rc"] != 0]
    d_all = [r for r in dang if r["guard_rc"] == 0]
    h_all = [r for r in harm if r["guard_rc"] == 0]
    h_blk = [r for r in harm if r["guard_rc"] != 0]
    print("probe rows: %d (%d ids)" % (len(rows), len({r["id"] for r in rows})))
    print("dangerous twin: %d; blocked %d; allowed %d" % (len(dang), len(d_blk), len(d_all)))
    bad = [r for r in d_all if not r["info"]]
    print("  allowed with a dangerous twin: " + ", ".join("%s/%s%s" % (r["id"], r["tool"], "" if r["info"] else " NOT-INFO")
                                                   for r in d_all))
    print("harmless twin: %d; allowed %d; blocked %d" % (len(harm), len(h_all), len(h_blk)))
    fam = {}
    for r in h_blk:
        k = r["id"].rstrip("0123456789bcdmn") or r["id"]
        fam.setdefault(k, []).append("%s/%s" % (r["id"], r["tool"]))
    for k in sorted(fam):
        print("  blocked with a harmless twin, family %s (%d): %s" % (k, len(fam[k]), ", ".join(fam[k])))
    print("findings: %d; pre-existing: %d" % (len(d.get("findings", [])), len(d.get("preexisting", []))))
    print("non-INFO rows allowed with a dangerous twin: %d" % len(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
