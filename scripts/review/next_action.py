#!/usr/bin/env python3
"""scripts/review/next_action.py -- print exactly ONE next action per open PR (WP-S11).

Reads the append-only PR journal written by scripts/speed/pr_metrics.py (S0 events) and prints,
for each open PR, the action that follows from its latest event. Nothing is guessed:
  * the state is the latest event of the PR's highest round (time, then file order);
  * an event with no entry in ACTIONS, an unreadable or malformed journal, or an empty journal
    is BLIND (exit 2): no action is printed for it;
  * a PR whose latest event is parity_done is closed and prints nothing.
--claim records a claim for (pr, round, event, time) with an exclusive file create, so of any
number of concurrent callers exactly one gets claimed=yes for that state; the claims directory
must be outside any git work tree. The printer never modifies the journal.
Exit codes: 0 ok (possibly nothing open), 2 BLIND / usage / unreadable input (never a pass).
"""
import argparse, hashlib, json, os, subprocess, sys
from datetime import datetime, timezone

# event -> (action, text). Keys are the closed S0 event set; parity_done is handled as closed.
ACTIONS = {
    "first_commit":    ("run-precheck", "run scripts/review/precheck.sh on the head"),
    "precheck_start":  ("wait-precheck", "precheck is running; work the next PR, then re-check"),
    "precheck_end":    ("dispatch-review", "dispatch the independent review for the head"),
    "review_dispatch": ("wait-review-start", "review dispatched; confirm the reviewer started"),
    "review_start":    ("wait-review", "review running; work the next PR, then re-check"),
    "review_end":      ("read-verdict", "read the review report verdict; NO-GO -> fix, GO -> merge steps"),
    "fix_start":       ("wait-fix", "fix in progress; work the next PR, then re-check"),
    "fix_end":         ("run-precheck", "fix done; run precheck on the new head"),
    "harness_start":   ("wait-harness", "harness running; work the next PR, then re-check"),
    "harness_end":     ("read-harness-result", "read the harness result and record it on the item"),
    "queue_wait":      ("wait-queue", "queued behind another job; re-check after the wait"),
    "base_merge":      ("run-precheck", "base merged; run precheck on the new head"),
    "merged":          ("verify-upstream-parity", "verify the merged tip on every upstream"),
    "reopened":        ("start-fix", "reopened; reproduce and start the fix round"),
}
CLOSED = "parity_done"


def die(msg):
    print("next_action: BLIND: " + msg, file=sys.stderr)
    sys.exit(2)


def parse_t(s):
    try:
        d = datetime.fromisoformat(s.replace("Z", "+00:00"))
    except Exception:
        die("bad timestamp %r" % (s,))
    return d if d.tzinfo else d.replace(tzinfo=timezone.utc)


def load(path):
    if not os.path.isfile(path):
        die("journal %s unreadable" % path)
    rows = []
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
            for k, ty in (("pr", int), ("round", int), ("t", str), ("event", str)):
                if not isinstance(r.get(k), ty) or isinstance(r.get(k), bool):
                    die("journal line %d: %s missing or wrong type" % (n, k))
            r["_ts"] = parse_t(r["t"])
            r["_n"] = n
            rows.append(r)
    if not rows:
        die("journal %s holds no events" % path)
    return rows


def states(rows):
    best = {}
    for r in rows:
        cur = best.get(r["pr"])
        key = (r["round"], r["_ts"], r["_n"])
        if cur is None or key > (cur["round"], cur["_ts"], cur["_n"]):
            best[r["pr"]] = r
    return best


def toplevel(path):
    anc = path
    while anc and not os.path.isdir(anc) and os.path.dirname(anc) != anc:
        anc = os.path.dirname(anc)
    r = subprocess.run(["git", "-C", anc, "rev-parse", "--show-toplevel"], capture_output=True, text=True)
    return os.path.realpath(r.stdout.strip()) if r.returncode == 0 else None


def claim(cdir, r, owner):
    real = os.path.realpath(cdir)
    top = toplevel(real)
    if top and (real == top or real.startswith(top + os.sep)):
        die("claims dir %s is inside a git work tree" % real)
    os.makedirs(real, exist_ok=True)
    state = "%d|%d|%s|%s|%s" % (r["pr"], r["round"], r["event"], r["t"], r.get("head", ""))
    name = hashlib.sha256(state.encode()).hexdigest()[:32]
    try:
        fd = os.open(os.path.join(real, name), os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    except FileExistsError:
        return False
    with os.fdopen(fd, "w") as f:
        f.write(json.dumps({"owner": owner, "state": state}) + "\n")
    return True


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--journal", required=True)
    ap.add_argument("--pr", type=int)
    ap.add_argument("--claim", action="store_true")
    ap.add_argument("--claims-dir")
    ap.add_argument("--owner")
    a = ap.parse_args()
    if a.claim and not (a.claims_dir and a.owner):
        die("--claim needs --claims-dir and --owner")
    best = states(load(a.journal))
    if a.pr is not None and a.pr not in best:
        die("no events for PR %d" % a.pr)
    out = []
    for pr in sorted(best):
        if a.pr is not None and pr != a.pr:
            continue
        r = best[pr]
        if r["event"] == CLOSED:
            continue
        if r["event"] not in ACTIONS:
            die("PR %d: event %r has no defined action" % (pr, r["event"]))
        act, text = ACTIONS[r["event"]]
        line = "pr=%d item=%s round=%d event=%s action=%s %s" % (
            pr, r.get("item", "UNKNOWN"), r["round"], r["event"], act, text)
        if a.claim:
            line += " claimed=%s owner=%s" % ("yes" if claim(a.claims_dir, r, a.owner) else "no", a.owner)
        out.append(line)
    if out:
        print("\n".join(out))


if __name__ == "__main__":
    main()
