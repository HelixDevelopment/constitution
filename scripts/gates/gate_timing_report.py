#!/usr/bin/env python3
"""gate_timing_report.py — report over the sweep runner's JSONL timing store.

Purpose: list the slowest N checks and the totals per tier and per verdict.
Usage:   gate_timing_report.py --store FILE [--top N]
Output:  machine lines  REPORT|records=N|malformed=M|store=FILE
                        SLOWEST|rank|check_id|max_ms|mean_ms|runs|worst_verdict
                        TIER|tier|records|total_ms
                        VERDICTS|PASS=n|FAIL=n|TIMEOUT=n|...
Exit:    0 report printed, 2 store absent/unreadable/no valid record (never a zero-second success),
         4 bad usage.
Side-effects: read-only. Cross-refs: scripts/lib/gate_timing_store.sh, docs/scripts/gate_timing_store.md,
         §11.4.201(6) (an empty store is BLIND, not "fast").
"""
import json
import sys

REQ = {"check_id", "tier", "verdict", "wall_ms"}
SEV = ["TIMEOUT", "FAIL", "BLIND", "SKIP", "PASS"]


def main(argv):
    store, top = None, 20
    i = 0
    while i < len(argv):
        if argv[i] == "--store" and i + 1 < len(argv):
            store = argv[i + 1]; i += 2
        elif argv[i] == "--top" and i + 1 < len(argv):
            try:
                top = int(argv[i + 1])
            except ValueError:
                print("gate_timing_report: --top needs an integer", file=sys.stderr); return 4
            if top < 1:
                print("gate_timing_report: --top must be >= 1", file=sys.stderr); return 4
            i += 2
        else:
            print("usage: gate_timing_report.py --store FILE [--top N]", file=sys.stderr); return 4
    if not store:
        print("gate_timing_report: --store is required", file=sys.stderr); return 4
    rows, bad = [], 0
    try:
        with open(store, encoding="utf-8") as fh:
            for line in fh:
                if not line.strip():
                    continue
                try:
                    r = json.loads(line)
                    if not REQ <= set(r) or not isinstance(r["wall_ms"], int):
                        raise ValueError
                    rows.append(r)
                except ValueError:
                    bad += 1
    except OSError as e:
        print("BLIND gate_timing_report — store unreadable: %s (%s)" % (store, e.strerror)); return 2
    if not rows:
        print("BLIND gate_timing_report — no valid record in %s (malformed=%d); an empty store is not a fast one" % (store, bad)); return 2
    print("REPORT|records=%d|malformed=%d|store=%s" % (len(rows), bad, store))
    per = {}
    for r in rows:
        per.setdefault(r["check_id"], []).append(r)
    ranked = sorted(per.items(), key=lambda kv: (-max(x["wall_ms"] for x in kv[1]), kv[0]))
    for n, (cid, xs) in enumerate(ranked[:top], 1):
        ms = [x["wall_ms"] for x in xs]
        worst = min((x["verdict"] for x in xs), key=lambda v: SEV.index(v) if v in SEV else -1)
        print("SLOWEST|%d|%s|%d|%d|%d|%s" % (n, cid, max(ms), sum(ms) // len(ms), len(xs), worst))
    tiers = {}
    for r in rows:
        t = tiers.setdefault(r["tier"], [0, 0]); t[0] += 1; t[1] += r["wall_ms"]
    for t in sorted(tiers):
        print("TIER|%s|%d|%d" % (t, tiers[t][0], tiers[t][1]))
    vc = {}
    for r in rows:
        vc[r["verdict"]] = vc.get(r["verdict"], 0) + 1
    print("VERDICTS|" + "|".join("%s=%d" % (k, vc[k]) for k in sorted(vc)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
