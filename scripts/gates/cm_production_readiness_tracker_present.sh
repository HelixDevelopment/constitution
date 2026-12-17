#!/usr/bin/env bash
# cm_production_readiness_tracker_present.sh — CM-PRODUCTION-READINESS-TRACKER-PRESENT gate (§11.4.260).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.260 makes `docs/PRODUCTION_READINESS.md` the source of truth for the
# §11.4.259 production-readiness badge: "a per-component × invariant × evidence
# table in which no cell may be green without a pointer to evidence that exists
# in this repository", over a CLOSED invariant set (§11.4.260's ten clauses:
# functional completeness, observability, resilience, security, performance,
# maintainability, deployability, documentability, testability, operational
# runbook).
#
# That anchor carries a registered gate under this name precisely because the
# tracker existed with no gate over it (`CON-647` — "this tracker has no machine
# gate"): a document nothing checks silently rots, and a rotted tracker is worse
# than none because the badge reads from it.
#
# Checks:
#   C1 the tracker exists at its declared path (default docs/PRODUCTION_READINESS.md);
#   C2 it is TRACKED in the git index (§11.4.215 — a document that lives outside
#      version control cannot be a tracker of record: it has no diff, no history
#      and no authorship);
#   C3 it carries the §11.4.44 revision header (`**Revision:** N` and
#      `**Last modified:** …`) — the marker a reader uses instead of guessing
#      freshness from mtime;
#   C4 it DECLARES the closed invariant set — all ten letters present as
#      `**F** … **U**` legend markers. A tracker covering nine of ten invariants
#      would silently make the tenth invisible, which is the failure this
#      closed-set requirement exists to prevent;
#   C5 it carries at least one per-component matrix ROW (a table data row after a
#      `|---|` separator). A legend with no matrix is a promise, not a tracker.
#
# ── Control needles (§11.4.201(6)/(7)(b)) ───────────────────────────────────
# Every check here is a "does this text appear" instrument, and an absent token
# and a blind instrument print the same quiet nothing. Before any verdict the
# same greps run against a synthetic sample: a planted legend line, a planted
# revision header and a planted matrix row MUST all be found, and a fabricated
# token MUST NOT be. Any needle failing ⇒ BLIND (exit 2), never a claim.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This gate proves the tracker EXISTS, is TRACKED, and DECLARES the closed set
# with a matrix. It does NOT prove any cell's claim is TRUE: a green cell citing
# evidence that does not exist, or a stale cell, is a §11.4.262 / §11.4.226
# matter and is explicitly NOT caught here (recorded as this gate's declared
# NOT-CHECKED gap, the same way §11.4.32's builtin audits declare theirs). It
# also does not read the §11.4.259 badge — `CM-README-BADGE-ROW-AT-TOP` and the
# badge computer own that.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_production_readiness_tracker_present.sh [--root <project-root>] [--path <relpath>] [--quiet]
#     --root DIR    project root (default: this script's repository)
#     --path REL    tracker path relative to the root
#                   (default: docs/PRODUCTION_READINESS.md)
#     --quiet       suppress PASS lines (FAIL/BLIND lines always print)
#     -h|--help     print this header
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The tracker document and the repository index. No environment variable
#   affects the verdict; the caller's repository-locating git variables are
#   scrubbed first.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `✅ PASS` / `❌ FAIL` line per check, then a summary line.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only. Needle scratch lives in a `mktemp -d`, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, git, grep, awk, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.260 (the anchor), §11.4.259 (the badge this tracker feeds), §11.4.44
#   (revision header), §11.4.215 (a binding document must be in the repo),
#   §11.4.201(1)/(6)/(7)(b), §11.4.6, §1.1 (paired mutation:
#   cm_production_readiness_tracker_present_mutation_test.sh), §11.4.18 (guide:
#   docs/scripts/cm_production_readiness_tracker_present.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (an instrument could not be certified) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

GATE="CM-PRODUCTION-READINESS-TRACKER-PRESENT"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
RELPATH="docs/PRODUCTION_READINESS.md"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root)  [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --path)  [ $# -ge 2 ] || { echo "${GATE}: --path needs a value" >&2; exit 64; }; RELPATH="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,90p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
DOC="$ROOT/$RELPATH"

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

INVARIANTS=(F O R S P M D Doc T U)

# matrix_found <file>: 0 when the document carries a MULTI-COLUMN table data row
# after a separator. The column floor is load-bearing, not decoration: measured
# 2026-12-06, this gate's first version accepted ANY table, and a tracker reduced
# to its `| Field | Value |` metadata pair still PASSed while its matrix was
# gone. A per-component × invariant matrix cannot be two columns wide.
MATRIX_AWK='function is_sep(s) { return s ~ /^[[:space:]]*\|([[:space:]]*:?-+:?[[:space:]]*\|)+[[:space:]]*$/ } /^[[:space:]]*\|/ { p=gsub(/\|/,"|"); c=p-1; if (prev>=3 && c>=3 && !is_sep($0)) { found=1 } prev=c; next } { prev=0 } END { exit(found?0:1) }'
# ── Control needles ───────────────────────────────────────────────────────────
needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/cm_prtracker.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${needle_dir:?}"' EXIT
{
    printf '# Tracker needle\n'
    printf '**Revision:** 7\n'
    printf '**Last modified:** 2026-01-01T00:00:00Z\n'
    printf '%s\n' '**F** a · **O** b · **R** c · **S** d · **P** e · **M** f · **D** g · **Doc** h · **T** i · **U** j'
    printf '%s\n' '| Component | F | O | R | S | P | M | D | Doc | T | U |'
    printf '%s\n' '| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |'
    printf '%s\n' '| needle-component | G | G | G | G | G | G | G | G | G | G |'
} > "${needle_dir:?}/NEEDLE.md"
# the false-positive carrier: a two-column field table alone must NOT satisfy the matrix check
{
    printf '%s\n' '| Field | Value |'
    printf '%s\n' '| --- | --- |'
    printf '%s\n' '| Revision | 1 |'
    printf '%s\n' '| Last modified | 2026-01-01T00:00:00Z |'
} > "${needle_dir:?}/NEEDLE_NO_MATRIX.md"

for _inv in "${INVARIANTS[@]}"; do
    grep -qF -- "**${_inv}**" "${needle_dir:?}/NEEDLE.md" \
        || blind "the invariant-token instrument did not see the known-present token '**${_inv}**' (a zero on the tracker would be blindness, not absence)"
done
grep -qF -- '**ZZ-not-an-invariant**' "${needle_dir:?}/NEEDLE.md" \
    && blind "the invariant-token instrument reported a fabricated token as present (it matches nothing reliably)"
grep -qE '^\*\*Revision:\*\*[[:space:]]*[0-9]+' "${needle_dir:?}/NEEDLE.md" \
    || blind "the revision-header instrument did not see a known-present '**Revision:** N' line"
printf '%s\n' '| Revision | 3 |' '| Last modified | 2026-01-01T00:00:00Z |' >> "${needle_dir:?}/NEEDLE_TABLE.md"
grep -qE '^\|[[:space:]]*Revision[[:space:]]*\|[[:space:]]*[0-9]+' "${needle_dir:?}/NEEDLE_TABLE.md" \
    || blind "the revision-header instrument did not see a known-present '| Revision | N |' row (the corpus's second accepted spelling)"
awk "$MATRIX_AWK" "${needle_dir:?}/NEEDLE.md" \
    || blind "the matrix-row instrument did not see a known-present data row after a table separator"
awk "$MATRIX_AWK" "${needle_dir:?}/NEEDLE_NO_MATRIX.md" \
    && blind "the matrix-row instrument accepted a two-column 'Field | Value' table as a per-component matrix (it would fire on metadata alone)"
pass "control needles: invariant tokens, revision header and matrix-row instruments are certified"

# ── C1: the tracker exists ──────────────────────────────────────────────────
if [ ! -f "$DOC" ]; then
    fail "C1 no ${RELPATH} at ${ROOT} — §11.4.260's per-component × invariant × evidence tracker is the declared source of truth for the §11.4.259 readiness badge, so its absence is a missing mandated artefact, not an out-of-scope project"
    echo "----------------------------------------------------------------------"
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
pass "C1 tracker present at ${RELPATH}"

# ── C2: it is tracked ───────────────────────────────────────────────────────
if command -v git >/dev/null 2>&1 && git -c core.hooksPath=/dev/null -C "${ROOT:?}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    if git -c core.hooksPath=/dev/null -C "${ROOT:?}" ls-files --error-unmatch -- "$RELPATH" >/dev/null 2>&1; then
        pass "C2 ${RELPATH} is tracked in the git index"
    else
        fail "C2 ${RELPATH} exists on disk but is NOT tracked — a tracker outside version control has no diff, no history and no authorship (§11.4.215)"
    fi
else
    blind "$ROOT is not a git work tree — tracked-ness cannot be judged"
fi

# ── C3: §11.4.44 revision header ────────────────────────────────────────────
# Both accepted spellings are read, matching the canonical engine
# `scripts/testing/doc_header_scaffold.py` (REV_BOLD/REV_TABLE, LM_BOLD/LM_TABLE):
# this corpus renders the header as a `**Revision:** N` line in most documents and
# as a `| Revision | N |` table row in others. Reading only one spelling would be
# a §11.4.201(1) false refusal on a document the canonical engine accepts.
REV_HIT="$(grep -oE '^[[:space:]]*\*\*Revision:\*\*[[:space:]]*[0-9]+|^\|[[:space:]]*Revision[[:space:]]*\|[[:space:]]*[0-9]+' "$DOC" | head -1 || true)"
if [ -n "$REV_HIT" ]; then
    pass "C3 §11.4.44 revision header found: ${REV_HIT}"
else
    fail "C3 no '**Revision:** N' line and no '| Revision | N |' row — the §11.4.44 revision header is what a reader uses instead of guessing freshness from mtime"
fi
LM_HIT="$(grep -oE '^[[:space:]]*\*\*Last modified:\*\*|^\|[[:space:]]*(Last modified|Last updated|Written)[[:space:]]*\|' "$DOC" | head -1 || true)"
if [ -n "$LM_HIT" ]; then
    pass "C3 §11.4.44 'last modified' field present (${LM_HIT})"
else
    fail "C3 no '**Last modified:**' line and no '| Last modified |' row — §11.4.44 requires both header fields"
fi

# ── C4: the closed invariant set is declared ────────────────────────────────
missing=""
for _inv in "${INVARIANTS[@]}"; do
    grep -qF -- "**${_inv}**" "$DOC" || missing="$missing ${_inv}"
done
if [ -z "$missing" ]; then
    pass "C4 the closed §11.4.260 invariant set is declared (${INVARIANTS[*]})"
else
    fail "C4 the tracker does not declare invariant(s):${missing} — the set is CLOSED; an undeclared invariant is invisible in the matrix and absent from the badge"
fi

# ── C5: at least one per-component matrix row ───────────────────────────────
if awk "$MATRIX_AWK" "$DOC"; then
    rows="$(awk -F'\\|' 'NF >= 5 { n++ } END { print n+0 }' "$DOC")"
    pass "C5 the tracker carries a per-component matrix (${rows} row(s) of three or more columns)"
else
    fail "C5 no multi-column table data row follows a '|---|' separator — a legend, or a bare '| Field | Value |' metadata pair, is a promise, not a per-component matrix"
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — the §11.4.260 tracker is present, tracked, header-ed, declares the closed invariant set and carries a matrix"
exit 0
