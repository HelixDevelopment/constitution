#!/usr/bin/env python3
"""router_unseen.py - measures the router on the UNSEEN prompt set (tests/context/unseen/*.json); never gates recall.

Purpose : the golden fixtures were written by the author who also wrote the tables and pins, so their recall (1.0) says
          nothing about anchors nobody tuned for. This set holds prompts written by an independent reviewer; it is
          reported separately per set: labels found, fully met prompts, and SILENT misses (a missing label with no
          fallback flagged). It is a proxy: one reviewer's judgement, author-labelled expectations are not used.
Usage   : router_unseen.py [--root DIR] [--router FILE] [--file FILE] [--json OUT]
Exit    : 0 measured (whatever the recall), 2 the set or the router is unreadable (BLIND).
Output  : one line per prompt and "SUMMARY {json}" with recall per set and overall.
Side-effects: writes only inside a mktemp directory it removes.
"""
import argparse, json, os, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--root", default=ROOT)
    ap.add_argument("--router", default=None)
    ap.add_argument("--file", default=os.path.join(HERE, "unseen", "reviewer_r1.json"))
    ap.add_argument("--json", default=None)
    a = ap.parse_args()
    router = a.router or os.path.join(a.root, "scripts", "context", "router.py")
    try:
        items = json.load(open(a.file, encoding="utf-8"))["prompts"]
        cards = {c["id"].lstrip("\u00a7") for c in json.load(open(os.path.join(a.root, "progressive", "cards.json"), encoding="utf-8"))["cards"]}
    except (OSError, ValueError, KeyError) as e:
        print("BLIND: %s" % type(e).__name__, file=sys.stderr)
        return 2
    if not items or not os.path.isfile(router):
        print("BLIND: empty set or no router", file=sys.stderr)
        return 2
    tmp = tempfile.mkdtemp(prefix="router_unseen.")
    stats = {}
    try:
        for n, it in enumerate(items):
            miss = [x for x in it["required"] if x not in cards]
            if miss:
                print("BLIND: label %s is not an anchor" % miss[0], file=sys.stderr)
                return 2
            p = os.path.join(tmp, "p.json")
            json.dump({"prompt": it["prompt"]}, open(p, "w", encoding="utf-8"))
            r = subprocess.run([sys.executable, "-I", router, "--root", a.root, "--event", "UserPromptSubmit", "--payload", p,
                                "--window", "1000000", "--shadow-log", os.path.join(tmp, "s.jsonl")],
                               capture_output=True, text=True, timeout=60, check=False)
            try:
                o = json.loads(r.stdout)
            except ValueError:
                print("BLIND: router output is not JSON", file=sys.stderr)
                return 2
            sel = set(o["should"]) | set(o["pending"])
            hit = [x for x in it["required"] if x in sel]
            s = stats.setdefault(it["set"], {"labels": 0, "found": 0, "prompts": 0, "met": 0, "silent": 0, "flagged": 0})
            s["labels"] += len(it["required"]); s["found"] += len(hit); s["prompts"] += 1
            full = len(hit) == len(it["required"])
            s["met"] += full
            s["silent"] += (not full) and o["fallback"] is None
            s["flagged"] += (not full) and o["fallback"] is not None
            print("%s %02d [%s] %s" % ("met " if full else "MISS", n, it["set"], "" if full else "silent" if o["fallback"] is None else "fallback-flagged"))
        tot = {k: sum(v[k] for v in stats.values()) for k in ("labels", "found", "prompts", "met", "silent", "flagged")}
        summ = {"sets": {k: dict(v, recall=round(v["found"] / v["labels"], 4)) for k, v in sorted(stats.items())},
                "overall": dict(tot, recall=round(tot["found"] / tot["labels"], 4)), "gating": False}
        print("SUMMARY " + json.dumps(summ, sort_keys=True))
        if a.json:
            json.dump(summ, open(a.json, "w"), indent=1, sort_keys=True)
        return 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
