#!/usr/bin/env python3
"""scripts/speed/pr_metrics.py -- delivery-time metrics for pull requests (WP-S0).

Sub-commands:
  record   append one event to an append-only JSONL journal that lives OUTSIDE the work tree
  report   compute git-derived and journal-derived metrics for merged PRs
  compare  compare a report with a frozen baseline (config/speed_baseline_2026_12.json)

Rules (see docs/guides/pr_metrics_guide.md):
  * A missing value prints UNKNOWN, never 0.
  * The numbers are a TREND metric only. Nothing in the repository reads them as a gate.
  * Definitions are fixed here once (S0): twin-only = ALL files of a commit are generated twins
    (.html/.pdf/.docx); a merge commit is any commit with two or more parents; a review round is
    one report file; its verdict is the first GO / GO-with-follow-ups / NO-GO token after the word
    "verdict".
Exit codes: 0 ok, 1 compare found a regression or a baseline hash mismatch, 2 BLIND / usage /
unreadable input (never a pass).
"""
import argparse, hashlib, json, os, re, statistics, subprocess, sys
from datetime import datetime, timezone

EVENTS = ("first_commit", "precheck_start", "precheck_end", "review_dispatch", "review_start",
          "review_end", "fix_start", "fix_end", "harness_start", "harness_end", "queue_wait",
          "base_merge", "merged", "parity_done", "reopened")
# duration kinds = (start event, end event); "queue_wait" is a point event carrying "seconds"
PAIRS = {"precheck": ("precheck_start", "precheck_end"), "review": ("review_start", "review_end"),
         "fix": ("fix_start", "fix_end"), "harness": ("harness_start", "harness_end")}
TWIN = re.compile(r"\.(html|pdf|docx)$")
MERGE_RE = re.compile(r"^Merge pull request #(\d+) ")
VERDICT_RE = re.compile(r"verdict\W.{0,200}?\b(NO-GO|GO-with-follow-ups|GO)\b", re.I | re.S)
UNKNOWN = "UNKNOWN"


def die(msg, code=2):
    print("pr_metrics: " + msg, file=sys.stderr)
    sys.exit(code)


def git(repo, *a):
    r = subprocess.run(["git", "-C", repo, *a], capture_output=True, text=True)
    if r.returncode != 0:
        die("git %s failed: %s" % (" ".join(a), r.stderr.strip()))
    return r.stdout


def parse_t(s):
    try:
        d = datetime.fromisoformat(s.replace("Z", "+00:00"))
    except Exception:
        die("bad timestamp %r (need ISO 8601)" % s)
    if d.tzinfo is None:
        d = d.replace(tzinfo=timezone.utc)
    return d


def toplevel(path):
    r = subprocess.run(["git", "-C", path, "rev-parse", "--show-toplevel"], capture_output=True, text=True)
    return os.path.realpath(r.stdout.strip()) if r.returncode == 0 else None


# ---------------------------------------------------------------- record
def cmd_record(a):
    if a.event not in EVENTS:
        die("event %r is not in the closed set: %s" % (a.event, ", ".join(EVENTS)))
    if a.round < 0:
        die("round must be >= 0")
    jpath = os.path.realpath(a.journal)
    jdir = os.path.dirname(jpath)
    top = toplevel(jdir if os.path.isdir(jdir) else ".")
    if top and (jpath == top or jpath.startswith(top + os.sep)):
        die("journal %s is inside a git work tree (%s); it must live outside the tree" % (jpath, top))
    t = parse_t(a.t).astimezone(timezone.utc) if a.t else datetime.now(timezone.utc)
    row = {"pr": a.pr, "item": a.item, "round": a.round, "event": a.event,
           "t": t.strftime("%Y-%m-%dT%H:%M:%SZ"), "head": a.head}
    if a.event == "queue_wait":
        if a.seconds is None or a.seconds < 0:
            die("queue_wait needs --seconds >= 0")
        row["seconds"] = a.seconds
    os.makedirs(jdir, exist_ok=True)
    with open(jpath, "a", encoding="utf-8") as f:
        f.write(json.dumps(row, sort_keys=True) + "\n")
    print("recorded %s pr=%s round=%s" % (a.event, a.pr, a.round))


# ---------------------------------------------------------------- report
def load_journal(path):
    rows = []
    if not path:
        return rows
    if not os.path.isfile(path):
        die("journal %s unreadable" % path)
    with open(path, encoding="utf-8") as f:
        for n, line in enumerate(f, 1):
            if not line.strip():
                continue
            try:
                r = json.loads(line)
            except Exception:
                die("journal line %d is not JSON" % n)
            if r.get("event") not in EVENTS:
                die("journal line %d has an event outside the closed set" % n)
            rows.append(r)
    return rows


def journal_durations(rows, pr):
    """Hours per kind for one PR; UNKNOWN when no complete pair / no event exists."""
    out = {}
    mine = [r for r in rows if r["pr"] == pr]
    for kind, (s, e) in PAIRS.items():
        total, found = 0.0, False
        for rd in sorted({r["round"] for r in mine}):
            st = sorted(parse_t(r["t"]) for r in mine if r["round"] == rd and r["event"] == s)
            en = sorted(parse_t(r["t"]) for r in mine if r["round"] == rd and r["event"] == e)
            for x, y in zip(st, en):
                if y >= x:
                    total += (y - x).total_seconds()
                    found = True
        out[kind + "_h"] = round(total / 3600, 2) if found else UNKNOWN
    q = [r["seconds"] for r in mine if r["event"] == "queue_wait"]
    out["queue_h"] = round(sum(q) / 3600, 2) if q else UNKNOWN
    return out


def review_rounds(reviews_dir, pr):
    d = os.path.join(reviews_dir, "pr%d" % pr)
    if not os.path.isdir(d):
        return UNKNOWN, UNKNOWN
    files = sorted(f for f in os.listdir(d) if re.fullmatch(r"report.*\.md", f))
    nogo = 0
    for f in files:
        with open(os.path.join(d, f), encoding="utf-8", errors="replace") as fh:
            m = VERDICT_RE.search(fh.read())
        if m and m.group(1).upper() == "NO-GO":
            nogo += 1
    return len(files), nogo


def med(v):
    return round(statistics.median(v), 2) if v else UNKNOWN


def p75(v):
    if not v:
        return UNKNOWN
    s = sorted(v)
    k = max(0, min(len(s) - 1, -(-75 * len(s) // 100) - 1))  # nearest rank
    return round(s[k], 2)


def cmd_report(a):
    repo = a.repo
    if not os.path.isdir(repo):
        die("repo %s unreadable" % repo)
    log = git(repo, "log", "--first-parent", "--merges", "--format=%H%x09%P%x09%ct%x09%s", a.ref)
    prs = []
    for line in log.splitlines():
        h, p, ct, s = line.split("\t", 3)
        m = MERGE_RE.match(s)
        if not m:
            continue
        n = int(m.group(1))
        if a.pr_min <= n <= a.pr_max:
            prs.append((n, h, p.split(), int(ct)))
    prs.sort()
    if not prs:  # control needle: an empty range means the instrument is blind, never "zero PRs"
        die("BLIND: no merged PR in range %d-%d on %s" % (a.pr_min, a.pr_max, a.ref))
    jr = load_journal(a.journal)
    per, walls = {}, []
    tot = {"non_merge_commits": 0, "merge_commits": 0, "twin_only_commits": 0, "twin_touch_commits": 0}
    prs_with_merge = 0
    for n, h, parents, ct in prs:
        if len(parents) < 2:
            continue
        rng = "%s..%s" % (parents[0], parents[1])
        k = dict.fromkeys(tot, 0)
        first = None
        for c in git(repo, "rev-list", "--no-merges", "--format=%H%x09%at", rng).splitlines():
            if c.startswith("commit "):
                continue
            ch, at = c.split("\t")
            files = [f for f in git(repo, "show", "--format=", "--name-only", ch).split("\n") if f]
            k["non_merge_commits"] += 1
            if files and all(TWIN.search(f) for f in files):
                k["twin_only_commits"] += 1
            if any(TWIN.search(f) for f in files):
                k["twin_touch_commits"] += 1
            first = int(at) if first is None else min(first, int(at))
        k["merge_commits"] = len(git(repo, "rev-list", "--merges", rng).split())
        if k["merge_commits"]:
            prs_with_merge += 1
        for key in tot:
            tot[key] += k[key]
        wall = round((ct - first) / 3600, 2) if first is not None else UNKNOWN
        if wall != UNKNOWN:
            walls.append(wall)
        entry = dict(k, wall_h=wall)
        entry.update(journal_durations(jr, n))
        if a.reviews_dir:
            rr, ng = review_rounds(a.reviews_dir, n)
            entry["review_rounds"], entry["review_no_go"] = rr, ng
        per[str(n)] = entry
    summary = dict(tot, merged_prs=len(per), prs_with_base_merge=prs_with_merge,
                   wall_h_median=med(walls), wall_h_p75=p75(walls))
    if a.reviews_dir:
        known = [v for v in per.values() if v["review_rounds"] != UNKNOWN]
        summary["review_reports"] = sum(v["review_rounds"] for v in known) if known else UNKNOWN
        summary["review_no_go"] = sum(v["review_no_go"] for v in known) if known else UNKNOWN
    for kind in ("precheck", "review", "fix", "harness", "queue"):
        vals = [v[kind + "_h"] for v in per.values() if v[kind + "_h"] != UNKNOWN]
        summary[kind + "_h_total"] = round(sum(vals), 2) if vals else UNKNOWN
        summary[kind + "_prs_with_data"] = len(vals)
    rep = {"definitions": "docs/guides/pr_metrics_guide.md", "ref": a.ref,
           "pr_range": [a.pr_min, a.pr_max], "summary": summary, "per_pr": per}
    print(json.dumps(rep, indent=2, sort_keys=True) if a.json else render(rep))


def render(rep):
    s = rep["summary"]
    lines = ["PR metrics %s #%d-#%d (trend metric, not a gate)" % (rep["ref"], *rep["pr_range"])]
    lines += ["  %-26s %s" % (k, s[k]) for k in sorted(s)]
    return "\n".join(lines)


# ---------------------------------------------------------------- compare
def canon_sha(values):
    return hashlib.sha256(json.dumps(values, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def cmd_compare(a):
    try:
        base = json.load(open(a.baseline, encoding="utf-8"))
        cur = json.load(open(a.current, encoding="utf-8"))
    except Exception as e:
        die("cannot read inputs: %s" % e)
    vals = base.get("values")
    if not isinstance(vals, dict) or not vals:
        die("BLIND: baseline has no values")
    if canon_sha(vals) != base.get("values_sha256") or (
            "quoted" in base and canon_sha(base["quoted"]) != base.get("quoted_sha256")):
        print("pr_metrics: baseline does not match its recorded sha256 (edited)", file=sys.stderr)
        sys.exit(1)
    cs = cur.get("summary", cur)
    lower = a.lower_better.split(",")
    worse = False
    for k in sorted(vals):
        b, c = vals[k], cs.get(k, UNKNOWN)
        if not isinstance(b, (int, float)) or isinstance(b, bool):
            continue
        if c == UNKNOWN or not isinstance(c, (int, float)):
            print("%-26s baseline=%s current=UNKNOWN" % (k, b))
            continue
        d = c - b
        flag = ""
        if k in lower and d > 0:
            flag, worse = "  WORSE", True
        print("%-26s baseline=%s current=%s delta=%+g%s" % (k, b, c, d, flag))
    sys.exit(1 if worse else 0)


def main():
    p = argparse.ArgumentParser(prog="pr_metrics.py", description=__doc__.split("\n")[0])
    sp = p.add_subparsers(dest="cmd", required=True)
    r = sp.add_parser("record")
    r.add_argument("--journal", required=True)
    r.add_argument("--pr", type=int, required=True)
    r.add_argument("--item", required=True)
    r.add_argument("--round", type=int, required=True)
    r.add_argument("--event", required=True)
    r.add_argument("--head", required=True)
    r.add_argument("--t")
    r.add_argument("--seconds", type=float)
    r.set_defaults(f=cmd_record)
    q = sp.add_parser("report")
    q.add_argument("--repo", default=".")
    q.add_argument("--ref", default="HEAD")
    q.add_argument("--pr-min", type=int, default=0)
    q.add_argument("--pr-max", type=int, default=10 ** 9)
    q.add_argument("--journal")
    q.add_argument("--reviews-dir")
    q.add_argument("--json", action="store_true")
    q.set_defaults(f=cmd_report)
    c = sp.add_parser("compare")
    c.add_argument("--baseline", required=True)
    c.add_argument("--current", required=True)
    c.add_argument("--lower-better", default="wall_h_median,wall_h_p75,merge_commits,twin_only_commits")
    c.set_defaults(f=cmd_compare)
    a = p.parse_args()
    a.f(a)


if __name__ == "__main__":
    main()
