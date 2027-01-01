"""Classify the outcome of one mutant (or control) run of test_fastcycle_r6_mutations.sh (§11.4.3 / §11.4.69).

CAUGHT   -- the oracle test failed (rc != 0, a timeout included) AND printed the wanted `NOT ok ...` line.
SKIPPED  -- the oracle could not observe the mutant on this host.  ALL must hold:
            * rc == 0 (the oracle did not fail, time out or crash on anything: an unexplained failure never excuses);
            * no `NOT ok <want>` line and no `ok <want>` cell RAN for the wanted cell (a cell that ran and passed on the
              mutant is evidence the mutant survives, whatever else was skipped);
            * the oracle printed its own `SKIP [<cell>] ... [reason=<code>]` line for the wanted cell, <code> in the
              closed topology set (HOST_REASONS);
            * the UNMUTATED replica skips exactly the same cells (the mutant did not cause its own skip).
SURVIVED -- everything else.

The cell of a SKIP/ok line is its leading `[name]` group (combined groups such as `[R12WALK-f755/-f1777/-fmid]`,
`[R14LOCK-preplant / R14LOCK-nohome]` and globs such as `[R14ACL-*]` are expanded) plus, when the wanted cell names
text after its group, that text up to the first `:`.  The skip is derived from the oracle's own marker, never an id list.
"""
import fnmatch
import re

HOST_REASONS = ("topology_unsupported", "hardware_not_present")
_REASON = re.compile(r"\[reason=([a-z_]+)\]\s*$")
_CELL = re.compile(r"\[([^\]]*)\]\s*(.*)$")


def _names(group):
    parts = [p.strip() for p in group.split("/")]
    base = parts[0].split("-", 1)[0] if parts and parts[0] else ""
    out = []
    for p in parts:
        if p.startswith("-") and base:
            p = base + p
        if p:
            out.append(p)
    return out


def parse_cell(text):
    """`[a/-b] rest: more` -> (names, rest) or None."""
    m = _CELL.match(text)
    if not m:
        return None
    rest = m.group(2).split(":", 1)[0]
    rest = _REASON.sub("", rest).strip()
    return tuple(_names(m.group(1))), rest


def oracle_tag(want, prefixes=("NOT ok ", "ok ")):
    """`NOT ok <cell>` / `ok <cell>` -> `<cell>` (None when it has neither form)."""
    for pre in prefixes:
        if want.startswith(pre) and len(want) > len(pre):
            return want[len(pre):]
    return None


def _matches(cell, want_cell):
    names, rest = cell
    wnames, wrest = want_cell
    if wrest and rest != wrest:
        return False
    return any(fnmatch.fnmatchcase(w, n) for w in wnames for n in names)


def _skips(lines, want_cell):
    """The closed-reason SKIP cells of `lines` that cover the wanted cell -> frozenset of (names, rest, reason)."""
    found = set()
    for l in lines:
        if not l.startswith("SKIP "):
            continue
        r = _REASON.search(l)
        c = parse_cell(l[5:])
        if r and r.group(1) in HOST_REASONS and c and _matches(c, want_cell):
            found.add((c[0], c[1], r.group(1)))
    return frozenset(found)


def _ran(lines, want_cell):
    for l in lines:
        if l.startswith("ok ") or l.startswith("NOT ok "):
            c = parse_cell(l[3:] if l.startswith("ok ") else l[7:])
            if c and _matches(c, want_cell):
                return True
    return False


def classify(rc, out, want, baseline_fn=None):
    """-> ("CAUGHT", line) | ("SKIPPED", reason_code) | ("SURVIVED", None).

    baseline_fn: callable -> (rc, out) of the UNMUTATED replica for the same test/env; without it nothing is excused."""
    lines = out.splitlines()
    hit = [l for l in lines if l.startswith(want)]
    if rc != 0 and hit:
        return "CAUGHT", hit[0]
    if rc != 0 or hit or baseline_fn is None:
        return "SURVIVED", None
    tag = oracle_tag(want, ("NOT ok ",))        # a mutant's wanted line is always a failure line
    wc = parse_cell(tag) if tag else None
    if not wc or _ran(lines, wc):
        return "SURVIVED", None
    sk = _skips(lines, wc)
    if not sk:
        return "SURVIVED", None
    brc, bout = baseline_fn()
    if brc != 0 or _skips(bout.splitlines(), wc) != sk:
        return "SURVIVED", None
    return "SKIPPED", sorted(x[2] for x in sk)[0]


def classify_control(rc, out, want):
    """A control (UNMUTATED replica): -> "OK" | "SKIPPED" (the wanted cell skipped with a closed reason) | "FAIL"."""
    lines = out.splitlines()
    if rc == 0 and any(l.startswith(want) for l in lines):
        return "OK"
    tag = oracle_tag(want, ("ok ",))            # a control's wanted line is always a pass line
    wc = parse_cell(tag) if tag else None
    if rc == 0 and wc and not _ran(lines, wc) and _skips(lines, wc):
        return "SKIPPED"
    return "FAIL"


def mutant_outcome(mid, test, want, rc, out, baseline_fn):
    """The runner's per-mutant glue: -> (kind, ok, message); kind in CAUGHT / SKIPPED / SURVIVED; ok counts as pass."""
    verdict, detail = classify(rc, out, want, baseline_fn)
    if verdict == "CAUGHT":
        return verdict, True, "%s CAUGHT by %s: %s" % (mid, test, detail[:160])
    if verdict == "SKIPPED":
        return verdict, None, ("SKIPPED(host-topology: %s) %s: the oracle cell %r of %s was skipped by this host, so the mutant "
                               "could not be observed here (rc=%s; not counted as caught, not counted as a survivor)"
                               % (detail, mid, want[7:], test, rc))
    return verdict, False, "%s SURVIVED %s (rc=%s, no line starting %r)" % (mid, test, rc, want)


def control_outcome(cid, test, want, rc, out):
    """-> (kind, ok, message) for a control; kind OK / SKIPPED / FAIL."""
    v = classify_control(rc, out, want)
    if v == "SKIPPED":
        return v, None, ("SKIPPED(host-topology) %s: the control cell of %s (%s) was skipped by this host with a closed "
                         "reason (rc=%s)" % (cid, test, want, rc))
    return v, v == "OK", "%s: the UNMUTATED replica passes %s (%s) rc=%s" % (cid, test, want, rc)


def exit_code(passed, failed, skipped):
    """1 on any failure; 77 (honest skip) when nothing but skips remain; else 0."""
    if failed:
        return 1
    return 77 if passed == 0 and skipped else 0


if __name__ == "__main__":      # `python3 -I r6_host_skip.py` prints the closed reason set (a load check used by the test)
    print("r6_host_skip closed reasons: " + " ".join(HOST_REASONS))
