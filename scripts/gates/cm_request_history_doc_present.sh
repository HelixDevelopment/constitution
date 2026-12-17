#!/usr/bin/env bash
# cm_request_history_doc_present.sh — CM-REQUEST-HISTORY-DOC-PRESENT gate (§11.4.208).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.208 mandates a single project-local, append-only, newest-first OPERATOR
# REQUEST HISTORY document, and fixes exactly what each entry must carry:
# "**Request content** … **Accepted (when)** — date + time + TIMEZONE stated
# EXPLICITLY on every entry … **Track** … **Alias** … **Model + effort**", with
# §11.4.208(A): "an unrecoverable field is recorded literally `UNKNOWN`, never
# guessed; a fabricated timestamp/alias/model is a §11.4/§11.4.1 bluff at the
# requirements-record layer". §11.4.210 promotes the capture mechanism from a
# manual step to a wired hook, which is useless if there is no document to write
# into — a capture hook with nowhere to land loses every request silently.
#
# Checks (each a CONDITION the anchor states outright):
#   C1 the document exists at its declared path (default docs/requests/history.md);
#   C2 it is TRACKED in the git index (§11.4.215 — an untracked ledger has no
#      history, no diff and no authorship, so it cannot be a record of record);
#   C3 it carries the §11.4.44 revision header — `**Revision:** N` or the
#      `| Revision | N |` table row, plus a last-modified field (both spellings
#      are accepted because the canonical engine
#      `scripts/testing/doc_header_scaffold.py` accepts both);
#   C4 its ledger table DECLARES the required field set — a header row carrying
#      `Request`, `Accepted`(or `When`), `Track`, `Alias` and `Model` (matching is
#      case-insensitive on the cell text). A ledger missing one column cannot
#      record that field at all: the omission is silent and permanent;
#   C5 TIMEZONE DISCIPLINE, per row — every ledger data row's Accepted cell must
#      carry an explicit zone (`UTC`, `GMT`, an offset like `+03:00`, or a
#      zone token such as `MSK`/`CET`/`CEST`) OR the literal `UNKNOWN`. A bare
#      date or a bare local time is exactly the fabrication §11.4.208(A) forbids:
#      an entry that cannot state its zone must say `UNKNOWN`, not quietly imply
#      one.
#
# ── Control needles (§11.4.201(6)/(7)(b)) ───────────────────────────────────
# Every check is a text instrument, and "the column is absent" and "the
# instrument cannot see columns" are the same quiet zero. Before any verdict the
# same instruments run over a synthetic ledger: a planted header row, a planted
# zoned row and a planted `UNKNOWN` row MUST all be accepted, and a fabricated
# zone-less row MUST be rejected. Any needle failing ⇒ BLIND (exit 2).
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# This proves the ledger EXISTS, is TRACKED, DECLARES the field set and keeps the
# timezone discipline ON EVERY ROW. It does NOT prove the ledger is COMPLETE
# (that every request the operator ever made is present), that any row's content
# is true, or that §11.4.210's capture hook is wired — those are §11.4.208(B)'s
# stated reconstruction boundary and `CM-REQUEST-CAPTURE-HOOK-WIRED`, and none
# of them is implied here.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_request_history_doc_present.sh [--root <project-root>] [--path <relpath>] [--quiet]
#     --root DIR    project root (default: this script's repository)
#     --path REL    ledger path relative to the root
#                   (default: docs/requests/history.md)
#     --quiet       suppress PASS lines (FAIL/BLIND lines always print)
#     -h|--help     print this header
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   The ledger document and the repository index. No environment variable
#   affects the verdict; the caller's repository-locating git variables are
#   scrubbed first so the index read is this root's.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `✅ PASS` / `❌ FAIL` line per check, then a summary line. Every
#   timezone-discipline failure cites its line number and the offending cell.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only. Needle scratch lives in a `mktemp -d`, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, git, awk, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.208 (the anchor), §11.4.210 (the capture hook that writes into it),
#   §11.4.44 (revision header), §11.4.215 (binding docs are in-repo),
#   §11.4.201(1)/(6)/(7)(b), §11.4.6, §1.1 (paired mutation:
#   cm_request_history_doc_present_mutation_test.sh), §11.4.18 (guide:
#   docs/scripts/cm_request_history_doc_present.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (an instrument could not be certified) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

GATE="CM-REQUEST-HISTORY-DOC-PRESENT"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
RELPATH="docs/requests/history.md"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root)  [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --path)  [ $# -ge 2 ] || { echo "${GATE}: --path needs a value" >&2; exit 64; }; RELPATH="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,95p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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

# COLUMNS_AWK <file> : prints "OK" when the ledger header declares the five
# required fields, else "MISSING:<field>[,<field>…]". Matching is on the CELL
# text, case-insensitive, so `**Accepted**` and `Accepted (when)` both count.
COLUMNS_AWK='function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
function is_sep(s) { return s ~ /^[[:space:]]*\|([[:space:]]*:?-+:?[[:space:]]*\|)+[[:space:]]*$/ }
/^[[:space:]]*\|/ {
    if (done) next
    if (is_sep($0)) next
    n = split($0, cells, "|")
    have_req = have_acc = have_trk = have_ali = have_mod = 0
    for (i = 2; i < n; i++) {
        c = tolower(trim(cells[i]))
        if (c ~ /request|content/) have_req = 1
        if (c ~ /accepted|when/)   have_acc = 1
        if (c ~ /track/)           have_trk = 1
        if (c ~ /alias/)           have_ali = 1
        if (c ~ /model/)           have_mod = 1
    }
    # A ledger header is the row that names at least three of the five fields;
    # a two-column metadata table (`| Field | Value |`) never does.
    total = have_req + have_acc + have_trk + have_ali + have_mod
    if (total >= 3) {
        done = 1
        missing = ""
        if (!have_req) missing = missing " Request"
        if (!have_acc) missing = missing " Accepted"
        if (!have_trk) missing = missing " Track"
        if (!have_ali) missing = missing " Alias"
        if (!have_mod) missing = missing " Model"
        if (missing == "") print "OK"; else print "MISSING:" missing
    }
}
END { if (!done) print "NOHDR" }'

# ZONE_AWK <file> : one line per ledger data row that breaks the timezone
# discipline, formatted "LINE\tCELL". Column index is taken from the header, so
# it works whatever order the project declares.
ZONE_AWK='function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
function is_sep(s) { return s ~ /^[[:space:]]*\|([[:space:]]*:?-+:?[[:space:]]*\|)+[[:space:]]*$/ }
function has_zone(c,   u) {
    u = toupper(c)
    if (index(u, "UNKNOWN") > 0) return 1
    if (u ~ /(UTC|GMT)/) return 1
    if (u ~ /[+-][0-9][0-9]:?[0-9][0-9]/) return 1
    if (u ~ /\<[A-Z][A-Z][A-Z]?\>/) return 1     # MSK, CET, CEST, EET …
    return 0
}
/^[[:space:]]*\|/ {
    if (is_sep($0)) next
    n = split($0, cells, "|")
    if (!in_table) {
        for (i = 2; i < n; i++) {
            c = tolower(trim(cells[i]))
            if (c ~ /accepted|when/) { acc = i; in_table = 1 }
        }
        next
    }
    if (acc == 0 || acc > n) next
    cell = trim(cells[acc])
    if (cell == "") { printf "%d\t(empty)\n", NR; next }
    if (!has_zone(cell)) printf "%d\t%s\n", NR, cell
    next
}
{ in_table = 0; acc = 0 }'

# ── Control needles ─────────────────────────────────────────────────────────
needle_dir="$(mktemp -d "${TMPDIR:-/tmp}/cm_reqhist.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${needle_dir:?}"' EXIT
{
    printf '# Needle history\n'
    printf '**Revision:** 1\n'
    printf '**Last modified:** 2026-01-01T00:00:00Z\n'
    printf '\n'
    printf '| ID | Request | Accepted | Track | Alias | Model / effort |\n'
    printf '| --- | --- | --- | --- | --- | --- |\n'
    printf '| `R-1` | a zoned request | `2026-01-01T00:00:00` **UTC** | T1 | claude4 | `opus` high |\n'
    printf '| `R-2` | an honest unknown | `UNKNOWN` | UNKNOWN | UNKNOWN | UNKNOWN |\n'
} > "${needle_dir:?}/NEEDLE.md"
{
    printf '| ID | Request | Accepted | Track | Alias | Model / effort |\n'
    printf '| --- | --- | --- | --- | --- | --- |\n'
    printf '| `R-3` | a fabricated local time | `2026-01-01` evening | T1 | claude4 | `opus` high |\n'
} > "${needle_dir:?}/NEEDLE_BAD_ZONE.md"
{
    printf '| ID | Request | Accepted | Track | Model / effort |\n'
    printf '| --- | --- | --- | --- | --- |\n'
} > "${needle_dir:?}/NEEDLE_NO_ALIAS.md"

[ "$(awk "$COLUMNS_AWK" "${needle_dir:?}/NEEDLE.md")" = "OK" ] \
    || blind "the column instrument did not read a known-complete ledger header as complete"
[ "$(awk "$COLUMNS_AWK" "${needle_dir:?}/NEEDLE_NO_ALIAS.md")" = "MISSING: Alias" ] \
    || blind "the column instrument did not detect a known-absent 'Alias' column"
[ -z "$(awk "$ZONE_AWK" "${needle_dir:?}/NEEDLE.md")" ] \
    || blind "the timezone instrument rejected a known-good ledger (a zoned row and an honest UNKNOWN row must both pass)"
[ -n "$(awk "$ZONE_AWK" "${needle_dir:?}/NEEDLE_BAD_ZONE.md")" ] \
    || blind "the timezone instrument accepted a fabricated bare-local-time row — the §11.4.208(A) class would be invisible to it"
pass "control needles: column-set and timezone instruments are certified in both directions"

# ── C1: the ledger exists ───────────────────────────────────────────────────
if [ ! -f "$DOC" ]; then
    fail "C1 no ${RELPATH} at ${ROOT} — §11.4.208's operator-request ledger is the mandated record; without it every captured request has nowhere to land and the history is lost"
    echo "----------------------------------------------------------------------"
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
pass "C1 request-history ledger present at ${RELPATH}"

# ── C2: it is tracked ───────────────────────────────────────────────────────
if command -v git >/dev/null 2>&1 && git -c core.hooksPath=/dev/null -C "${ROOT:?}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    if git -c core.hooksPath=/dev/null -C "${ROOT:?}" ls-files --error-unmatch -- "$RELPATH" >/dev/null 2>&1; then
        pass "C2 ${RELPATH} is tracked in the git index"
    else
        fail "C2 ${RELPATH} exists on disk but is NOT tracked — an untracked ledger has no diff, no history and no authorship (§11.4.215)"
    fi
else
    blind "$ROOT is not a git work tree — tracked-ness cannot be judged"
fi

# ── C3: §11.4.44 revision header (both accepted spellings) ──────────────────
REV_HIT="$(grep -oE '^[[:space:]]*\*\*Revision:\*\*[[:space:]]*[0-9]+|^\|[[:space:]]*Revision[[:space:]]*\|[[:space:]]*[0-9]+' "$DOC" | head -1 || true)"
if [ -n "$REV_HIT" ]; then
    pass "C3 §11.4.44 revision header found: ${REV_HIT}"
else
    fail "C3 no '**Revision:** N' line and no '| Revision | N |' row — the §11.4.44 header is what a reader uses instead of guessing freshness from mtime"
fi
LM_HIT="$(grep -oE '^[[:space:]]*\*\*Last modified:\*\*|^\|[[:space:]]*(Last modified|Last updated|Written)[[:space:]]*\|' "$DOC" | head -1 || true)"
if [ -n "$LM_HIT" ]; then
    pass "C3 §11.4.44 'last modified' field present (${LM_HIT})"
else
    fail "C3 no '**Last modified:**' line and no '| Last modified |' row — §11.4.44 requires both header fields"
fi

# ── C4: the ledger declares the required field set ──────────────────────────
COLS="$(awk "$COLUMNS_AWK" "$DOC")"
case "$COLS" in
    OK) pass "C4 the ledger header declares Request / Accepted / Track / Alias / Model" ;;
    NOHDR) fail "C4 no table header naming at least three of the §11.4.208 fields — this document has no request ledger in it" ;;
    MISSING:*) fail "C4 the ledger header omits required field(s):${COLS#MISSING:} — a ledger without the column cannot record that field at all (§11.4.208(A): an unrecoverable value is recorded UNKNOWN, never dropped)" ;;
    *) blind "the column instrument returned '${COLS}', which is outside its closed output set" ;;
esac

# ── C5: timezone discipline on every ledger data row ────────────────────────
ZONE_BAD="$(awk "$ZONE_AWK" "$DOC")"
if [ -z "$ZONE_BAD" ]; then
    pass "C5 every ledger row states an explicit timezone or an honest UNKNOWN"
else
    while IFS=$'\t' read -r ln cell; do
        [ -n "$ln" ] || continue
        fail "C5 line ${ln} states neither a timezone nor UNKNOWN in its Accepted cell: '$(printf '%s' "$cell" | cut -c1-80)' — §11.4.208(A) forbids implying a zone; an unknown zone is written UNKNOWN"
    done <<< "$ZONE_BAD"
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — the §11.4.208 ledger is present, tracked, header-ed, declares the five fields and keeps the timezone discipline"
exit 0
