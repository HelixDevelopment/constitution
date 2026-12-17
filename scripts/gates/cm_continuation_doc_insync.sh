#!/usr/bin/env bash
# cm_continuation_doc_insync.sh — CM-CONTINUATION-DOC-INSYNC gate (§12.10 + §11.4.44).
#
# ── Purpose ───────────────────────────────────────────────────────────────
# §12.10 requires a resumption document at a declared project path that a fresh
# session can read to continue exactly where the previous one stopped, and
# §11.4.44 requires every in-scope tracked Markdown document to carry a
# revision header. This gate checks the DECIDABLE half of that mandate:
#
#   1. the document EXISTS at its declared path and is TRACKED (a continuation
#      log that only exists in one working tree resumes nothing in a clone);
#   2. it carries `| Revision | <integer >= 1> |` — the §11.4.44 header;
#   3. it carries `| Last modified | <ISO-8601 UTC timestamp> |` that PARSES and
#      is not in the future (a fabricated timestamp is a §11.4.6 violation, and
#      a header an agent cannot read is not a header);
#   4. it has real content beyond the header (≥ 20 non-blank lines), so it is a
#      resumption document and not an empty placeholder;
#   5. it contains no unresolved merge-conflict markers — a committed
#      `<<<<<<<` is unpublished state that would mislead the next session.
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   cm_continuation_doc_insync.sh [--root <project-root>]
#                                 [--doc <rel-path>] [--min-lines <n>] [--verbose]
#   default root: the enclosing git work-tree of this script
#   default doc:  docs/CONTINUATION.md
#
# ── Inputs ────────────────────────────────────────────────────────────────
#   <root>/<doc>   the resumption document
#   <root> git index (tracked-ness)
#
# ── Outputs ───────────────────────────────────────────────────────────────
#   One `FAIL <reason>` line per violated clause, a `NEEDLE:` line proving the
#   revision-header extractor sees a header it is known to contain, and a final
#   `VERDICT:` line. Machine-readable.
#
# ── Side-effects ──────────────────────────────────────────────────────────
#   None. Read-only; no network; scratch files only under a mktemp -d.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, git, awk, date (GNU coreutils for `date -d`).
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   0 PASS   present, tracked, revision-header-valid, timestamp parseable and
#            not in the future, substantial, marker-free
#   1 FAIL   at least one clause violated
#   2 BLIND  root unreadable, or the header extractor failed its own control
#            needle
#   3 SKIP   no continuation document is declared for this project (the path
#            does not exist): nothing was inspected, and absence reported as
#            SKIP is honest — a project that declares none has not passed
#
# ── Honest boundary (§11.4.6) ─────────────────────────────────────────────
#   This gate proves the document is PRESENT, TRACKED, HEADER-VALID, SUBSTANTIAL
#   and MARKER-FREE. It does NOT prove the prose inside is CURRENT — that
#   freshness is enforced at the write seam (§11.4.106(F): a commit whose
#   staged set moves live state while CONTINUATION is stale is refused by the
#   hook and the pre-build gate), and no in-repo file check can decide it by
#   reading the document alone. PASS here is never a claim of freshness.
#
# ── Cross-references ──────────────────────────────────────────────────────
#   Constitution.md §12.10 · §11.4.44 · §11.4.106(F) · §11.4.201 · §11.4.273
#   Paired mutation test: cm_continuation_doc_insync_mutation_test.sh
#   Guide: docs/scripts/cm_continuation_doc_insync.md
#
# Classification: universal (§11.4.17). Consumer data: the doc path and the
# minimum-lines floor; the header/marker rules themselves are not configurable.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v
set -uo pipefail

GATE="CM-CONTINUATION-DOC-INSYNC"
ANCHOR="12.10"
_here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
root=""
doc_rel="docs/CONTINUATION.md"
min_lines=20
verbose=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)      root="${2:-}"; shift 2 ;;
        --doc)       doc_rel="${2:-}"; shift 2 ;;
        --min-lines) min_lines="${2:-}"; shift 2 ;;
        --verbose)   verbose=1; shift ;;
        -h|--help)   sed -n '2,70p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown argument '$1'" >&2; exit 2 ;;
    esac
done

if [ -z "$root" ]; then
    root="$(git -C "${_here:?}" rev-parse --show-toplevel 2>/dev/null || true)"
fi
if [ -z "$root" ] || [ ! -d "$root" ]; then
    echo "${GATE}: BLIND — no project root (pass --root)" >&2
    exit 2
fi
root="$(cd "$root" && pwd)"

case "$doc_rel" in /*) doc="$doc_rel" ;; *) doc="${root}/${doc_rel}" ;; esac

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT

# ---- control needle (§11.4.273): the header extractor must see a header ----
# before any "no revision header" verdict is trusted.
printf '| Revision | 7 |\n| Last modified | 2026-01-01T00:00:00Z |\n' > "$D/needle.md"
needle_rev="$(awk -F'|' '/^\| *Revision *\|/ { gsub(/[^0-9]/,"",$3); print $3; exit }' "$D/needle.md")"
if [ "$needle_rev" != "7" ]; then
    echo "${GATE}: NEEDLE-FAIL — the revision-header extractor cannot see a header it is known to contain (got '${needle_rev}')" >&2
    echo "${GATE}: BLIND — refusing to report a missing header from a blind instrument (§11.4.201(7)(b))" >&2
    exit 2
fi
echo "${GATE}: NEEDLE ok — revision-header extractor sees a known-present header (positive control)"

if [ ! -e "$doc" ]; then
    echo "${GATE}: SKIP — no continuation document at ${doc}: this project declares none (absence reported as SKIP, never as PASS)"
    echo "${GATE}: VERDICT: SKIP"
    exit 3
fi

fails=0
fail() { fails=$((fails + 1)); echo "${GATE}: FAIL reason=$1 — $2"; }

[ -r "$doc" ] || { echo "${GATE}: BLIND — ${doc} exists but is unreadable" >&2; exit 2; }

# ---- 1. tracked ----------------------------------------------------------
if git -C "${root:?}" rev-parse --git-dir >/dev/null 2>&1; then
    if ! git -C "${root:?}" ls-files --error-unmatch -- "$doc_rel" >/dev/null 2>&1; then
        fail UNTRACKED "the continuation document is not tracked; a fresh clone resumes from nothing"
    fi
else
    echo "${GATE}: BLIND — ${root} is not a git work-tree; tracked-ness cannot be read" >&2
    exit 2
fi

# ---- 2. revision integer >= 1 -------------------------------------------
rev="$(awk -F'|' '/^\| *Revision *\|/ { gsub(/[^0-9]/,"",$3); print $3; exit }' "$doc")"
if [ -z "$rev" ]; then
    fail NO_REVISION_HEADER "no '| Revision | <n> |' row (§11.4.44 header missing)"
elif [ "$rev" -lt 1 ]; then
    fail REVISION_NOT_POSITIVE "Revision=${rev} must be a positive integer"
fi

# ---- 3. parseable, non-future timestamp ---------------------------------
lm="$(awk -F'|' '/^\| *Last modified *\|/ { gsub(/^[ \t]+|[ \t]+$/,"",$3); print $3; exit }' "$doc")"
if [ -z "$lm" ]; then
    fail NO_LAST_MODIFIED "no '| Last modified | <ISO-8601> |' row (§11.4.44 header missing)"
elif ! date -u -d "$lm" +%s >/dev/null 2>&1; then
    fail BAD_TIMESTAMP "Last modified='${lm}' is not a parseable timestamp"
else
    lm_epoch="$(date -u -d "$lm" +%s)"
    now_epoch="$(date -u +%s)"
    # 300 s of slack absorbs clock skew between the writer and this reader; a
    # larger gap into the future is a fabricated stamp, not skew (§11.4.6).
    if [ "$lm_epoch" -gt $((now_epoch + 300)) ]; then
        fail FUTURE_TIMESTAMP "Last modified='${lm}' is in the future (now=$(date -u +%Y-%m-%dT%H:%M:%SZ))"
    fi
fi

# ---- 4. substantial content ---------------------------------------------
body_lines="$(grep -cvE '^[[:space:]]*$' "$doc" 2>/dev/null || echo 0)"
if [ "$body_lines" -lt "$min_lines" ]; then
    fail TOO_THIN "only ${body_lines} non-blank line(s); a resumption document needs >= ${min_lines}"
fi

# ---- 5. no unresolved conflict markers ----------------------------------
if grep -qE '^(<<<<<<< |>>>>>>> |=======$)' "$doc" 2>/dev/null; then
    fail CONFLICT_MARKERS "unresolved merge-conflict marker(s) present — committed conflict state"
fi

[ "$verbose" -eq 0 ] || echo "${GATE}: verbose — doc=${doc} revision=${rev:-<none>} last_modified=${lm:-<none>} non_blank_lines=${body_lines}"

echo "${GATE}: SUMMARY doc=${doc_rel} revision=${rev:-<none>} non_blank_lines=${body_lines} fail=${fails}"
if [ "$fails" -gt 0 ]; then
    echo "${GATE}: FAIL — ${fails} continuation-document clause(s) violated (§${ANCHOR})" >&2
    echo "${GATE}: VERDICT: FAIL"
    exit 1
fi
echo "${GATE}: PASS — continuation document present, tracked, header-valid, substantial and marker-free (§${ANCHOR})"
echo "${GATE}: VERDICT: PASS"
exit 0
