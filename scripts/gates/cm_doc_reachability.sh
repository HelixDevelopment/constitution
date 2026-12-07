#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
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
#   bash scripts/gates/cm_doc_reachability.sh                        # measure this repo
#   bash scripts/gates/cm_doc_reachability.sh --root /path/to/project # measure ANY tree
#   bash scripts/gates/cm_doc_reachability.sh --max-orphans 5   # declared ratchet
#   bash scripts/gates/cm_doc_reachability.sh --quiet
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   --root DIR         the tree to MEASURE (default: the tree this gate lives in)
#   --max-orphans N    permitted orphan count (default 0, the §11.4.212 state)
#   --quiet            suppress the per-directory breakdown
#
#   --root NAMES THE TREE TO MEASURE. The INSTRUMENT is never taken from --root: it is
#   always resolved from beside this gate (../testing/doc_reachability_report.py), i.e.
#   from the repo that OWNS the gate. Resolving the instrument under --root was a real
#   defect (measured 2026-11-26 against the consumer /mnt/DATA1TB/projects/llm_catalog):
#   consumers have no scripts/testing/, so `--root <consumer>` died with exit 3 and — far
#   worse — a bare run silently PASSED while measuring the CONSTITUTION, which is a green
#   verdict about a tree nobody asked about. Both paths are gone. See "Measured tree".
#
# ── Measured tree (the anti-silent-substitution contract) ────────────────────
#   Every verdict — PASS, FAIL, BLIND, SKIPPED — names the ABSOLUTE tree it measured and
#   how that tree was chosen, so a reader can never mistake which corpus produced the
#   number. When --root is absent and this gate is installed inside a parent project (as
#   a submodule, the normal consumer shape), a loud WARNING states that the CONSTITUTION
#   was measured and prints the exact command to measure the parent instead. A run that
#   cannot measure the requested tree REFUSES; it never falls back to a different tree.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout: the measured tree, a human summary, the per-directory orphan breakdown, and
#   a verdict line.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   exit 0  PASS        the MEASURED tree has no unreachable in-scope document
#   exit 1  FAIL        orphans exceed --max-orphans in the MEASURED tree
#   exit 2  BLIND       the instrument could not see (0 in scope, or 0 reached);
#                       NOT compliance, NOT a pass (§11.4.201(6))
#   exit 2  UNVERIFIED  the instrument produced no output or unparseable JSON
#   exit 3  USAGE       bad argument, --root is not a directory, python3 missing, or
#                       THIS GATE's own instrument is missing (config error about the
#                       gate, never about the measured tree)
#   0/2/3 as above are exactly what --help prints; callers MUST treat 2 and 3 as "not
#   verified", never as success.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only with respect to every measured tree: it runs the report tool and reads
#   its JSON. It never writes, never edits a document to make one reachable, and never
#   repairs an orphan — repairing is an authoring act; this gate only refuses to call it
#   done. The one file it creates is a mktemp'd stderr capture, removed before exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   python3 (stdlib only) + the instrument shipped beside this gate:
#   <gate-repo>/scripts/testing/doc_reachability_report.py.
#   The report tool is the ONE reachability implementation (§11.4.28(B): one
#   mechanism, consumed by reference). This gate never re-implements the walk — a
#   second implementation would disagree with the first and neither would be trusted.
#   The measured tree needs NO copy of the instrument: the tool accepts --root and
#   walks any project shape, which is why the instrument is resolved from the gate's
#   own repo and --root is free to name an arbitrary consumer.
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
# `gate_repo` owns the INSTRUMENT. `root` is the tree to MEASURE. They are different
# things and conflating them was the defect this file now guards against.
gate_repo="$(cd "$here/../.." && pwd)"
root="$gate_repo"
root_given=0
max_orphans=0
quiet=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)        root="${2:-}"; root_given=1; shift 2 ;;
        --max-orphans) max_orphans="${2:-}"; shift 2 ;;
        --quiet)       quiet=1; shift ;;
        -h|--help)
            # Print the WHOLE documentation block, never a fixed line range: a truncated
            # help is a lie about the exit codes (the previous `sed -n '2,60p'` cut the
            # exit-code table off entirely).
            awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; seen=1; next }
                 NR>1 && /^$/ { if (seen) exit; next }
                 NR>1 { exit }' "${BASH_SOURCE[0]}"
            exit 0 ;;
        *) echo "usage: $(basename "$0") [--root DIR] [--max-orphans N] [--quiet]" >&2; exit 3 ;;
    esac
done

case "$max_orphans" in
    ''|*[!0-9]*) echo "❌ $GATE: USAGE — --max-orphans must be a non-negative integer (got '$max_orphans')." >&2; exit 3 ;;
esac

if [ ! -d "$root" ]; then
    echo "❌ $GATE: USAGE — the tree to measure '$root' is not a directory; nothing was measured." >&2
    exit 3
fi
# Resolve the measured tree to an absolute path ONCE, so every message below names the
# same identity and no relative path can be misread as a different tree.
root="$(cd "$root" && pwd)" || {
    echo "❌ $GATE: USAGE — the tree to measure was given but cannot be entered; nothing was measured." >&2
    exit 3
}

# The instrument comes from the repo that OWNS this gate — NEVER from --root. That is
# the fix: the measured tree is a consumer, and consumers do not ship this tool.
tool="$gate_repo/scripts/testing/doc_reachability_report.py"
if [ ! -f "$tool" ]; then
    echo "❌ $GATE: USAGE — this gate's own instrument is missing: $tool (the gate consumes it by reference and does not re-implement the walk). The measured tree was NOT examined." >&2
    exit 3
fi

command -v python3 >/dev/null 2>&1 || {
    echo "❌ $GATE: USAGE — python3 is required to run the instrument; nothing was measured." >&2
    exit 3
}

# ── The anti-silent-substitution statement ───────────────────────────────────
# Say, unconditionally and before any verdict, WHICH tree is being measured and how it
# was chosen. Then, for the normal consumer shape (this gate installed as a submodule of
# a parent project), say out loud that the parent is NOT what got measured — the previous
# behaviour was to measure the constitution and print a green with no such warning.
if [ "$root_given" -eq 1 ]; then
    echo "$GATE: measuring root=$root (selected by --root)"
else
    echo "$GATE: measuring root=$root (default: the tree that owns this gate)"
    # The consumer shape is this gate installed as a submodule of a parent project
    # (`<proj>/constitution` or `<proj>/submodules/constitution`). Walk up for the
    # ENCLOSING repository and, when there is one, state plainly that it is NOT what
    # was measured. This is the line whose absence made a bare run look like the
    # consumer had passed.
    probe="$root"
    hops=0
    while [ "$hops" -lt 5 ]; do
        probe="$(cd "$probe/.." 2>/dev/null && pwd || true)"
        [ -n "$probe" ] || break
        if [ -e "$probe/.git" ]; then
            echo "⚠ $GATE: WARNING — this gate is installed inside the project at $probe, and the tree measured above is NOT that project."
            echo "   To measure $probe instead: bash $gate_repo/scripts/gates/$(basename "${BASH_SOURCE[0]}") --root $probe"
            break
        fi
        hops=$((hops + 1))
    done
fi

# One mktemp'd stderr capture so the instrument's OWN diagnosis reaches the caller
# instead of being swallowed. Removed on every exit path.
errlog="$(mktemp "${TMPDIR:-/tmp}/cmdocrch_err.XXXXXX")" || {
    echo "❌ $GATE: USAGE — mktemp failed, so the instrument's diagnosis cannot be captured; nothing was measured." >&2
    exit 3
}
trap 'rm -f -- "$errlog"' EXIT

json="$(python3 "$tool" --check --json --root "$root" 2>"$errlog")"
tool_rc=$?
if [ -z "$json" ]; then
    # The instrument produced nothing at all. Per §11.4.201(4) the conservative
    # default on an unresolvable signal is to refuse, not to pass. Its OWN stderr is
    # surfaced rather than swallowed (§11.4.201(7)(c): the cause must be readable, not
    # guessed) — it names the real reason, e.g. "entry document missing: README.md".
    cause="$(tr '\n' ' ' < "$errlog" 2>/dev/null | sed 's/[[:space:]]\{1,\}/ /g; s/^ //; s/ $//' | cut -c1-400)"
    echo "⚠ $GATE: SKIPPED (exit 2, UNVERIFIED) — the reachability instrument produced no JSON for root=$root (it exited $tool_rc); nothing was measured, so nothing is claimed about that tree."
    [ -n "$cause" ] && echo "   instrument said: $cause"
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
    echo "⚠ $GATE: SKIPPED (exit 2, UNVERIFIED) — the instrument's output for root=$root was not parseable JSON; that tree was not measured."
    exit 2
fi

# ── The control needle (§11.4.273 / §11.4.201(7)(b)) ─────────────────────────
# A null is not evidence until the instrument proves it can see. Both zeros below
# are states in which "orphans=0" would be a blind instrument talking.
if [ "$in_scope" -eq 0 ]; then
    echo "⚠ $GATE: SKIPPED (exit 2, BLIND) — the measurement of root=$root examined ZERO documents. An empty corpus and a fully-reachable corpus produce the same 'orphans=0' and MUST NOT look identical (§11.4.201(6))."
    exit 2
fi
if [ "$reached" -eq 0 ]; then
    echo "⚠ $GATE: SKIPPED (exit 2, BLIND) — root=$root has $in_scope document(s) in scope but 0 reached: the start document (README.md) could not be read, so reachability was never computed for that tree."
    exit 2
fi

if [ "$orphans" -gt "$max_orphans" ]; then
    echo "❌ $GATE: FAIL — $orphans orphan document(s) (permitted: $max_orphans) out of $in_scope in scope in root=$root; $reached reached, $edges edge(s). §$ANCHOR requires every document to be reachable from README.md."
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
