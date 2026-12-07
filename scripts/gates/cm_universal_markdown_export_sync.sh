#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_universal_markdown_export_sync.sh — CM-UNIVERSAL-MARKDOWN-EXPORT-SYNC gate
# (§11.4.65 / §11.4.60).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.65 requires every in-scope Markdown document to travel with its rendered
# siblings, and §11.4.60 makes that a COMPOSITE invariant measured by mtime:
#
#   "every document class ... MUST be in sync across `.md` + `.html` + `.pdf` ...
#    the composite pre-build gate ... FAILs the build if ANY `.html` or `.pdf`
#    mtime is older than its `.md`."
#
# A stale render is a §11.4 PASS-bluff at the documentation layer: readers and
# reviewers are shown an older document than the one the author wrote.
#
# Checks:
#   C0 control needle — a synthetic document pair (one render OLDER than its
#      Markdown, one render MISSING) is run through the SAME detector. If the
#      detector does not see both, the gate is BLIND (exit 2): a clean reading
#      would then prove nothing (§11.4.201(6)-(7)).
#   C1 at least one declared-scope document exists; none ⇒ SKIP 3 (absent
#      subject, never PASS).
#   C2 every PRESENT declared-scope document has every declared format.
#      (A scope member that does not exist is reported as an honest gap, and
#      optionally FAILs via CM_EXPORT_SCOPE_MISSING_FAIL=1.)
#   C3 every declared-scope render is at least as new as its Markdown.
#   C4 the PARITY SWEEP: for every Markdown file under the parity globs that HAS
#      a render, the render is at least as new — this is the §11.4.60 composite
#      clause and it covers documents a consumer never enumerated.
#   C5 the sweep enumerates at least one Markdown file; zero is BLIND
#      (§11.4.201(6)), never a vacuous PASS.
#
# ── Out-of-the-box (no project literals) ────────────────────────────────────
#   The first five are TEST SEAMS (§11.4.201(6)-(8)): each selects what is
#   scanned or which renders are demanded, so an ambient value could answer a
#   real stale-render FAIL as PASS or SKIP. All five are honoured only under
#   HELIX_TEST_MODE=1 via scripts/lib/gate_env_override.sh; a caller uses the
#   --root / --scope / --formats / --globs flags instead.
#   CM_EXPORT_ROOT             project root (default: git top-level of $PWD,
#                              else the tree above this script)
#   CM_EXPORT_SCOPE            space-separated in-scope Markdown paths that MUST
#                              carry every format when present. Default: the
#                              §11.4.60 core six —
#                              docs/Issues.md docs/Issues_Summary.md
#                              docs/Fixed.md docs/Fixed_Summary.md
#                              docs/CONTINUATION.md README.md
#   CM_EXPORT_FORMATS          render extensions (default "html pdf")
#   CM_EXPORT_PARITY_GLOBS     space-separated directories swept by C4
#                              (default "docs")
#   CM_EXPORT_SKIP_REGEX       ERE of Markdown paths the sweep ignores
#                              (default: none — set it for vendored trees)
#   CM_EXPORT_SCOPE_MISSING_FAIL  1 = a declared scope member that is absent is
#                              a FAIL (default 0 = honest gap). Strictness-only
#                              and therefore NOT guarded: it can only add a FAIL
#                              (allowlist row, config/gate_env_allowlist.tsv).
#   CM_EXPORT_QUIET            suppress the per-document lines (output only)
# Nothing here knows a consumer's project name, host or directory layout: a
# consumer with different document names passes --scope / --globs.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
# mtime parity proves the render was PRODUCED AFTER the Markdown; it does not
# prove the render is READABLE, complete or visually faithful (§11.4.168 owns
# that) and it cannot see a render produced from a different document with a
# newer clock. A comparison-equal mtime passes: `touch`-based pipelines write
# both files in the same second and refusing that would be the §11.4.201(1)
# false-positive failure.
#
# ── Usage ──────────────────────────────────────────────────────────────────
#   cm_universal_markdown_export_sync.sh [--root DIR] [--scope "PATH ..."]
#                                        [--formats "html pdf"] [--quiet]
#     -h|--help  print this header
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   The Markdown files and their rendered siblings; the environment variables
#   above.
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` per check, one line per stale or missing render, the
#   number of pairs examined, a summary line.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   Read-only over the project; the needle pair lives in a `mktemp -d` removed
#   on exit. bash, find, stat, mktemp. Parses clean under `bash -n`.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §11.4.65 (exported-document coverage), §11.4.60 (composite sync + this
#   gate's clause), §11.4.12 / §11.4.53 / §11.4.56 / §11.4.59 / §11.4.44
#   (per-class anchors), §11.4.168 (independent visual validation — the
#   LEGIBILITY half this gate does not claim), §11.4.201(1)/(6)/(7), §1.1
#   (paired mutation: cm_universal_markdown_export_sync_mutation_test.sh),
#   §11.4.18 (guide: docs/scripts/cm_universal_markdown_export_sync.md),
#   §11.4.177 (paths are consumer DATA).
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (no in-scope document present) · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-UNIVERSAL-MARKDOWN-EXPORT-SYNC"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set ROOT CM_EXPORT_ROOT '' value
cm_gate_env_set SCOPE CM_EXPORT_SCOPE 'docs/Issues.md docs/Issues_Summary.md docs/Fixed.md docs/Fixed_Summary.md docs/CONTINUATION.md README.md' value
cm_gate_env_set FORMATS CM_EXPORT_FORMATS 'html pdf' value
cm_gate_env_set GLOBS CM_EXPORT_PARITY_GLOBS docs value
cm_gate_env_set SKIP_REGEX CM_EXPORT_SKIP_REGEX '' value
SCOPE_MISSING_FAIL="${CM_EXPORT_SCOPE_MISSING_FAIL:-0}"
QUIET="${CM_EXPORT_QUIET:-0}"

while [ $# -gt 0 ]; do
    case "$1" in
        --root)    [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --scope)   [ $# -ge 2 ] || { echo "${GATE}: --scope needs a value" >&2; exit 64; }; SCOPE="$2"; shift 2 ;;
        --formats) [ $# -ge 2 ] || { echo "${GATE}: --formats needs a value" >&2; exit 64; }; FORMATS="$2"; shift 2 ;;
        --globs)   [ $# -ge 2 ] || { echo "${GATE}: --globs needs a value" >&2; exit 64; }; GLOBS="$2"; shift 2 ;;
        --quiet)   QUIET=1; shift ;;
        -h|--help) sed -n '1,110p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

[ -n "$ROOT" ] || ROOT="$(git rev-parse --show-toplevel 2>/dev/null || true)"
[ -n "$ROOT" ] || ROOT="$(cd "$HERE/../.." && pwd)"
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"

FAILN=0
say()   { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass()  { say "✅ PASS  $1"; }
fail()  { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
gap()   { say "ℹ️  INFO  $1"; }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }
skip()  { echo "${GATE}: SKIP -- $1"; exit 3; }

command -v find >/dev/null 2>&1 || blind "find is required"
command -v stat >/dev/null 2>&1 || blind "stat is required"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_export.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${WORK:?}"' EXIT

# comparator <markdown> <formats> : prints STALE<TAB><path> for an older render
# and MISSING<TAB><path> for an absent one, using the SAME stat comparison the
# real sweep uses.
comparator() {
    local md="$1" first=1 fmt exp
    for fmt in $2; do
        exp="${md%.md}.$fmt"
        if [ ! -f "$exp" ]; then
            printf 'MISSING\t%s\n' "$exp"
        elif [ "$exp" -ot "$md" ]; then
            printf 'STALE\t%s\n' "$exp"
        fi
        first=0
    done
}

# ── C0 control needle ──────────────────────────────────────────────────────
printf '# needle\n\nbody\n' > "$WORK/needle.md"
sleep 1
printf '<html>needsle</html>\n' > "$WORK/needle.html"     # render is NEWER: fine
printf '%%PDF needle\n' > "$WORK/needle.pdf"               # then backdate one
touch -d '2000-01-01T00:00:00Z' "$WORK/needle.pdf" 2>/dev/null || true
needle_out=$(comparator "$WORK/needle.md" "$FORMATS")
needle_stale=$(printf '%s\n' "$needle_out" | grep -c '^STALE' || true)
# Second needle: a MISSING render must be seen too.
printf '# needle2\n\nbody\n' > "$WORK/needle2.md"
needle2_out=$(comparator "$WORK/needle2.md" "$FORMATS")
needle_missing=$(printf '%s\n' "$needle2_out" | grep -c '^MISSING' || true)
want_missing=0
for _fmt in $FORMATS; do want_missing=$((want_missing + 1)); done
if [ "$needle_stale" -lt 1 ] || [ "$needle_missing" -ne "$want_missing" ]; then
    blind "control needle not seen (stale ${needle_stale}/>=1, missing ${needle_missing}/${want_missing}) — the comparator is blind, so a clean sweep proves nothing (§11.4.201(6))"
fi
pass "C0 control needle: the comparator sees a backdated render and an absent render"

# ── C1 scope presence ──────────────────────────────────────────────────────
present=0; pairs=0
for rel in $SCOPE; do
    abs="$ROOT/$rel"
    if [ -f "$abs" ]; then present=$((present + 1)); fi
done
if [ "$present" -eq 0 ]; then
    skip "none of the declared in-scope documents exist (${SCOPE}) — absent subject, never PASS"
fi

# ── C2/C3 declared scope ───────────────────────────────────────────────────
for rel in $SCOPE; do
    abs="$ROOT/$rel"
    if [ ! -f "$abs" ]; then
        if [ "$SCOPE_MISSING_FAIL" = "1" ]; then
            fail "C2 declared in-scope document absent: $rel (§11.4.60)"
        else
            gap "C2 declared in-scope document absent: $rel — honest gap, not a PASS"
        fi
        continue
    fi
    out=$(comparator "$abs" "$FORMATS")
    if [ -z "$out" ]; then
        pairs=$((pairs + $(printf '%s\n' "$FORMATS" | wc -w)))
        pass "C2/C3 $rel: every declared format present and at least as new"
        continue
    fi
    while IFS=$'\t' read -r state path; do
        case "$state" in
            MISSING) fail "C2 ${path#$ROOT/} absent — §11.4.65 requires every declared format for an in-scope document" ;;
            STALE)   fail "C3 ${path#$ROOT/} is OLDER than $rel (stale render, §11.4.60 mtime parity)" ;;
        esac
    done <<< "$out"
done

# ── C4 parity sweep over every Markdown under the parity globs ─────────────
found=0; swept=0
for dir in $GLOBS; do
    abs_dir="$ROOT/$dir"
    [ -d "$abs_dir" ] || continue
    while IFS= read -r md; do
        found=$((found + 1))
        rel_md="${md#$ROOT/}"
        if [ -n "$SKIP_REGEX" ] && printf '%s' "$rel_md" | grep -Eq -- "$SKIP_REGEX"; then
            continue
        fi
        out=$(comparator "$md" "$FORMATS")
        [ -z "$out" ] && continue
        while IFS=$'\t' read -r state path; do
            case "$state" in
                STALE)   swept=$((swept + 1)); fail "C4 ${path#$ROOT/} is OLDER than $rel_md (stale render, §11.4.60)" ;;
                MISSING) : ;;  # C4 judges only pairs that EXIST (§11.4.60 mtime clause)
            esac
        done <<< "$out"
    done < <(find "$abs_dir" -type f -name '*.md' 2>/dev/null)
done

if [ "$found" -eq 0 ]; then
    blind "the parity sweep found zero Markdown files under (${GLOBS}) — an empty sweep is BLIND, never PASS (§11.4.201(6))"
fi
if [ "$swept" -eq 0 ]; then
    pass "C4 parity sweep: ${found} Markdown file(s) under (${GLOBS}), no existing render is older than its source"
else
    echo "❌ C4 parity sweep: ${swept} stale render(s) across ${found} Markdown file(s)"
fi

echo "── ${GATE}: ${present} in-scope document(s), ${found} swept Markdown file(s), ${FAILN} violation(s)"
[ "$FAILN" -eq 0 ] || exit 1
say "✅ ${GATE}: PASS"
exit 0
