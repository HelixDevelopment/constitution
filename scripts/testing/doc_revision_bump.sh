#!/usr/bin/env bash
#
# Purpose
#   §11.4.44 requires every IN-scope tracked Markdown document to carry a revision header and
#   forbids an agent from editing the number by hand: "Agents writing to an IN-scope doc MUST
#   invoke `scripts/doc_revision_bump.sh <file>` as the final step before staging [...] Agents
#   MUST NOT manually edit the revision number — only the bump script is authoritative."
#   This is that script. For each file it increments `Revision` by exactly 1 and sets the
#   last-modified value to the current UTC time, changing nothing else in the document.
#
#   WHY THE HEADER IS PARSED RATHER THAN RE-DERIVED: the revision is a literal in the file and
#   §11.4.44 forbids inferring document freshness from an mtime or the commit log. The only way
#   to know the current number is to read it, so this script reads all three header forms this
#   repository really contains (measured 2026-12-03 over `docs/**/*.md`: 277 documents carry a
#   Revision header — 73 bold, 204 table; 177 table rows label the timestamp `Last modified`
#   and 1 labels it `Written`):
#
#     bold form    **Revision:** 2
#                  **Last modified:** 2026-12-03T19:17:41Z
#     table form   | Revision | 3 |
#                  | Last modified | 2026-10-05T09:59:56Z |
#     table+alias  | Revision | 6 |
#                  | Written | 2026-12-03 17:15 UTC |          (docs/CONTINUATION.md)
#
#   The table label `Last updated:` is also accepted because §11.4.44's own composition clause
#   names it as CONTINUATION.md's last-modified line (measured: no document uses it today; it is
#   supported so the canon's wording stays true rather than becoming a lie about a document that
#   adopts it tomorrow). `| Created |` and `| Date |` are deliberately NOT accepted: they are
#   different facts, and bumping `Created` would record a falsehood.
#
#   DECISION — the `Written` alias is UPDATED IN ITS OWN STYLE, not converted to ISO-8601.
#   `docs/CONTINUATION.md` writes `| Written | 2026-12-03 17:15 UTC |`, minute precision. The
#   alternative (rewriting it to `2026-12-03T17:15:00Z`) is an unrequested reformat of a
#   document's own header style, and §11.4.44's auto-bump is about the two VALUES. The existing
#   value's SHAPE is therefore preserved:
#
#     shape        example of the value         what a bump writes
#     iso-z        2026-12-03T19:17:41Z         same shape, second precision
#     minute-utc   2026-12-03 17:15 UTC         same shape, minute precision
#     date-only    2026-11-25                   same shape, day precision
#
#   A VALUE MAY CARRY A TRAILING ANNOTATION and that annotation is preserved verbatim
#   (measured: four documents annotate the timestamp — e.g. `2026-11-18 (revision 2: source of
#   the waiver terms quoted accurately, release-PR review round 2)`, and one adds
#   `(+05 host clock)`). Only the leading timestamp is replaced; the rest of the cell is history
#   that must not be destroyed. A value with no recognisable leading timestamp is an ERROR.
#
#   DECISION — REFUSAL AND FAILURE ARE PER-FILE, NOT ALL-OR-NOTHING. An out-of-§11.4.44-scope
#   file in the argument list is REFUSED by name (naming the rule) and makes the run exit 1, but
#   every IN-scope file in the same invocation is still bumped. Justification: an all-or-nothing
#   run would let one stray `README.md` in a `docs/**` glob block the bump of every real
#   document, leaving their headers stale — the exact lie §11.4.44 exists to prevent. Per-file
#   refusal never silently skips (each refusal is printed and the exit code is non-zero) and
#   never trades a stale header for tidiness.
#
#   DECISION — "STANDARD METADATA" MEANS AT THE REPOSITORY LEVEL, NOT BY BASENAME ALONE.
#   `README.md` / `CONTRIBUTING.md` / `LICENSE` / `NOTICE` / `VERSION` / `OWNERS` are refused
#   outside a `docs/` tree, and bumped inside one, because §11.4.44's IN-scope clause is "every
#   other tracked Markdown under `docs/`": a README in a QA-evidence or research directory is a
#   work document, not metadata. A blanket basename rule was measured on 2026-12-03 to refuse 47
#   documents under `docs/` that already carry a real §11.4.44 header — a FALSE-POSITIVE REFUSAL
#   under §11.4.201(1) that would leave every one of those headers permanently stale.
#   `CLAUDE.md` and `AGENTS.md` are refused at EVERY layer, which is what the canon says.
#
#   DECISION — FAIL CLOSED. A file with no recognisable header, a Revision that is not a
#   positive integer, a missing last-modified line, an unreadable file or an absent path is an
#   ERROR: non-zero exit and the file is left untouched. So is a file holding a carriage return
#   not followed by a line feed (a bare CR, or mixed line ends): pi reads that CR as a line break
#   and this script's awk does not, so the frontmatter end could be misread (see pi_bare_cr).
#   The script never assumes revision 1,
#   never creates a header in a file that has none, and never guesses a timestamp shape. A wrong
#   bump writes a lie into a document's own head, so an unresolvable header is reported, not
#   repaired (§11.4.201(4): refuse on an unresolvable signal).
#
#   DECISION — THE 5-SECOND WINDOW IS THE CANON'S, AND `--force` OVERRIDES IT. §11.4.44 states
#   the script is "idempotent (no-op if Last-modified within 5 s of `date -u`)". That window
#   exists so the pre-commit hook and a manual invocation on the same edit do not double-bump
#   one document; it is honoured by default. `--force` makes every invocation bump exactly once,
#   which is what a caller who wants N invocations to yield revision+N must pass. The window is
#   only evaluable when the stored value has second precision: a minute-precision (`Written`) or
#   date-only value cannot answer "within 5 s", and an unanswerable no-op test is resolved in
#   favour of DOING the bump — a skipped bump leaves a stale header, while a redundant bump only
#   over-counts a monotonic counter. A stored timestamp in the future (a skewed clock) is
#   likewise not "within the window" and is rewritten.
#
# Usage
#   scripts/testing/doc_revision_bump.sh [--force] [--dry-run] [--quiet] [--window N] <file>...
#   scripts/doc_revision_bump.sh ...          (thin forwarder at the literal §11.4.44 path)
#
#     --force        bump even when the stored value is within the window (one bump per call)
#     --dry-run      parse and report only; write nothing
#     --quiet        print only the summary line on stdout (refusals/errors still go to stderr)
#     --window N     window in seconds for the no-op test (default 5; 0 disables it;
#                    env DOC_REVISION_BUMP_WINDOW is the same knob, the flag wins)
#     -h, --help     print this header
#
# Inputs
#   One or more paths to tracked Markdown documents. Nothing else is read.
#
# Outputs
#   One line per path on stdout — `BUMP`, `NOOP`, `REFUSE` or `ERROR` — then one summary line.
#   Refusals and errors are additionally written to stderr so `--quiet` still surfaces them.
#   Diagnostic wording is not a contract; the EXIT CODE is:
#
#     0  every given path was bumped, or was a no-op inside the window
#     1  at least one given path was refused (out of §11.4.44 scope) or failed (no header,
#        unparseable revision, no last-modified line, unreadable, absent, unwritable) — the
#        other paths were still processed; the message names the rule or the defect
#     2  usage error: no paths, or an unknown flag / bad --window — nothing was read or written
#
# Side-effects
#   Rewrites the `Revision` and last-modified VALUES of each processed document. The document is
#   copied to a snapshot first; every read and the new bytes come from that snapshot (temp files
#   under $TMPDIR, removed on exit), and the write is done by `pi_frontmatter.py --commit`, the
#   one byte writer of the header tools: it writes only if the document still holds the
#   snapshot's bytes (an edit made meanwhile is refused, never reverted), refuses a frontmatter
#   change, and keeps the file's inode metadata (hard links, mode, group, ACL, xattrs) by an
#   atomic replace or, when that cannot keep it, an in-place write; docs/scripts/pi_frontmatter.md
#   states what it guarantees and what not. No other byte changes: the test suite compares whole
#   files against expected text and checks the line count and final-newline state before
#   writing. Refused and failed files are never opened for write. No network, no git, no lock of
#   its own. ONE further side effect: after a real (non dry-run) bump of a document under this
#   repository's docs/, it runs update_readme_doc_links.sh, which REWRITES README.md (the §11.4.57
#   doc-link row; that generator serialises writers with a flock and replaces README atomically,
#   and a failed refresh is a WARN plus exit 1 here). README.html / README.pdf are NOT re-rendered
#   by it: after a README change run `DOCS=README bash scripts/render/render-governance-twins.sh`
#   (never the plain-template exporter, which drops the governance theme and the PDF seal).
#
# Dependencies
#   bash >= 4 (BASH_REMATCH, parameter expansion), awk, sed, date (GNU `date -d` for the window),
#   mktemp, readlink, cat, head, wc, tail; python3 and scripts/testing/pi_frontmatter.py beside
#   this script's real path (the writer; a missing writer is an ERROR, nothing written).
#
# Cross-references
#   docs/scripts/doc_revision_bump.md         (external user guide, §11.4.18)
#   tests/testing/test_doc_revision_bump.sh   (behavioural + paired-mutation test)
#   §11.4.44 (document revision header — the mandate), §11.4.18 (script documentation),
#   §11.4.22 and §12.10 (document-sync, CONTINUATION.md), §11.4.201(4) (conservative-safe
#   refusal), §11.4.287 (destructive-path safety — every removal is ${VAR:?}-guarded),
#   scripts/testing/update_readme_doc_links.sh (sibling parser for the same three forms).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

FORCE=0
DRY=0
QUIET=0
WINDOW="${DOC_REVISION_BUMP_WINDOW:-5}"
# The header sits immediately under (or near) the H1. A 40-line window is deliberately generous
# — measured: the first Revision line is at line 6 at worst across all 277 documents — while
# still refusing to bump a `**Revision:**` line quoted in the BODY of a long report. The window
# starts BELOW a leading YAML frontmatter block (see the fm_end scan in the bump function).
HEADER_WINDOW=40
# The one byte writer of the header tools (pi_frontmatter.py --commit), beside this script's REAL
# path. The bump computes its new bytes from a snapshot of the document and hands snapshot and
# new bytes to that writer, which refuses a frontmatter change and an edit made since the
# snapshot, and keeps the file's inode metadata (tests/testing/test_pi_frontmatter_writer.sh).
PF_WRITER="$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/pi_frontmatter.py"

# >>> PI_FM_AWK
# The frontmatter boundary, in awk because this tool has no Python dependency. It is the rule
# implemented once for the Python tools in scripts/testing/pi_frontmatter.py (pi 1.8.0's
# extractFrontmatter): one leading BOM stripped; the file has frontmatter when its first line
# STARTS WITH `---`; it closes at the first later line that STARTS WITH `---`; no closer means
# no frontmatter. Prints the 1-based closing line number, or 0. awk splits on `\n` only, as pi
# does; a `\r\n` line still starts with `---`.
# Step 2 of pi's rule (`\r\n` and a bare `\r` become `\n`) is NOT implemented here. A CR that
# is not followed by a LF is a line break to pi and an ordinary character to awk, so the two
# would see different lines (the frontmatter end, the header window). pi_bare_cr finds such a
# CR anywhere in the file (also at its very end, and in a file that mixes line ends); the bump
# then refuses the file without writing (fail closed). A trailing `\r` before a `\n` moves no
# line start and is accepted. tests/testing/test_backfill_frontmatter.sh runs this block over
# the seeded corpus (F30) and the whole bump over the same corpus (F32).
PI_FM_AWK='
    NR == 1 { sub(/^\357\273\277/, ""); if ($0 !~ /^---/) exit }
    NR > 1 && /^---/ { print NR; found = 1; exit }
    END { if (!found) print 0 }
'
# pi_bare_cr FILE: status 0 when FILE holds a CR not followed by a LF, or cannot be read.
pi_bare_cr() {
    [ "$(LC_ALL=C tail -c 1 -- "$1" | od -An -c | tr -d ' ')" = '\r' ] && return 0
    LC_ALL=C awk 'index(substr($0, 1, length($0) - 1), "\r") { f = 1; exit } END { exit !f }' "$1"
    [ $? -ne 1 ]
}
# <<< PI_FM_AWK

say()   { [ "$QUIET" -eq 1 ] || printf 'doc_revision_bump: %s\n' "$*"; }
shout() { printf 'doc_revision_bump: %s\n' "$*" >&2; }

print_help() {
    # The in-source block above IS the contract text (§11.4.18): print it, sans shebang and the
    # `set` line that terminates it.
    sed -n '2,/^set -uo pipefail$/p' "${BASH_SOURCE[0]}" | sed -e 's/^#//' -e 's/^ //' | sed -e '$d'
}

while [ $# -gt 0 ]; do
    case "$1" in
        --force)   FORCE=1 ;;
        --dry-run) DRY=1 ;;
        --quiet)   QUIET=1 ;;
        --window)  shift; WINDOW="${1:-}" ;;
        -h|--help) print_help; exit 0 ;;
        --)        shift; break ;;
        -*)        shout "ERROR: unknown flag '$1' (see --help)"; exit 2 ;;
        *)         break ;;
    esac
    shift
done

case "$WINDOW" in
    ''|*[!0-9]*) shout "ERROR: --window expects a non-negative integer, got '${WINDOW}'"; exit 2 ;;
esac
[ $# -gt 0 ] || { shout "ERROR: no files given (see --help)"; exit 2; }

# Every temp file, ${VAR:?}-guarded so a broken expansion can never widen a removal (§11.4.287).
TMP_FILES=()
cleanup_temps() {
    local f
    for f in "${TMP_FILES[@]:-}"; do
        [ -n "${f:-}" ] || continue
        [ -e "$f" ] && rm -f -- "${f:?}"
    done
}
trap cleanup_temps EXIT INT TERM HUP

n_bump=0; n_noop=0; n_refuse=0; n_error=0

# --- generic text helpers -------------------------------------------------------------------
trim() {
    local s="${1:-}"
    s="${s#"${s%%[![:space:]]*}"}"
    s="${s%"${s##*[![:space:]]}"}"
    printf '%s' "$s"
}

# split_bold <line> <label>  -> SPLIT_PRE (label + its separator run), SPLIT_VAL (trimmed),
#                              SPLIT_POST (trailing blanks). Reassembles the line byte-exactly.
split_bold() {
    local line="$1" label="$2" after lead core trail
    after="${line#"$label"}"
    lead="${after%%[![:space:]]*}"
    core="${after#"$lead"}"
    trail="${core##*[![:space:]]}"
    SPLIT_PRE="${label}${lead}"
    SPLIT_VAL="$(trim "$core")"
    SPLIT_POST="$trail"
}

# split_row <line>  -> SPLIT_PRE (indentation + '| Label |'), SPLIT_LEAD (blanks after the second pipe),
#                      SPLIT_VAL (trimmed), SPLIT_TRAIL (blanks before the final pipe),
#                      SPLIT_POST ('|' + trailing blanks). Reassembles byte-exactly.
# Caller guarantees the row has exactly two pipes.
split_row() {
    local line="$1" left indent after_first label_cell cell lead core trail
    indent="${line%%|*}"                    # blanks before the first pipe (kept, review round 4 M4)
    left="${line%|*}"                       # line minus its final pipe
    SPLIT_POST="|${line#"$left"|}"          # final pipe + any trailing blanks
    after_first="${left#*|}"                # everything after the first pipe
    label_cell="${after_first%%|*}"         # ' Revision '
    cell="${after_first#*|}"                # ' 5 '
    lead="${cell%%[![:space:]]*}"
    core="${cell#"$lead"}"
    trail="${core##*[![:space:]]}"
    SPLIT_PRE="${indent}|${label_cell}|"
    SPLIT_LEAD="$lead"
    SPLIT_VAL="$(trim "$cell")"
    SPLIT_TRAIL="$trail"
}

# parse_ts <value> -> TS_SHAPE, TS_PREFIX (the leading timestamp), TS_TAIL (anything after it).
# Returns 1 when the value does not begin with a recognised timestamp.
parse_ts() {
    local v="${1:-}"
    if [[ "$v" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z)(.*)$ ]]; then
        TS_SHAPE=iso-z;      TS_PREFIX="${BASH_REMATCH[1]}"; TS_TAIL="${BASH_REMATCH[2]}"; return 0
    fi
    if [[ "$v" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}:[0-9]{2}\ UTC)(.*)$ ]]; then
        TS_SHAPE=minute-utc; TS_PREFIX="${BASH_REMATCH[1]}"; TS_TAIL="${BASH_REMATCH[2]}"; return 0
    fi
    if [[ "$v" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2})(.*)$ ]]; then
        TS_SHAPE=date-only;  TS_PREFIX="${BASH_REMATCH[1]}"; TS_TAIL="${BASH_REMATCH[2]}"; return 0
    fi
    return 1
}

render_ts() {
    case "$TS_SHAPE" in
        iso-z)      date -u +%Y-%m-%dT%H:%M:%SZ ;;
        minute-utc) date -u +'%Y-%m-%d %H:%M UTC' ;;
        date-only)  date -u +%Y-%m-%d ;;
        *)          return 1 ;;
    esac
}

# --- out-of-scope classification (§11.4.44 — REFUSE by name, never a silent skip) ------------
# Returns 0 and sets REFUSE_REASON when the path is out of scope.
#
# README.md / CONTRIBUTING.md / LICENSE / NOTICE / VERSION / OWNERS are refused as "standard
# metadata" ONLY outside a `docs/` tree. §11.4.44's IN-scope clause is "every other tracked
# Markdown under `docs/`", so a README inside a QA-evidence or research directory is a work
# document, not metadata — and refusing it would be a FALSE-POSITIVE REFUSAL (§11.4.201(1)):
# measured 2026-12-03, 47 documents under docs/ are named README.md and already carry a real
# §11.4.44 header, so a blanket basename rule would leave all of their headers permanently
# stale, which is the lie §11.4.44 exists to prevent. CLAUDE.md and AGENTS.md are refused at
# EVERY layer because the canon says so explicitly ("every layer").
classify_out_of_scope() {
    local path="$1" base ext lower abs under_docs=0
    base="$(basename -- "$path")"
    ext="${base##*.}"; [ "$ext" = "$base" ] && ext=""
    ext="$(printf '%s' "$ext"  | tr '[:upper:]' '[:lower:]')"
    lower="$(printf '%s' "$base" | tr '[:upper:]' '[:lower:]')"
    abs="$(readlink -f -- "$path" 2>/dev/null)" || abs="$path"
    case "$abs" in */docs/*) under_docs=1 ;; esac
    case "$lower" in
        claude.md|agents.md)
            REFUSE_REASON="canonical-root agent instructions carry no per-file revision (§11.4.44 OUT of scope: CLAUDE.md / AGENTS.md, every layer — version-tracked via VERSION plus the §11.4.35 inheritance pointer)"
            return 0 ;;
        readme.md|license|licence|notice|version|owners|contributing.md)
            if [ "$under_docs" -eq 0 ]; then
                REFUSE_REASON="standard project metadata, not a tracked work document (§11.4.44 OUT of scope: README.md / CONTRIBUTING.md / LICENSE / NOTICE / VERSION / OWNERS — a file under a docs/ tree is a work document and IS bumped)"
                return 0
            fi
            ;;
    esac
    case "$ext" in
        html|htm|pdf)
            REFUSE_REASON="rendered artifact, not source Markdown (§11.4.44 OUT of scope: rendered HTML/PDF inherit the revision of the source Markdown)"
            return 0 ;;
        md|markdown) return 1 ;;
    esac
    REFUSE_REASON="not a Markdown document, so no §11.4.44 revision header applies (file class: ${ext:-<none>})"
    return 0
}

# --- one file -------------------------------------------------------------------------------
bump_one() {
    local given="$1" base target
    base="$(basename -- "$given")"

    if [ ! -e "$given" ]; then
        shout "ERROR $base: path does not exist — nothing written"
        n_error=$((n_error+1)); return
    fi
    if [ -d "$given" ]; then
        shout "ERROR $base: is a directory, not a Markdown document — nothing written"
        n_error=$((n_error+1)); return
    fi
    # Resolve symlinks so a link is classified by its TARGET and the rename replaces the file
    # rather than the link (§11.4.287: nothing is written through a guess).
    target="$(readlink -f -- "$given" 2>/dev/null)" || target=""
    if [ -z "$target" ] || [ ! -f "$target" ]; then
        shout "ERROR $base: does not resolve to a regular file — nothing written"
        n_error=$((n_error+1)); return
    fi
    if [ ! -r "$target" ]; then
        shout "ERROR $base: file is not readable — nothing written"
        n_error=$((n_error+1)); return
    fi
    if classify_out_of_scope "$given" || classify_out_of_scope "$target"; then
        shout "REFUSE $base: ${REFUSE_REASON} — nothing written"
        n_refuse=$((n_refuse+1)); return
    fi

    # --- pass 1: locate the two header lines inside the window -------------------------------
    # A table row is matched only when it has exactly two pipes, so a wider table whose first
    # cell happens to read "Revision" is not mistaken for the header row.
    # The window is counted from the first BODY line: a document that opens with YAML frontmatter
    # (boundary: the PI_FM_AWK block at the top of this file) has its header below it, and an
    # absolute window would never reach a header under a long frontmatter. Frontmatter lines are
    # never header lines.
    # --- snapshot: every read below is of this copy, and the write is committed against it ------
    local src
    src="$(mktemp "${TMPDIR:-/tmp}/.doc_revision_bump.snap.XXXXXX")" || {
        shout "ERROR $base: cannot create a snapshot buffer — nothing written"
        n_error=$((n_error+1)); return
    }
    TMP_FILES+=("$src")
    if ! cat -- "$target" >"$src"; then
        shout "ERROR $base: cannot read the document into a snapshot — nothing written"
        n_error=$((n_error+1)); return
    fi
    if pi_bare_cr "$src"; then
        shout "ERROR $base: a carriage return not followed by a line feed (bare CR or mixed line ends) — nothing written (pi reads it as a line break, this tool's awk does not, so the frontmatter end and the header window cannot be located the way pi sees them)"
        n_error=$((n_error+1)); return
    fi
    local fm_end
    fm_end="$(awk "$PI_FM_AWK" "$src" 2>/dev/null)" || fm_end=0
    case "${fm_end:-x}" in ''|*[!0-9]*) fm_end=0 ;; esac
    local scan
    scan="$(awk -v win="$HEADER_WINDOW" -v off="$fm_end" '
        NR <= off { next }
        NR > off + win { next }
        {
            line = $0
            sub(/\r$/, "", line)
            if (line ~ /^\*\*Revision:\*\*[ \t]*[^ \t]/)                       { nrev++; revln = NR; revbold = 1; next }
            if (line ~ /^[ \t]*\|[ \t]*Revision[ \t]*\|[^|]*\|[ \t]*$/)        { nrev++; revln = NR; revbold = 0; next }
            if (line ~ /^\*\*Last modified:\*\*[ \t]*[^ \t]/)                  { nmod++; modln = NR; modbold = 1; next }
            if (line ~ /^[ \t]*\|[ \t]*(Last modified|Last updated|Written)[ \t]*\|[^|]*\|[ \t]*$/) {
                                                                              nmod++; modln = NR; modbold = 0; next }
        }
        END { printf "%d %d %d %d %d %d\n", nrev+0, revln+0, revbold+0, nmod+0, modln+0, modbold+0 }
    ' "$src" 2>/dev/null)" || scan=""
    if [ -z "$scan" ]; then
        shout "ERROR $base: header scan failed (awk could not read the file) — nothing written"
        n_error=$((n_error+1)); return
    fi

    local nrev revln revbold nmod modln modbold
    read -r nrev revln revbold nmod modln modbold <<<"$scan"
    case "${nrev:-x}" in ''|*[!0-9]*) nrev=0 ;; esac
    case "${nmod:-x}" in ''|*[!0-9]*) nmod=0 ;; esac

    if [ "$nrev" -eq 0 ]; then
        shout "ERROR $base: no §11.4.44 Revision header within the first ${HEADER_WINDOW} lines — nothing written (this script never creates a header; authoring one is a separate, deliberate §11.4.44 operation)"
        n_error=$((n_error+1)); return
    fi
    if [ "$nrev" -gt 1 ]; then
        shout "ERROR $base: ${nrev} Revision header lines within the first ${HEADER_WINDOW} lines — ambiguous, nothing written"
        n_error=$((n_error+1)); return
    fi
    if [ "$nmod" -eq 0 ]; then
        shout "ERROR $base: a Revision header but no 'Last modified' / 'Last updated' / 'Written' row within the first ${HEADER_WINDOW} lines — nothing written (§11.4.44 requires both fields; measured 2026-12-03: 26 documents here are in this state, most carrying '| Created |' instead)"
        n_error=$((n_error+1)); return
    fi
    if [ "$nmod" -gt 1 ]; then
        shout "ERROR $base: ${nmod} last-modified lines within the first ${HEADER_WINDOW} lines — ambiguous, nothing written"
        n_error=$((n_error+1)); return
    fi

    # The writer's own guard: neither replaced line may lie inside pi's frontmatter, whatever the
    # scan above returned (the write-path counterpart of pi_frontmatter.write_guarded).
    if [ "$revln" -le "$fm_end" ] || [ "$modln" -le "$fm_end" ]; then
        shout "ERROR $base: a header line ${revln}/${modln} lies inside the frontmatter (ends at line ${fm_end}) — nothing written"
        n_error=$((n_error+1)); return
    fi

    local rev_line mod_line
    rev_line="$(sed -n "${revln}p" "$src")"
    mod_line="$(sed -n "${modln}p" "$src")"

    # --- Revision --------------------------------------------------------------------------
    local rev_pre rev_val rev_post new_rev_line
    if [ "$revbold" = "1" ]; then
        split_bold "$rev_line" '**Revision:**'
        rev_pre="$SPLIT_PRE"; rev_val="$SPLIT_VAL"; rev_post="$SPLIT_POST"
    else
        split_row "$rev_line"
        rev_pre="${SPLIT_PRE}${SPLIT_LEAD}"; rev_val="$SPLIT_VAL"; rev_post="${SPLIT_TRAIL}${SPLIT_POST}"
    fi
    case "$rev_val" in
        ''|*[!0-9]*)
            shout "ERROR $base: the Revision value '${rev_val}' is not a positive integer — nothing written"
            n_error=$((n_error+1)); return ;;
    esac
    if [ "$rev_val" -lt 1 ]; then
        shout "ERROR $base: the Revision value '${rev_val}' is not a POSITIVE integer (§11.4.44: monotonic positive integer) — nothing written"
        n_error=$((n_error+1)); return
    fi
    local new_rev=$((rev_val + 1))
    # rev_post keeps what follows the value: trailing blanks and, in a CRLF file, the CR (the bold
    # form lost it before review round 4, M4; F27j / F27l pin both forms).
    new_rev_line="${rev_pre}${new_rev}${rev_post}"

    # --- last modified ---------------------------------------------------------------------
    local mod_pre mod_val mod_post new_mod_line old_prefix tail shape new_prefix new_val
    if [ "$modbold" = "1" ]; then
        split_bold "$mod_line" '**Last modified:**'
        mod_pre="$SPLIT_PRE"; mod_val="$SPLIT_VAL"; mod_post="$SPLIT_POST"
    else
        split_row "$mod_line"
        mod_pre="${SPLIT_PRE}${SPLIT_LEAD}"; mod_val="$SPLIT_VAL"; mod_post="${SPLIT_TRAIL}${SPLIT_POST}"
    fi
    if ! parse_ts "$mod_val"; then
        shout "ERROR $base: the last-modified value '${mod_val}' does not begin with a recognised timestamp (expected ISO-8601 'YYYY-MM-DDTHH:MM:SSZ', 'YYYY-MM-DD HH:MM UTC', or 'YYYY-MM-DD') — nothing written"
        n_error=$((n_error+1)); return
    fi
    old_prefix="$TS_PREFIX"; tail="$TS_TAIL"; shape="$TS_SHAPE"

    # --- the canon's no-op window (§11.4.44) -----------------------------------------------
    if [ "$FORCE" -eq 0 ] && [ "$WINDOW" -gt 0 ] && [ "$shape" = "iso-z" ]; then
        local old_epoch now_epoch
        if old_epoch="$(date -u -d "$old_prefix" +%s 2>/dev/null)" && [ -n "$old_epoch" ]; then
            now_epoch="$(date -u +%s)"
            if [ "$old_epoch" -le "$now_epoch" ] && [ $((now_epoch - old_epoch)) -lt "$WINDOW" ]; then
                say "NOOP $base: revision ${rev_val}, last modified ${old_prefix} is $((now_epoch - old_epoch))s old (within the ${WINDOW}s window; --force bumps anyway)"
                n_noop=$((n_noop+1)); return
            fi
        fi
    fi

    new_prefix="$(render_ts)" || {
        shout "ERROR $base: cannot render a '${shape}' timestamp — nothing written"
        n_error=$((n_error+1)); return
    }
    new_val="${new_prefix}${tail}"
    new_mod_line="${mod_pre}${new_val}${mod_post}"

    if [ "$DRY" -eq 1 ]; then
        say "BUMP(dry-run) $base: revision ${rev_val} -> ${new_rev}; last modified '${mod_val}' -> '${new_val}'"
        n_bump=$((n_bump+1)); return
    fi

    # --- write: exactly two lines replaced, every other byte identical ----------------------
    # The new bytes are built in temp files (TMPDIR) from the snapshot; pi_frontmatter.py --commit
    # writes them to the document only if it still holds the snapshot's bytes.
    local repl out old_lines new_lines nonl commit_err
    # The writer would refuse a read-only document anyway; say so before doing any work.
    if [ ! -w "$target" ]; then
        shout "ERROR $base: the document is not writable — nothing written"
        n_error=$((n_error+1)); return
    fi
    if [ ! -f "$PF_WRITER" ]; then
        shout "ERROR $base: the writer ${PF_WRITER} is missing — nothing written"
        n_error=$((n_error+1)); return
    fi
    repl="$(mktemp "${TMPDIR:-/tmp}/.doc_revision_bump.repl.XXXXXX")" || {
        shout "ERROR $base: cannot create a replacement buffer — nothing written"
        n_error=$((n_error+1)); return
    }
    TMP_FILES+=("$repl")
    out="$(mktemp "${TMPDIR:-/tmp}/.doc_revision_bump.out.XXXXXX")" || {
        shout "ERROR $base: cannot create an output buffer — nothing written"
        n_error=$((n_error+1)); return
    }
    TMP_FILES+=("$out")
    if ! printf '%s\n%s\n' "$new_rev_line" "$new_mod_line" >"$repl"; then
        shout "ERROR $base: cannot write the replacement buffer — nothing written"
        n_error=$((n_error+1)); return
    fi
    # A document whose last line has no terminating newline keeps that shape: awk cannot tell,
    # so the caller measures it and asks for the last record to be printed without a newline.
    nonl=0
    if [ -n "$(tail -c 1 -- "$src" 2>/dev/null)" ]; then nonl=1; fi
    if ! awk -v rl="$revln" -v ml="$modln" -v nonl="$nonl" '
            NR == FNR { repl[FNR] = $0; next }
            { line[FNR] = $0; n = FNR }
            END {
                for (i = 1; i <= n; i++) {
                    s = line[i]
                    if (i == rl)      s = repl[1]
                    else if (i == ml) s = repl[2]
                    if (i == n && nonl == 1) printf "%s", s
                    else                     print s
                }
            }
        ' "$repl" "$src" >"$out"; then
        shout "ERROR $base: rewrite failed — original left untouched"
        n_error=$((n_error+1)); return
    fi
    old_lines="$(wc -l <"$src")"
    new_lines="$(wc -l <"$out")"
    if [ "$old_lines" != "$new_lines" ]; then
        shout "ERROR $base: the rewrite would change the line count (${old_lines} -> ${new_lines}) — original left untouched"
        n_error=$((n_error+1)); return
    fi
    if ! commit_err="$(python3 "$PF_WRITER" --commit "$target" "$src" "$out" 2>&1)"; then
        shout "ERROR $base: ${commit_err#pi_frontmatter --commit: } — original left untouched"
        n_error=$((n_error+1)); return
    fi
    say "BUMP $base: revision ${rev_val} -> ${new_rev}; last modified '${mod_val}' -> '${new_val}'"
    n_bump=$((n_bump+1))
    BUMPED_TARGETS+=("$target")
}

BUMPED_TARGETS=()
for arg in "$@"; do
    bump_one "$arg"
done

# README doc-link row refresh (§11.4.57 / §11.4.212). The README table quotes each tracked document's
# own revision; it used to be regenerated only by sync_issues_docs.sh, so a direct bump of e.g.
# docs/CONTINUATION.md left the row stale and cm_readme_doc_link_freshness FAILed. Regenerate it here,
# but only when a document of THIS repository was written (never a document elsewhere, never dry-run).
README_GEN="$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")/update_readme_doc_links.sh"
if [ "${#BUMPED_TARGETS[@]}" -gt 0 ] && [ -f "$README_GEN" ]; then
    gen_root="$(cd -- "$(dirname -- "$README_GEN")/../.." && pwd -P)"
    refresh=0
    for t in "${BUMPED_TARGETS[@]}"; do
        case "$t" in "$gen_root"/docs/*) refresh=1 ;; esac
    done
    if [ "$refresh" -eq 1 ]; then
        bash "$README_GEN" --quiet >/dev/null 2>&1; gen_rc=$?
        case "$gen_rc" in
            0) say "README doc-link rows refreshed" ;;
            3) say "README doc-link rows refreshed; some document lacks a §11.4.44 header (run update_readme_doc_links.sh)" ;;
            *) shout "WARN: README doc-link refresh failed (rc=${gen_rc}); run scripts/testing/update_readme_doc_links.sh"; n_error=$((n_error+1)) ;;
        esac
    fi
fi

say "summary: bumped=${n_bump} noop=${n_noop} refused=${n_refuse} error=${n_error}"
[ $((n_refuse + n_error)) -gt 0 ] && exit 1
exit 0
