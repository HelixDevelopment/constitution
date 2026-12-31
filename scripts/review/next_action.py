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
from typing import NoReturn
from datetime import datetime, timezone

# event -> (action, text). Keys are the closed S0 event set; parity_done is handled as closed.
ACTIONS = {
    "first_commit":    ("run-precheck", "run scripts/review/precheck.sh on the head"),
    "precheck_start":  ("wait-precheck", "precheck is running; work the next PR, then re-check"),
    "precheck_end":    ("dispatch-review", "if receipt GREEN dispatch review, else fix"),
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


def die(msg: str) -> NoReturn:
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
    try:
        with open(path, encoding="utf-8") as f:
            lines = list(enumerate(f, 1))
    except (OSError, UnicodeError) as e:
        die("journal %s unreadable: %s" % (path, e))
    for n, line in lines:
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
        if r["round"] < 0:
            die("journal line %d: negative round" % n)
        if r["event"] not in ACTIONS and r["event"] != CLOSED:
            die("journal line %d: event %r has no defined action" % (n, r["event"]))
        try:
            json.dumps(r, ensure_ascii=False).encode("utf-8")
        except UnicodeEncodeError:
            die("journal line %d holds invalid text (lone surrogate)" % n)
        r["_ts"] = parse_t(r["t"])
        r["_n"] = n
        rows.append(r)
    if not rows:
        die("journal %s holds no events" % path)
    return rows


def sort_key(r):
    return (r["round"], r["_ts"], r["_n"])


def states(rows):
    best = {}
    for r in rows:
        cur = best.get(r["pr"])
        if cur is None or sort_key(r) > sort_key(cur):
            best[r["pr"]] = r
    return best


def has_git_entry(path):
    d = path
    while True:
        if os.path.lexists(os.path.join(d, ".git")):
            return True
        up = os.path.dirname(d)
        if up == d:
            return False
        d = up


def toplevel(path):
    """Return the work-tree root holding path, or None only when git says 'not a git repository'
    and no ancestor has a .git entry. Any other git failure is BLIND (never read as 'no tree')."""
    anc = path
    while anc and not os.path.isdir(anc) and os.path.dirname(anc) != anc:
        anc = os.path.dirname(anc)
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env["LC_ALL"] = "C"
    try:
        r = subprocess.run(["git", "-C", anc, "rev-parse", "--show-toplevel"],
                           capture_output=True, env=env)
    except OSError as e:
        die("cannot run git to check the claims dir: %s" % e)
    if r.returncode == 0:
        return os.path.realpath(os.fsdecode(r.stdout).rstrip("\n"))
    err = r.stderr.decode("utf-8", "replace").strip()
    if r.returncode == 128 and "not a git repository" in err and not has_git_entry(anc):
        return None
    die("git cannot tell whether the claims dir is in a work tree (rc %d): %s" % (r.returncode, err[:200]))


def field(v):
    """One output token: whitespace runs become '_', None or blank becomes UNKNOWN."""
    t = "_".join(str(v).split()) if v is not None else ""
    return t or "UNKNOWN"


def claim(cdir, r, owner):
    real = os.path.realpath(cdir)
    if ".git" in real.split(os.sep):
        die("claims dir %s is under a .git directory" % real)
    top = toplevel(real)
    if top and (real == top or real.startswith(top + os.sep)):
        die("claims dir %s is inside a git work tree" % real)
    try:
        os.makedirs(real, exist_ok=True)
    except OSError as e:
        die("claims dir %s unusable: %s" % (real, e))
    state = "%d|%d|%s|%s|%s" % (r["pr"], r["round"], r["event"], r["t"], r.get("head", ""))
    name = hashlib.sha256(state.encode()).hexdigest()[:32]
    path = os.path.join(real, name)
    try:
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    except FileExistsError:
        try:
            with open(path, encoding="utf-8") as f:
                return False, str(json.load(f).get("owner", "UNKNOWN")), None
        except (OSError, ValueError, AttributeError):
            return False, "UNKNOWN", None
    except OSError as e:
        die("claim file in %s not creatable: %s" % (real, e))
    try:
        with os.fdopen(fd, "w") as f:
            f.write(json.dumps({"owner": owner, "state": state}) + "\n")
    except OSError as e:
        try:
            os.unlink(path)  # N2-write
        except OSError:
            pass
        die("claim file %s not writable: %s" % (path, e))
    return True, owner, path


def main():
    ap = argparse.ArgumentParser(description=(__doc__ or "").split("\n")[0])
    ap.add_argument("--journal", required=True)
    ap.add_argument("--pr", type=int)
    ap.add_argument("--claim", action="store_true")
    ap.add_argument("--claims-dir")
    ap.add_argument("--owner")
    a = ap.parse_args()
    if a.claim and not (a.claims_dir and a.owner and a.owner.strip()):
        die("--claim needs --claims-dir and --owner")
    best = states(load(a.journal))
    if a.pr is not None and a.pr not in best:
        die("no events for PR %d" % a.pr)
    todo = []
    cpath = None
    for pr in sorted(best):
        if a.pr is not None and pr != a.pr:
            continue
        r = best[pr]
        if r["event"] == CLOSED:
            continue
        todo.append(r)
    # every selected PR is validated above; only now claim, printing each line as its claim succeeds
    for r in todo:
        act, text = ACTIONS[r["event"]]
        item = field(r.get("item"))
        line = "pr=%d item=%s round=%d event=%s action=%s %s" % (
            r["pr"], item, r["round"], r["event"], act, text)
        if a.claim:
            won, holder, cpath = claim(a.claims_dir, r, a.owner)
            line += " claimed=%s owner=%s" % ("yes" if won else "no", field(holder))
        try:
            print(line, flush=True)
        except (OSError, UnicodeError) as e:
            # the caller never saw this line: a claim made for it must not be left behind
            if a.claim and cpath:
                try:
                    os.unlink(cpath)  # N2-print
                except OSError:
                    pass
            try:
                os.dup2(os.open(os.devnull, os.O_WRONLY), 1)  # no second failure at interpreter exit
            except OSError:
                pass
            die("cannot write the action line: %s" % e)

if __name__ == "__main__":
    main()
