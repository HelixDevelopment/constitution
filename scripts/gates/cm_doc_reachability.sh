#!/usr/bin/env bash
# cm_doc_reachability.sh — CM-DOC-REACHABILITY gate (§11.4.212, §11.4.201, §11.4.273).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.212 makes the main README the canonical entry point for ALL project
# documentation: every in-scope document must be reachable from README.md, directly
# or transitively. A document that no link path from README reaches is an ORPHAN —
# it exists, it may even be correct, and nobody will ever find it.
#
# This gate exists because the absence of it was measured, not theorised: 172 script
# guides landed in one working session across four batches, and 93 of them were
# unreachable. Nothing failed. The reachability check was a VOLUNTARY command
# (`scripts/testing/doc_reachability_report.py --check`) that ran only when a human
# remembered; the §11.4.205 test applies exactly ("if this were documented and nobody
# implemented the hook, would anything catch it?" — answer: no). This is that hook.
#
# ── What it FAILs on ─────────────────────────────────────────────────────────
#   orphans > max_orphans (default 0)
#
# ── What it reports BLIND (exit 2) on, and why that is not a FAIL ────────────
# The defect class this gate must not reproduce is the FALSE-NULL (§11.4.201(6)):
# a broken instrument and a clean corpus both return "orphans=0". So the gate first
# proves the instrument can SEE, and refuses to answer when it cannot:
#
#   documents_in_scope == 0   -> BLIND: an empty corpus is not a clean corpus.
#   documents_reached   == 0  -> BLIND: the start document could not be read, so
#                                "reachable" was never computed.
#
# Both are exit 2, never exit 0. A caller that treats exit 2 as success has
# reintroduced the silent green this gate exists to remove.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/gates/cm_doc_reachability.sh
#   bash scripts/gates/cm_doc_reachability.sh --root /path/to/project
#   bash scripts/gates/cm_doc_reachability.sh --max-orphans 5   # declared ratchet
#   bash scripts/gates/cm_doc_reachability.sh --quiet
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   --root DIR         project root (default: the tree this gate lives in)
#   --max-orphans N    permitted orphan count (default 0, the §11.4.212 state)
#   --quiet            suppress the per-directory breakdown
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout: a human summary, the per-directory orphan breakdown, and a verdict line.
#   exit 0  PASS      every in-scope document is reachable from README
#   exit 1  FAIL      orphans exceed the permitted count
#   exit 2  BLIND     the instrument could not see; NOT compliance, NOT a pass
#   exit 3  USAGE     the root or the instrument is missing (config error)
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None. Read-only: it runs the report tool and reads its JSON. It never writes,
#   never edits a document to make one reachable, and never repairs an orphan —
#   repairing is an authoring act; this gate only refuses to call it done.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   python3 (stdlib only) + scripts/testing/doc_reachability_report.py.
#   The report tool is the ONE reachability implementation (§11.4.28(B): one
#   mechanism, consumed by reference). This gate never re-implements the walk — a
#   second implementation would disagree with the first and neither would be trusted.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.212 README as canonical doc entry point (the anchor)
#   §11.4.201  guards assert the REAL condition; a null needs a control needle
#   §11.4.273  measuring-instrument verification (the control needle)
#   §11.4.57   README tracked-items + status doc-link section
#   §11.4.258  diagram coverage (those docs are in this scope too)
#   scripts/testing/doc_reachability_report.py — the instrument
#   docs/scripts/cm_doc_reachability.md — the companion guide
#   scripts/gates/cm_doc_reachability_mutation_test.sh — the paired §1.1 mutation
set -uo pipefail

GATE="CM-DOC-REACHABILITY"
ANCHOR="11.4.212"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
max_orphans=0
quiet=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)        root="${2:-}"; shift 2 ;;
        --max-orphans) max_orphans="${2:-}"; shift 2 ;;
        --quiet)       quiet=1; shift ;;
        -h|--help)
            sed -n '2,60p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
            exit 0 ;;
        *) echo "usage: $(basename "$0") [--root DIR] [--max-orphans N] [--quiet]" >&2; exit 3 ;;
    esac
done

case "$max_orphans" in
    ''|*[!0-9]*) echo "❌ $GATE: USAGE — --max-orphans must be a non-negative integer (got '$max_orphans')." >&2; exit 3 ;;
esac

if [ ! -d "$root" ]; then
    echo "❌ $GATE: USAGE — root '$root' is not a directory." >&2
    exit 3
fi

tool="$root/scripts/testing/doc_reachability_report.py"
if [ ! -f "$tool" ]; then
    echo "❌ $GATE: USAGE — instrument missing: $tool (this gate consumes it by reference; it does not re-implement the walk)." >&2
    exit 3
fi

command -v python3 >/dev/null 2>&1 || {
    echo "❌ $GATE: USAGE — python3 is required to run the instrument." >&2
    exit 3
}

json="$(python3 "$tool" --check --json --root "$root" 2>/dev/null)"
if [ -z "$json" ]; then
    # The instrument produced nothing at all. Per §11.4.201(4) the conservative
    # default on an unresolvable signal is to refuse, not to pass.
    echo "⚠ $GATE: SKIPPED (exit 2, UNVERIFIED) — the reachability instrument produced no output for root=$root; nothing was measured, so nothing is claimed."
    exit 2
fi

# Field extraction through the instrument's own JSON — never a regex over prose.
read -r in_scope reached edges orphans < <(printf '%s' "$json" | python3 -c '
import json,sys
try:
    d = json.load(sys.stdin)
except Exception:
    print("-1 -1 -1 -1"); raise SystemExit(0)
print(d.get("documents_in_scope", -1),
      d.get("documents_reached", -1),
      d.get("edges_resolved", -1),
      d.get("orphans", -1))
')

if [ "$in_scope" = "-1" ]; then
    echo "⚠ $GATE: SKIPPED (exit 2, UNVERIFIED) — the instrument's output was not parseable JSON; the corpus was not measured."
    exit 2
fi

# ── The control needle (§11.4.273 / §11.4.201(7)(b)) ─────────────────────────
# A null is not evidence until the instrument proves it can see. Both zeros below
# are states in which "orphans=0" would be a blind instrument talking.
if [ "$in_scope" -eq 0 ]; then
    echo "⚠ $GATE: SKIPPED (exit 2, BLIND) — 0 documents in scope under root=$root. An empty corpus and a fully-reachable corpus produce the same 'orphans=0' and MUST NOT look identical (§11.4.201(6))."
    exit 2
fi
if [ "$reached" -eq 0 ]; then
    echo "⚠ $GATE: SKIPPED (exit 2, BLIND) — $in_scope document(s) in scope but 0 reached: the start document (README.md) could not be read, so reachability was never computed."
    exit 2
fi

if [ "$orphans" -gt "$max_orphans" ]; then
    echo "❌ $GATE: FAIL — $orphans orphan document(s) (permitted: $max_orphans) out of $in_scope in scope; $reached reached, $edges edge(s). §$ANCHOR requires every document to be reachable from README.md."
    if [ "$quiet" -eq 0 ]; then
        printf '%s' "$json" | python3 -c '
import json,sys
d = json.load(sys.stdin)
by = d.get("orphans_by_directory") or {}
if by:
    print("   orphans per directory:")
    for k in sorted(by, key=lambda x: (-by[x], x)):
        print("     %5d  %s" % (by[k], k))
paths = d.get("orphan_paths") or []
if paths:
    print("   first %d orphan(s):" % min(15, len(paths)))
    for p in paths[:15]:
        print("     " + p)
    if len(paths) > 15:
        print("     ... and %d more (python3 scripts/testing/doc_reachability_report.py --check --json)" % (len(paths) - 15))
'
    fi
    echo "   remedy: link each orphan from README.md or from a reachable index (and see scripts/testing/propose_orphan_links.py if present)."
    exit 1
fi

echo "✅ $GATE: PASS — $in_scope document(s) in scope, $reached reached from README.md, $orphans orphan(s) (permitted: $max_orphans), $edges edge(s) resolved (root=$root). Control needle: non-empty corpus and a readable start document, so the zero is a measurement and not a blind instrument."
exit 0
