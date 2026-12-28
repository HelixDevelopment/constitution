#!/usr/bin/env python3
"""router_golden.py - runs the golden fixtures of the WP3 router and measures recall.

Purpose : feed every tests/context/golden/*.json fixture to scripts/context/router.py (as a separate process,
          3 runs each by default), compare the output with the reviewer-written labels of the fixture and print
          one line per fixture plus a summary.  The labels (required, forbidden, expect_*) are an oracle that
          is independent of the router's own tables: they were written from the canon before the tables.
Usage   : router_golden.py [--root DIR] [--router FILE] [--runs N] [--split dev|holdout|all] [--fixtures DIR] [--json OUT]
Exit    : 0 all labelled anchors found, nothing forbidden, expectations met, deterministic;
          1 a check failed; 2 a fixture or the router is unreadable (BLIND).
Output  : "ok|FAIL <id> <name> ..." lines and a final "SUMMARY {json}" line.
Side-effects: writes only inside a mktemp directory it removes.
"""
import argparse, glob, hashlib, json, os, shutil, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
MAX_LISTED = 24  # no result may list more ids than this (the corpus has 332 cards)


def materialize(o):
    if isinstance(o, dict):
        if "$repeat" in o:
            s, n = o["$repeat"]
            return o.get("$prefix", "") + s * n + o.get("$then", "")
        if "$prefix" in o:
            return o["$prefix"] + materialize({k: v for k, v in o.items() if k != "$prefix"})
        return {k: materialize(v) for k, v in o.items()}
    return o


def run_one(router, root, fx, tmp, window, log):
    p = os.path.join(tmp, "payload.json")
    with open(p, "w", encoding="utf-8") as fh:
        json.dump(materialize(fx["payload"]), fh, ensure_ascii=False)
    cmd = [sys.executable, "-I", router, "--root", root, "--event", fx["event"], "--payload", p,
           "--agent", "golden", "--window", str(window), "--shadow-log", log]
    t0 = time.perf_counter()
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=60, check=False)
    return r, time.perf_counter() - t0


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--root", default=ROOT)
    ap.add_argument("--router", default=None)
    ap.add_argument("--runs", type=int, default=3)
    ap.add_argument("--split", default="all", choices=["dev", "holdout", "all"])
    ap.add_argument("--fixtures", default=None)
    ap.add_argument("--json", default=None)
    a = ap.parse_args()
    router = a.router or os.path.join(a.root, "scripts", "context", "router.py")
    fdir = a.fixtures or os.path.join(HERE, "golden")
    files = sorted(glob.glob(os.path.join(fdir, "*.json")))
    if not files or not os.path.isfile(router):
        print("BLIND: no fixtures or no router", file=sys.stderr); return 2
    try:
        fixtures = [json.load(open(f, encoding="utf-8")) for f in files]
        cards = {e["id"].lstrip("§") for e in json.load(open(os.path.join(a.root, "progressive", "cards.json"), encoding="utf-8"))["cards"]}
    except (OSError, ValueError, KeyError) as e:
        print("BLIND: %s" % e, file=sys.stderr); return 2
    tmp = tempfile.mkdtemp(prefix="router_golden."); assert tmp
    log = os.path.join(tmp, "shadow.jsonl")
    fails = 0; lat = []; rec_total = rec_hit = rec_in_budget = over = 0; n_sel = 0
    per_split = {"dev": [0, 0], "holdout": [0, 0], "independent": [0, 0]}
    try:
        for fx in fixtures:
            if a.split != "all" and fx["split"] != a.split:
                continue
            win = fx["window"]; errs = []
            for lab in fx["required"] + fx["forbidden"] + fx.get("expect_must", []):
                if lab not in cards:
                    errs.append("label %s is not an anchor" % lab)
            hashes = set(); out = None
            for _ in range(a.runs):
                r, dt = run_one(router, a.root, fx, tmp, win, log); lat.append(dt)
                hashes.add(hashlib.sha256(r.stdout.encode()).hexdigest())
                if r.returncode != 0:
                    errs.append("exit %d: %s" % (r.returncode, r.stderr.strip()[:120])); break
                try:
                    out = json.loads(r.stdout)
                except ValueError:
                    errs.append("stdout is not JSON"); break
            if len(hashes) > 1:
                errs.append("nondeterministic: %d hashes" % len(hashes))
            if out is not None and not errs:
                sel = set(out["must"]) | set(out["should"]) | set(out["pending"])
                if len(out["must"]) + len(out["should"]) > MAX_LISTED:
                    errs.append("lists %d ids" % (len(out["must"]) + len(out["should"])))
                if out["action_class"] != fx["expect_action_class"]:
                    errs.append("class %s != %s" % (out["action_class"], fx["expect_action_class"]))
                if "expect_must" in fx and sorted(out["must"]) != sorted(fx["expect_must"]):
                    errs.append("must %s != %s" % (out["must"], fx["expect_must"]))
                if bool(out["blocked"]) != bool(fx.get("expect_blocked", False)):
                    errs.append("blocked=%s" % out["blocked"])
                if (out["fallback"] == "bounded") != bool(fx["expect_fallback"]):
                    errs.append("fallback=%s" % out["fallback"])
                if "expect_truncated" in fx and bool(out["truncated"]) != fx["expect_truncated"]:
                    errs.append("truncated=%s" % out["truncated"])
                want_b = 9000 if win == 1000000 else 6000 if win == 200000 else 3000
                if out["budget_chars"] != want_b:
                    errs.append("budget %s != %s" % (out["budget_chars"], want_b))
                missing = [x for x in fx["required"] if x not in sel]
                bad = [x for x in fx["forbidden"] if x in sel]
                if missing: errs.append("missing %s" % missing)
                if bad: errs.append("forbidden present %s" % bad)
                rec_total += len(fx["required"]); rec_hit += len(fx["required"]) - len(missing)
                rec_in_budget += sum(1 for x in fx["required"] if x in set(out["must"]) | set(out["should"]))
                over += len(sel - set(fx["required"]) - set(fx.get("expect_must", []))); n_sel += 1
                per_split[fx["split"]][0] += len(fx["required"]); per_split[fx["split"]][1] += len(fx["required"]) - len(missing)
            fails += bool(errs)
            print("%s %02d %-28s [%s] %s" % ("FAIL" if errs else "ok  ", fx["id"], fx["name"], fx["split"], "; ".join(errs)))
        # the shadow log: one record per run, no prompt text
        if os.path.isfile(log):
            txt = open(log, encoding="utf-8").read()
            if "lorem ipsum" in txt or "Fix the crash in the parser" in txt:
                print("FAIL shadow log holds prompt text"); fails += 1
        lat.sort(); p95 = lat[int(0.95 * (len(lat) - 1))] if lat else 0.0
        summ = {"fixtures": len([f for f in fixtures if a.split in ("all", f["split"])]), "failed": fails,
                "required_labels": rec_total, "found": rec_hit,
                "recall": round(rec_hit / rec_total, 4) if rec_total else None,
                "recall_in_budget_should": round(rec_in_budget / rec_total, 4) if rec_total else None,
                "avg_extra_ids_per_fixture": round(over / n_sel, 2) if n_sel else None,
                "recall_by_split": {k: (round(v[1] / v[0], 4) if v[0] else None) for k, v in per_split.items()},
                "latency_p95_s": round(p95, 4), "runs_each": a.runs}
        print("SUMMARY " + json.dumps(summ, sort_keys=True))
        if a.json:
            json.dump(summ, open(a.json, "w"), indent=1, sort_keys=True)
        return 1 if fails else 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
