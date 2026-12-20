#!/usr/bin/env python3
"""gate_timing_report.py — report over the sweep runner's JSONL timing store.

Purpose: list the slowest N checks and the totals per tier and per verdict.
Usage:   gate_timing_report.py --store FILE [--top N]
Output:  machine lines  REPORT|records=N|store=FILE
                        SLOWEST|rank|check_id|max_ms|mean_ms|runs|worst_verdict
                        TIER|tier|records|total_ms
                        VERDICTS|PASS=n|FAIL=n|TIMEOUT=n|...
Exit:    0 report printed from a fully valid store;
         2 BLIND: store absent/unreadable/undecodable/empty, OR any record line malformed
           (the report then prints `BAD|line=N|reason` for each and NOTHING ranked: a truncated
           TIMEOUT record must never be silently dropped from the ranking);
         4 bad usage.
Side-effects: read-only. Cross-refs: scripts/lib/gate_timing_store.sh, docs/scripts/gate_timing_report.md,
         §11.4.201(6) (an empty or partly unreadable store is BLIND, not "fast").
"""
import json
import sys

STR = ("check_id", "tier", "verdict")
SEV = ["TIMEOUT", "FAIL", "BLIND", "SKIP", "PASS"]


def is_int(v):
    return isinstance(v, int) and not isinstance(v, bool)


def check(r):
    """Return None when the record is valid, else a short reason."""
    if not isinstance(r, dict):
        return "not a JSON object"
    for k in STR:
        if not isinstance(r.get(k), str) or not r[k]:
            return "field %s missing or not a non-empty string" % k
    if r["verdict"] not in SEV:
        return "verdict %r is not one of %s" % (r["verdict"][:40], "/".join(SEV))
    if not is_int(r.get("wall_ms")) or r["wall_ms"] < 0:
        return "wall_ms missing or not a non-negative integer"
    return None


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
    rows, bad = [], []
    try:
        with open(store, "rb") as fh:
            raw = fh.read()
    except OSError as e:
        print("BLIND gate_timing_report — store unreadable: %s (%s)" % (store, e.strerror)); return 2
    for n, chunk in enumerate(raw.split(b"\n"), 1):
        if not chunk.strip():
            continue
        try:
            r = json.loads(chunk.decode("utf-8"))
        except (UnicodeDecodeError, ValueError, RecursionError):
            bad.append((n, "not valid UTF-8 JSON")); continue
        why = check(r)
        if why:
            bad.append((n, why)); continue
        rows.append(r)
    if bad:
        for n, why in bad[:50]:
            print("BAD|line=%d|%s" % (n, why))
        print("BLIND gate_timing_report — %d malformed record line(s) in %s; nothing ranked "
              "(a dropped record could be a TIMEOUT). Repair or move the store." % (len(bad), store))
        return 2
    if not rows:
        print("BLIND gate_timing_report — no record in %s; an empty store is not a fast one" % store); return 2
    print("REPORT|records=%d|store=%s" % (len(rows), store))
    per = {}
    for r in rows:
        per.setdefault(r["check_id"], []).append(r)
    ranked = sorted(per.items(), key=lambda kv: (-max(x["wall_ms"] for x in kv[1]), kv[0]))
    for n, (cid, xs) in enumerate(ranked[:top], 1):
        ms = [x["wall_ms"] for x in xs]
        worst = min((x["verdict"] for x in xs), key=SEV.index)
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
