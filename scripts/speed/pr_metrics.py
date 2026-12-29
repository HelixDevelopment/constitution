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
unreadable or malformed input, or a lower-better key missing from the current report (never a pass).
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
    if a.seconds is not None and a.seconds < 0:
        die("seconds must be >= 0")
    jpath = os.path.realpath(a.journal)
    jdir = os.path.dirname(jpath)
    if ".git" in jpath.split(os.sep):
        die("journal %s is under a .git directory" % jpath)
    anc = jdir
    while anc and not os.path.isdir(anc) and os.path.dirname(anc) != anc:
        anc = os.path.dirname(anc)  # nearest existing ancestor of the TARGET directory
    top = toplevel(anc)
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
            if not isinstance(r, dict):
                die("journal line %d is not an object" % n)
            if r.get("event") not in EVENTS:
                die("journal line %d has an event outside the closed set" % n)
            if not isinstance(r.get("pr"), int) or isinstance(r.get("pr"), bool):
                die("journal line %d: pr missing or not an integer" % n)
            if not isinstance(r.get("round"), int) or isinstance(r.get("round"), bool):
                die("journal line %d: round missing or not an integer" % n)
            if not isinstance(r.get("t"), str):
                die("journal line %d: t missing" % n)
            parse_t(r["t"])
            if r["event"] == "queue_wait":
                sec = r.get("seconds")
                if not isinstance(sec, (int, float)) or isinstance(sec, bool) or sec < 0:
                    die("journal line %d: queue_wait needs seconds >= 0" % n)
            rows.append(r)
    return rows


def journal_durations(rows, pr):
    """Hours per kind for one PR; UNKNOWN when no complete pair / no event exists."""
    out = {}
    mine = [r for r in rows if r["pr"] == pr]
    for kind, (s, e) in PAIRS.items():
        total, found, unpaired = 0.0, False, 0
        for rd in sorted({r["round"] for r in mine}):
            # walk the round's events in time order; an end pairs with the latest open start
            evs = sorted(((parse_t(r["t"]), 0 if r["event"] == s else 1)
                         for r in mine if r["round"] == rd and r["event"] in (s, e)),
                         key=lambda x: x[0])  # time only: ties keep journal order (back-to-back runs)
            open_t = None
            for t, is_end in evs:
                if not is_end:
                    unpaired += 1 if open_t is not None else 0  # an earlier start never ended
                    open_t = t
                elif open_t is None:
                    unpaired += 1  # an end with no start
                else:
                    total += (t - open_t).total_seconds()
                    found, open_t = True, None
            unpaired += 1 if open_t is not None else 0
        out[kind + "_h"] = round(total / 3600, 2) if found else UNKNOWN
        out[kind + "_unpaired"] = unpaired
    q = [r["seconds"] for r in mine if r["event"] == "queue_wait"]
    out["queue_h"] = round(sum(q) / 3600, 2) if q else UNKNOWN
    return out


def review_rounds(reviews_dir, pr):
    d = os.path.join(reviews_dir, "pr%d" % pr)
    if not os.path.isdir(d):
        return UNKNOWN, UNKNOWN, UNKNOWN
    files = sorted(f for f in os.listdir(d) if re.fullmatch(r"report.*\.md", f))
    nogo = unparsed = 0
    for f in files:
        with open(os.path.join(d, f), encoding="utf-8", errors="replace") as fh:
            m = VERDICT_RE.search(fh.read())
        if m is None:
            unparsed += 1
        elif m.group(1).upper() == "NO-GO":
            nogo += 1
    return len(files), nogo, unparsed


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
            files = [f for f in git(repo, "show", "--format=", "--name-only", "-z", ch).split("\0") if f]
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
            rr, ng, up = review_rounds(a.reviews_dir, n)
            entry["review_rounds"], entry["review_no_go"], entry["review_unparsed"] = rr, ng, up
        per[str(n)] = entry
    summary = dict(tot, merged_prs=len(per), prs_with_base_merge=prs_with_merge,
                   wall_h_median=med(walls), wall_h_p75=p75(walls))
    if a.reviews_dir:
        known = [v for v in per.values() if v["review_rounds"] != UNKNOWN]
        summary["review_reports"] = sum(v["review_rounds"] for v in known) if known else UNKNOWN
        summary["review_no_go"] = sum(v["review_no_go"] for v in known) if known else UNKNOWN
        summary["review_unparsed"] = sum(v["review_unparsed"] for v in known) if known else UNKNOWN
        summary["review_prs_with_folder"] = len(known)
        summary["review_prs_without_folder"] = len(per) - len(known)
    for kind in ("precheck", "review", "fix", "harness", "queue"):
        vals = [v[kind + "_h"] for v in per.values() if v[kind + "_h"] != UNKNOWN]
        summary[kind + "_h_total"] = round(sum(vals), 2) if vals else UNKNOWN
        summary[kind + "_prs_with_data"] = len(vals)
    summary["unpaired_events"] = sum(v.get(k + "_unpaired", 0) for v in per.values() for k in PAIRS)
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


META_KEYS = ("schema", "name", "frozen", "pr_range", "source_ref", "source_hashes")
DEFAULT_LOWER = ("wall_h_median", "wall_h_p75", "merge_commits", "twin_only_commits")


def cmd_compare(a):
    try:
        base = json.load(open(a.baseline, encoding="utf-8"))
        cur = json.load(open(a.current, encoding="utf-8"))
    except Exception as e:
        die("cannot read inputs: %s" % e)
    if not isinstance(base, dict) or not isinstance(cur, dict):
        die("BLIND: baseline and current report must be JSON objects")
    vals = base.get("values")
    if not isinstance(vals, dict) or not vals:
        die("BLIND: baseline has no values")
    meta = {k: base.get(k) for k in META_KEYS}
    if (canon_sha(vals) != base.get("values_sha256") or canon_sha(meta) != base.get("meta_sha256")
            or ("quoted_sha256" in base
                and ("quoted" not in base or canon_sha(base["quoted"]) != base.get("quoted_sha256")))):
        print("pr_metrics: baseline does not match its recorded sha256 (edited)", file=sys.stderr)
        sys.exit(1)
    numeric = {k for k, v in vals.items() if isinstance(v, (int, float)) and not isinstance(v, bool)}
    if a.lower_better is None:
        lower = [k for k in DEFAULT_LOWER if k in numeric]
    else:
        lower = [k for k in a.lower_better.split(",") if k]
        bad = [k for k in lower if k not in numeric]
        if bad:
            die("--lower-better names not numeric baseline values: %s" % ", ".join(bad))
    if not lower:
        die("BLIND: no lower-better key to compare")
    cs = cur.get("summary", cur)
    if not isinstance(cs, dict):
        die("BLIND: current report has no summary object")
    worse, blind = False, False
    for k in sorted(vals):
        b, c = vals[k], cs.get(k, UNKNOWN)
        if k not in numeric:
            continue
        if c == UNKNOWN or not isinstance(c, (int, float)) or isinstance(c, bool):
            print("%-26s baseline=%s current=UNKNOWN" % (k, b))
            blind = blind or k in lower
            continue
        d = c - b
        flag = ""
        if k in lower and d > 0:
            flag, worse = "  WORSE", True
        print("%-26s baseline=%s current=%s delta=%+g%s" % (k, b, c, d, flag))
    if blind:
        print("pr_metrics: BLIND: a lower-better key is UNKNOWN in the current report", file=sys.stderr)
        sys.exit(2)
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
    c.add_argument("--lower-better", default=None,
                   help="comma list of baseline keys where an increase is a regression (default: %s)" % ",".join(DEFAULT_LOWER))
    c.set_defaults(f=cmd_compare)
    a = p.parse_args()
    a.f(a)


if __name__ == "__main__":
    main()
