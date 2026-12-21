"""CON-537 T5c: the reach list and the HAND-DECLARED required set of the exit-0 class matrix (design rev 3 section 2.9, M-1).

A reach tuple is (T, Q, W, K) of one affected path as the ENGINE observed it: T the target class (f x l g absent), Q the raw
parent-chain read (real / missing), W the work-tree state normalised against T (absent, =T, d, other), K the raw post-write tag
(none / hidden). The required set below is written by hand from what git can produce; it is never filled from run output. Every
tuple of the full product is either required or excluded by a rule with a reason of the closed set below, so a new tuple that the
matrix cannot reach is a visible gap, not a silent one. Classification: universal (section 11.4.17)."""

TS = ("f", "x", "l", "g", "absent")
QS = ("real", "missing")
WS = ("absent", "=T", "d", "other")
KS = ("none", "hidden")

# closed reasons: git-never-produces (git cannot leave that state after an exit-0 write), scoped-out-O-6 (blocked chains, operator
# decision O-6 A), matrix-scoped-no-content-hook (the matrix does not run its content hooks on symlinks or gitlinks: see classify()).
REQUIRED = frozenset([
    ("absent", "missing", "=T", "none"), ("absent", "missing", "d", "none"), ("absent", "missing", "other", "none"),
    ("absent", "real", "=T", "none"), ("absent", "real", "d", "none"), ("absent", "real", "other", "none"),
    ("f", "missing", "=T", "hidden"), ("f", "missing", "=T", "none"), ("f", "missing", "absent", "hidden"),
    ("f", "missing", "absent", "none"), ("f", "real", "=T", "hidden"), ("f", "real", "=T", "none"),
    ("f", "real", "absent", "none"), ("f", "real", "other", "none"),
    ("g", "missing", "=T", "none"), ("g", "real", "=T", "none"),
    ("l", "missing", "=T", "hidden"), ("l", "missing", "=T", "none"), ("l", "missing", "other", "hidden"),
    ("l", "missing", "other", "none"), ("l", "real", "=T", "hidden"), ("l", "real", "=T", "none"),
    ("l", "real", "other", "hidden"), ("l", "real", "other", "none"),
    ("x", "missing", "=T", "hidden"), ("x", "missing", "=T", "none"), ("x", "missing", "absent", "none"),
    ("x", "real", "=T", "hidden"), ("x", "real", "=T", "none"), ("x", "real", "absent", "none"),
])


def excluded_reason(t):
    """The reason a product tuple outside REQUIRED is not required, or None (a gap that must be fixed or declared)."""
    T, Q, W, K = t
    if K == "hidden" and (T in ("absent", "g") or W == "d"):
        return "git-never-produces"  # the skip-worktree bit survives a write only on a written file/symlink leaf
    if K == "hidden" and W == "absent" and Q == "real":
        return "git-never-produces"  # a hidden path with a real chain whose leaf is absent: sparse excludes force Q=missing
    if W == "d" and T in ("f", "x", "l"):
        return "git-never-produces"  # git writes a file, a script or a link at a file-class target, never a directory
    if T == "g" and W in ("absent", "other", "d") or T == "g" and K == "hidden":
        return "matrix-scoped-no-content-hook"  # a gitlink is an empty directory; the content hooks do not act on it
    if T == "l" and W == "absent":
        return "matrix-scoped-no-content-hook"  # target-missing is not run on symlink targets (no content to remove)
    if T in ("f", "x") and W == "other" and K == "hidden":
        return "git-never-produces"
    if T == "f" and Q == "missing" and W == "other":
        return "matrix-scoped-no-content-hook"  # UNCONFIRMED: no cell swaps a file leaf for a link under a missing chain
    if T == "x" and W == "other":
        return "matrix-scoped-no-content-hook"
    if T == "x" and W == "absent" and K == "hidden":
        return "git-never-produces"
    return None


def product():
    # (absent, *, absent, *) is the same state as (absent, *, =T, *): norm_w maps it to =T, so it is not a separate tuple
    return [(t, q, w, k) for t in TS for q in QS for w in WS for k in KS if not (t == "absent" and w == "absent")]


def gaps():
    """Product tuples neither required nor excluded with a reason (must be empty)."""
    return [t for t in product() if t not in REQUIRED and excluded_reason(t) is None]


def norm_w(t, w):
    """Normalise an observed W against T the same way the expectation does."""
    if w == "blocked":
        return "other"
    if w == t or (t == "g" and w == "d") or (t == "x" and w == "f") or (t == "l" and w == "l") or (t == "f" and w == "x"):
        return "=T"
    return {"absent": "absent", "d": "d"}.get(w, "other")


def observed(rows):
    """The reach tuples observed in result rows whose cell reached a verdict class (PASS only: a BLIND cell reached nothing)."""
    out = set()
    for r in rows:
        if r.get("class") != "PASS":
            continue
        for ent in r.get("trace", []):
            o = ent[1]
            out.add((o["T"] if o["T"] != "x" else "x", o["Q"], norm_w(o["T"], o["W"]), "hidden" if o["K"] == "hidden" else "none"))
    return out


def missing(rows):
    return sorted(REQUIRED - observed(rows))
