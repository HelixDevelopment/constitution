#!/usr/bin/env bash
# cm_universal_markdown_export_sync_mutation_test.sh — §1.1 paired mutation test
# for CM-UNIVERSAL-MARKDOWN-EXPORT-SYNC.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves scripts/gates/cm_universal_markdown_export_sync.sh CAN fail. Per D43
# every mutation plants a REAL violation in a private scratch TREE (a document
# whose rendered sibling is genuinely older or genuinely absent), never by
# rewriting a document the gate reads in place. Per §11.4.201(1) a golden-FALSE
# tree proves the gate does not refuse a clean project.
#
# Cases: M0 the consumer tree PASSes · M1 golden-FALSE clean scratch tree PASS ·
#        M2 a backdated render of an in-scope document ⇒ FAIL · M3 an in-scope
#        document missing one format ⇒ FAIL · M4 a backdated render found only by
#        the PARITY SWEEP (a document the scope never names) ⇒ FAIL (proves C4
#        binds) · M5 no in-scope document at all ⇒ SKIP 3 · M6 a tree with no
#        Markdown under the parity globs ⇒ BLIND 2.
#
# ── Usage ──────────────────────────────────────────────────────────────────
#   cm_universal_markdown_export_sync_mutation_test.sh [--root DIR] [--quiet]
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   The gate under test and the consumer tree (read-only). CM_EXPORT_SCOPE /
#   CM_EXPORT_FORMATS / CM_EXPORT_PARITY_GLOBS are honoured by the gate.
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   One `✅`/`❌` line per case, then the §1.1 verdict.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   Writes only under a mktemp dir, removed on exit. bash, touch, mktemp.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §1.1, §11.4.65, §11.4.60, §11.4.201(1)/(6), §11.4.115(F),
#   CM-UNIVERSAL-MARKDOWN-EXPORT-SYNC,
#   docs/scripts/cm_universal_markdown_export_sync.md, §11.4.18.
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 every case behaved as required · 1 a case misbehaved · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="$HERE/cm_universal_markdown_export_sync.sh"
ROOT=""
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root)  [ $# -ge 2 ] || { echo "usage: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,40p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -n "$ROOT" ] || ROOT="$(cd "$HERE/../.." && pwd)"
[ -d "$ROOT" ] || { echo "root not found: $ROOT" >&2; exit 2; }
[ -f "$GATE" ] || { echo "gate missing: $GATE" >&2; exit 2; }

FORMATS="${CM_EXPORT_FORMATS:-html pdf}"
FAILS=0
say() { [ "$QUIET" -eq 1 ] || echo "$@"; }
ok()  { say "✅ $1"; }
bad() { echo "❌ $1"; FAILS=$((FAILS + 1)); }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_export_mut.XXXXXX")" || { echo "cannot mkdir" >&2; exit 2; }
trap 'rm -rf -- "${WORK:?}"' EXIT

run_gate() { # run_gate <tree> <scope> <globs>
    CM_EXPORT_ROOT="$1" CM_EXPORT_SCOPE="$2" CM_EXPORT_FORMATS="$FORMATS" \
    CM_EXPORT_PARITY_GLOBS="$3" \
        bash "$GATE" --root "$1" --scope "$2" --formats "$FORMATS" --globs "$3" --quiet >/dev/null 2>&1
    echo $?
}

# mkdoc <tree> <relpath> <backdate-render:0|1>
mkdoc() {
    local tree="$1" rel="$2" backdate="$3" abs fmt
    abs="$tree/$rel"
    mkdir -p "$(dirname "$abs")"
    printf '# %s\n\nbody\n' "$rel" > "$abs"
    for fmt in $FORMATS; do
        printf 'rendered %s\n' "$fmt" > "${abs%.md}.$fmt"
    done
    if [ "$backdate" = "1" ]; then
        for fmt in $FORMATS; do
            touch -d '2000-01-01T00:00:00Z' "${abs%.md}.$fmt" 2>/dev/null || true
        done
    fi
}

SCOPE_DEFAULT="docs/Issues.md docs/Fixed.md"
GLOBS_DEFAULT="docs"

# M0 judges the consumer's real Markdown documents and renders on a scratch copy whose render mtimes are normalised
# (touch, scratch only). Running the gate on the live checkout made M0 depend on the order a clone wrote the files and
# failed in every fresh clone (triage batch B1); a real stale render of the live tree is still caught by the gate run on
# the live tree itself, which this test does not replace. The copy holds the documents of the scope and of the parity
# globs plus their renders in the configured formats, md first, renders touched afterwards.
M0T="$WORK/m0_consumer_copy"
mkdir -p "$M0T"
copy_doc() { # copy_doc <repo-relative file>: one existing file into the scratch copy
    [ -f "$ROOT/$1" ] || return 0
    mkdir -p "$M0T/$(dirname "$1")"; cp -- "$ROOT/$1" "$M0T/$1"
}
# the documents of the configured scope and their renders in every configured format (an absent render stays absent,
# so a real missing render of the consumer still fails M0 as it does in the gate)
for f in ${CM_EXPORT_SCOPE:-$SCOPE_DEFAULT}; do
    copy_doc "$f"
    for fmt in $FORMATS; do copy_doc "${f%.md}.$fmt"; done
done
# every .md under the parity globs plus its renders in the configured formats
for g in ${CM_EXPORT_PARITY_GLOBS:-docs}; do
    [ -e "$ROOT/$g" ] || continue
    ( cd "$ROOT" && find "$g" -type f -name '*.md' -print0 ) |
        while IFS= read -r -d '' f; do
            copy_doc "$f"
            for fmt in $FORMATS; do copy_doc "${f%.md}.$fmt"; done
        done
done
for fmt in $FORMATS; do
    find "$M0T" -type f -name "*.$fmt" -exec touch {} +
done
rc=$(run_gate "$M0T" "${CM_EXPORT_SCOPE:-$SCOPE_DEFAULT}" "${CM_EXPORT_PARITY_GLOBS:-docs}")
if [ "$rc" -eq 0 ]; then ok "M0 consumer documents (scratch copy, render mtimes normalised): gate PASSes (comparator needle reachable)"
else bad "M0 consumer documents returned ${rc}, expected 0"; fi

CLEAN="$WORK/clean"
mkdoc "$CLEAN" "docs/Issues.md" 0
mkdoc "$CLEAN" "docs/Fixed.md" 0
rc=$(run_gate "$CLEAN" "$SCOPE_DEFAULT" "$GLOBS_DEFAULT")
if [ "$rc" -eq 0 ]; then ok "M1 golden-FALSE: clean scratch tree ⇒ exit 0 (no false refusal)"
else bad "M1 clean scratch tree returned ${rc}, expected 0 (§11.4.201(1))"; fi

STALE="$WORK/mut_scope_stale"
mkdoc "$STALE" "docs/Issues.md" 1
mkdoc "$STALE" "docs/Fixed.md" 0
rc=$(run_gate "$STALE" "$SCOPE_DEFAULT" "$GLOBS_DEFAULT")
if [ "$rc" -eq 1 ]; then ok "M2 MUTATION: a backdated render of an in-scope document ⇒ exit 1"
else bad "M2 backdated scope render returned ${rc}, expected 1 — mtime parity is not load-bearing"; fi

MISSING="$WORK/mut_scope_missing"
mkdoc "$MISSING" "docs/Issues.md" 0
mkdoc "$MISSING" "docs/Fixed.md" 0
first_fmt=""; for fmt in $FORMATS; do first_fmt="$fmt"; break; done
rm -f -- "$MISSING/docs/Issues.$first_fmt"
rc=$(run_gate "$MISSING" "$SCOPE_DEFAULT" "$GLOBS_DEFAULT")
if [ "$rc" -eq 1 ]; then ok "M3 MUTATION: an in-scope document missing its .$first_fmt ⇒ exit 1"
else bad "M3 missing render returned ${rc}, expected 1"; fi

SWEEP="$WORK/mut_parity_sweep"
mkdoc "$SWEEP" "docs/Issues.md" 0
mkdoc "$SWEEP" "docs/Fixed.md" 0
mkdoc "$SWEEP" "docs/notes/unlisted.md" 1     # NOT in scope: only C4 can see it
rc=$(run_gate "$SWEEP" "$SCOPE_DEFAULT" "$GLOBS_DEFAULT")
if [ "$rc" -eq 1 ]; then ok "M4 MUTATION: a stale render found only by the PARITY SWEEP ⇒ exit 1 (C4 binds)"
else bad "M4 stale unlisted render returned ${rc}, expected 1 — the composite §11.4.60 clause does not bind"; fi

ABSENT="$WORK/absent"
mkdir -p "$ABSENT/docs"
mkdoc "$ABSENT" "docs/other.md" 0            # present under the globs but out of scope
rc=$(run_gate "$ABSENT" "$SCOPE_DEFAULT" "$GLOBS_DEFAULT")
if [ "$rc" -eq 3 ]; then ok "M5 absent subject: no in-scope document ⇒ exit 3 (SKIP, never PASS)"
else bad "M5 absent scope returned ${rc}, expected 3"; fi

EMPTY="$WORK/empty"
mkdoc "$EMPTY" "docs/Issues.md" 0          # scope present, so C1 does not SKIP
mkdoc "$EMPTY" "docs/Fixed.md" 0
mkdir -p "$EMPTY/empty_dir"               # the parity sweep sees zero Markdown
rc=$(run_gate "$EMPTY" "$SCOPE_DEFAULT" "empty_dir")
if [ "$rc" -eq 2 ]; then ok "M6 BLIND: an empty parity sweep ⇒ exit 2 (never PASS)"
else bad "M6 empty sweep returned ${rc}, expected 2"; fi

echo "── cm_universal_markdown_export_sync_mutation_test: ${FAILS} misbehaving case(s)"
if [ "$FAILS" -ne 0 ]; then
    echo "❌ §1.1 mutation verdict: CM-UNIVERSAL-MARKDOWN-EXPORT-SYNC is unvalidated instrumentation"
    exit 1
fi
echo "✅ §1.1 mutation verdict: CM-UNIVERSAL-MARKDOWN-EXPORT-SYNC fails on every planted violation and passes a clean tree"
exit 0
