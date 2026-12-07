#!/usr/bin/env bash
# cm_extension_catalog_documented.sh — CM-EXTENSION-CATALOG-DOCUMENTED gate
# (§11.4.228(C)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.228(C) makes the extensions catalog a documented artifact with a
# mechanically readable per-platform matrix:
#
#   "The extensions catalog MUST: 1. Carry a **per-platform compatibility
#    matrix** (rows = extensions, columns = governed platforms, cells =
#    compatibility status from the closed vocabulary in clause (A)(1)) —
#    readable at a glance. A cell with no recorded status is `UNTESTED` by
#    default, never silently assumed compatible. … 3. Include **liveliness
#    testing evidence per platform** …"
#
# and names this gate: "the extensions catalog exists, carries a per-platform
# compatibility matrix …; a stale catalog with extension drift → FAIL".
#
# This gate asserts the STRUCTURAL half — the half a machine can decide without
# trusting a probe:
#
#   C1 the catalog exists at the declared path;
#   C2 a `Per-platform compatibility matrix` section exists;
#   C3 its header declares the four §11.4.228(A)(1) GOVERNED platforms
#      (Claude Code, OpenCode, Gemini CLI, Qwen Code). Extra columns are
#      allowed — the anchor's list is a MINIMUM, not a maximum;
#   C4 every data row carries exactly one cell per column (a short row silently
#      drops a platform, which is the drift this gate exists to catch);
#   C5 every data cell is in the §11.4.228(A)(1) CLOSED vocabulary
#      {SUPPORTED, UNTESTED, UNSUPPORTED, CONFIG-ONLY} — an invented status
#      (e.g. "yes", "ok", "partial") is a classification the anchor does not
#      define;
#   C6 a `Liveness evidence` section exists (clause (C)(3)).
#
# ── What this gate does NOT assert (§11.4.6 honest boundary) ────────────────
# It does not prove any cell TRUE. §11.4.228(A)(1) requires a `SUPPORTED` cell
# to rest on a recorded per-platform liveness probe, and §11.4.228(C)(2)/(4)
# require the four-format export (`§11.4.65`) and the §11.4.86 fingerprint
# freshness. Those are DIFFERENT seams with different evidence classes
# (§11.4.226) — the cell-truth seam belongs to `CM-EXTENSION-PER-PLATFORM-COMPAT`
# and the export/freshness seam to the export-freshness family. Claiming them
# here would be a metadata-only PASS, which §11.4 forbids.
#
# ── Control needle (§11.4.201(6)/(7)(b)) ────────────────────────────────────
# The parser is certified on a synthetic catalog BEFORE the real one is judged:
# a known-good row must yield the expected cell count, and a planted
# out-of-vocabulary cell MUST be reported. If either needle is missed the gate
# reports BLIND (exit 2) — an unparseable table and an absent table produce the
# same quiet zero otherwise (§11.4.201(6)).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_extension_catalog_documented.sh [--root <root>] [--catalog <path>] [--quiet]
#     --root DIR       project root (default: this script's repository)
#     --catalog PATH   catalog file, absolute or root-relative (default
#                      docs/extensions/EXTENSIONS_CATALOG.md)
#     --quiet          suppress PASS lines (FAIL/BLIND are always printed)
#     -h|--help        print this header
#   CM_EXTENSION_CATALOG  optional catalog-path override (same meaning as
#   --catalog; the §1.1 harness pins it so a mutant gate is judged against the
#   SAME real catalog rather than silently reverting to a default path).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `✅ PASS` / `❌ FAIL` line per check, the matrix census, then a summary.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only. The needle catalog is a `mktemp -d` file, removed on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp, awk. Parses clean under `bash -n` (§11.4.67).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.228(C) (the anchor), §11.4.228(A)(1) (the closed vocabulary),
#   §11.4.201(1)(6)(7) (no false refusal / false-null / needle), §11.4.226
#   (evidence class), §11.4.6, §1.1 (paired mutation:
#   cm_extension_catalog_documented_mutation_test.sh, which was RUN).
#   Guide: docs/scripts/cm_extension_catalog_documented.md.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND (instrument/catalog unusable) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-EXTENSION-CATALOG-DOCUMENTED"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# verdict-affecting ambient override is guarded (§11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1; anything else is
# IGNORED and the real default used (fail closed). The catalog decides which document is inspected, so a stray value could
# point the gate at a hand-picked file. The value stays a VALUE: it is ROOT-relative unless it is absolute, and resolving it
# against the caller's cwd would silently change what it means.
_ge_lib="$HERE/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
ROOT="$(cd "$HERE/../.." && pwd)"
cm_gate_env_set CATALOG CM_EXTENSION_CATALOG "docs/extensions/EXTENSIONS_CATALOG.md" value
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --catalog) [ $# -ge 2 ] || { echo "${GATE}: --catalog needs a value" >&2; exit 64; }; CATALOG="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,90p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
command -v python3 >/dev/null 2>&1 || { echo "${GATE}: BLIND -- python3 required by the matrix parser" >&2; exit 2; }
case "$CATALOG" in
    /*) CATALOG_ABS="$CATALOG" ;;
    *)  CATALOG_ABS="$ROOT/$CATALOG" ;;
esac

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

VOCAB="SUPPORTED UNTESTED UNSUPPORTED CONFIG-ONLY"
MIN_PLATFORMS="Claude Code|OpenCode|Gemini CLI|Qwen Code"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_ext_catalog.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${TMP:?}"' EXIT

# matrix_parse <file> : emit machine lines describing the FIRST per-platform
# matrix table found after a `Per-platform compatibility matrix` heading:
#   MATRIX-SECTION <n>          the section heading was seen (n = its line)
#   MATRIX-HDR <c1>|<c2>|…      the header row cells
#   MATRIX-ROW <n> <cells>      a data row (cells = count)
#   MATRIX-BAD <n> <cell>       a data cell outside the closed vocabulary
#   MATRIX-NOTABLES             the section exists but holds no table
matrix_parse() {
    python3 - "$1" "$VOCAB" <<'PY'
import sys
path, vocab = sys.argv[1], sys.argv[2].split()
vocab = set(vocab)
try:
    lines = open(path, encoding="utf-8", errors="replace").read().split("\n")
except OSError as exc:
    sys.stderr.write("cannot read %s: %s\n" % (path, exc))
    sys.exit(2)

def section_start(needle):
    for i, L in enumerate(lines, 1):
        s = L.strip()
        if s.startswith("#") and needle.lower() in s.lower():
            return i
    return None

start = section_start("per-platform compatibility matrix")
if start:
    print("MATRIX-SECTION %d" % start)
    rows = []
    for L in lines[start:]:
        s = L.strip()
        if s.startswith("## ") and "per-platform compatibility matrix" not in s.lower():
            break
        if s.startswith("|"):
            rows.append([c.strip() for c in s.strip("|").split("|")])
        elif rows and not s:
            break
    # rows[0] = header, rows[1] = the --- separator, rows[2:] = data
    if len(rows) >= 2:
        print("MATRIX-HDR " + "|".join(rows[0]))
        for idx, r in enumerate(rows[2:], 1):
            print("MATRIX-ROW %d %d" % (idx, len(r)))
            for cell in r[1:]:
                if cell not in vocab:
                    print("MATRIX-BAD %d %s" % (idx, cell))
    else:
        print("MATRIX-NOTABLES")

live = section_start("liveness evidence")
if live:
    print("LIVENESS-SECTION %d" % live)
PY
}

# ── Control needle: certify the parser in BOTH directions ───────────────────
{
    printf '# needle catalog\n'
    printf '## Per-platform compatibility matrix\n\n'
    printf '| Extension | Claude Code | OpenCode | Gemini CLI | Qwen Code |\n'
    printf '| --- | --- | --- | --- | --- |\n'
    printf '| needle-good | CONFIG-ONLY | UNTESTED | UNSUPPORTED | SUPPORTED |\n'
    printf '| needle-bad | yes | UNTESTED | UNSUPPORTED | SUPPORTED |\n'
    printf '\n## Liveness evidence\n\nneedle\n'
} > "${TMP:?}/needle.md"

needle_out="$(matrix_parse "${TMP:?}/needle.md" 2>/dev/null)" || blind "the matrix parser failed on its own needle catalog"
needle_rows="$(printf '%s\n' "$needle_out" | awk '$1=="MATRIX-ROW"' | wc -l | tr -d ' ')"
needle_bad="$(printf '%s\n' "$needle_out" | awk '$1=="MATRIX-BAD"' | wc -l | tr -d ' ')"
needle_live="$(printf '%s\n' "$needle_out" | awk '$1=="LIVENESS-SECTION"' | wc -l | tr -d ' ')"
[ "${needle_rows:-0}" -eq 2 ] \
    || blind "needle: the parser saw ${needle_rows:-0} data rows in a table with exactly 2 — it cannot read the matrix it judges"
[ "${needle_bad:-0}" -eq 1 ] \
    || blind "needle: the parser saw ${needle_bad:-0} out-of-vocabulary cells where exactly 1 was planted — it cannot distinguish a valid status from an invented one"
[ "${needle_live:-0}" -eq 1 ] \
    || blind "needle: the parser did not find the planted Liveness evidence section"
pass "C0 control needle: the matrix parser reads rows, flags an invented status, and finds the liveness section"

# ── C1: the catalog exists ──────────────────────────────────────────────────
if [ ! -f "$CATALOG_ABS" ]; then
    fail "C1 no extensions catalog at $CATALOG_ABS — §11.4.228(B)(3) makes the catalog the single source of truth for 'what extensions exist'"
    echo "----------------------------------------------------------------------"
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
pass "C1 extensions catalog present at $CATALOG_ABS"

parsed="$(matrix_parse "$CATALOG_ABS")" || blind "the matrix parser could not read $CATALOG_ABS"

# ── C2: the matrix section AND a readable header row ────────────────────────
# One fact, one check: the section and its header row are the same obligation
# (§11.4.228(C)(1)) — a section with no table cannot be read "at a glance", and
# a header row cannot exist outside the section. Two checks over one fact would
# leave one of them unable to fail on its own inputs, which is exactly what the
# paired §1.1 mutation exposes; the message distinguishes the two causes.
sec_line="$(printf '%s\n' "$parsed" | awk '$1=="MATRIX-SECTION"{print $2}' | head -1)"
hdr="$(printf '%s\n' "$parsed" | awk '$1=="MATRIX-HDR"{ $1=""; sub(/^ /,""); print }' | head -1)"
# ONE decider for the ONE fact: the cause is composed, then decided once. Two
# separate FAIL branches here would each be unreachable on the other's inputs —
# and a check that cannot fail independently is what the paired §1.1 mutation
# exposes (measured: both branches survived their own mutants before this shape).
matrix_problem=""
[ -n "$sec_line" ] || matrix_problem="no 'Per-platform compatibility matrix' section"
if [ -z "$matrix_problem" ] && [ -z "$hdr" ]; then
    matrix_problem="the 'Per-platform compatibility matrix' section (line $sec_line) holds no readable markdown table header"
fi
if [ -n "$matrix_problem" ]; then
    fail "C2 ${matrix_problem} — §11.4.228(C)(1) requires the matrix 'readable at a glance'"
else
    pass "C2 per-platform matrix section present (line $sec_line) with a readable header row"
fi

# ── C3: the governed platform columns ───────────────────────────────────────
if [ -z "$hdr" ]; then
    : # already reported by C2; the column set needs a header to be judged
else
    missing=""
    IFS='|' read -r -a _cols <<< "$hdr"
    IFS='|' read -r -a _want <<< "$MIN_PLATFORMS"
    for w in "${_want[@]}"; do
        found=0
        for c in "${_cols[@]}"; do
            # trim
            cc="$(printf '%s' "$c" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
            [ "$cc" = "$w" ] && { found=1; break; }
        done
        [ "$found" -eq 1 ] || missing="$missing '$w'"
    done
    if [ -z "$missing" ]; then
        pass "C3 matrix declares all four §11.4.228(A)(1) governed platform columns (${#_cols[@]} column(s) in total)"
    else
        fail "C3 matrix is missing governed platform column(s):$missing — §11.4.228(A)(1) names them as the minimum"
    fi
fi

# ── C4/C5: row width and closed-vocabulary cells ────────────────────────────
ncols=0
[ -n "$hdr" ] && ncols="$(printf '%s' "$hdr" | awk -F'|' '{print NF}')"
row_lines="$(printf '%s\n' "$parsed" | awk '$1=="MATRIX-ROW"')"
n_rows="$(printf '%s' "$row_lines" | grep -c . || true)"
if [ -n "$matrix_problem" ]; then
    # No matrix to count rows in: C2 owns that failure and named it. A second
    # check failing for the same cause would be unreachable on its own inputs —
    # the dead-check shape the paired §1.1 mutation exposes.
    pass "C4 row width not judged: no readable matrix (owned by C2)"
elif [ "${n_rows:-0}" -eq 0 ]; then
    fail "C4 the matrix has no data rows — an empty matrix documents nothing"
else
    short_rows="$(printf '%s\n' "$row_lines" | awk -v want="$ncols" '$3!=want {printf "%s(row %s has %s of %s)", (sep++?" ":""), $2, $3, want}')"
    if [ -z "$short_rows" ]; then
        pass "C4 every one of the ${n_rows} data row(s) carries one cell per column (${ncols})"
    else
        fail "C4 matrix row(s) do not match the ${ncols} header columns: ${short_rows} — a short row silently drops a platform"
    fi
fi
bad_cells="$(printf '%s\n' "$parsed" | awk '$1=="MATRIX-BAD"{printf "%s(row %s: %s)", (sep++?" ":""), $2, $3}')"
if [ -n "$matrix_problem" ]; then
    # No matrix to judge cells in: C2 owns that failure and named it. A second
    # check failing for the same cause would be unreachable on its own inputs.
    pass "C5 cell vocabulary not judged: no readable matrix (owned by C2)"
elif [ -z "$bad_cells" ]; then
    pass "C5 every matrix cell is in the closed §11.4.228(A)(1) vocabulary {$VOCAB}"
else
    fail "C5 cell(s) outside the closed vocabulary {$VOCAB}: ${bad_cells} — an invented status is not a §11.4.228(A)(1) classification"
fi

# ── C6: liveness evidence section ───────────────────────────────────────────
if printf '%s\n' "$parsed" | grep -q '^LIVENESS-SECTION '; then
    pass "C6 'Liveness evidence' section present (line $(printf '%s\n' "$parsed" | awk '$1=="LIVENESS-SECTION"{print $2}' | head -1))"
else
    fail "C6 no 'Liveness evidence' section — §11.4.228(C)(3) requires per extension × platform probe evidence"
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- $FAILN check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — the extensions catalog carries a complete, closed-vocabulary per-platform matrix with a liveness section"
exit 0
