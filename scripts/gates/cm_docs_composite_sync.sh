#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_docs_composite_sync.sh — CM-DOCS-COMPOSITE-SYNC gate (§11.4.60).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.60 binds EIGHT documentation classes via ONE composite invariant so the
# failure mode "one per-class gate silently disabled while the operator reads a
# divergent HTML/PDF" is structurally impossible. This gate is that invariant:
#
#   For every §11.4.60 class instance with a `.md` present, the `.html` and `.pdf`
#   siblings MUST exist and be no OLDER than the `.md` (mtime parity). That is the
#   FAIL condition.
#
#   For every Status.md instance with a sibling Status_Summary.md, that summary MUST be no older
#   than its Status.md, and a stale one is a FAIL. Until 2026-12-05 this leg was a WARN, honestly
#   labelled: there was NO section 11.4.56 generator in tree, so a FAIL would have refused a defect
#   whose remedy did not exist -- the section 11.4.201(1) false-positive refusal this gate must not
#   be. `scripts/testing/generate_status_summary.sh` now exists (the F1 row of
#   docs/qa/mandated_artefact_audit_2026-12-05/AUDIT.md), so the remedy exists, so a stale summary is
#   a FAIL and the message names the command that fixes it.
#
# It catches what the per-class gates (CM-ISSUES-SUMMARY-SYNC,
# CM-DOCS-EXPORT-SYNC, CM-FIXED-SUMMARY-SYNC, CM-CONTINUATION-DOC-INSYNC,
# CM-README-EXPORT-SYNC) miss when one of them is bypassed.
#
# ── THE SWITCH (§11.4.106(E)) — read this before reporting a verdict ──────────
# The `.html`/`.pdf` legs bind ONLY while the ONE formats-export switch is ON
# (operator order 2026-10-26, `config/formats_export.conf`, shipped false). The
# switch is resolved through scripts/formats_export_lib.sh — this gate NEVER
# parses the conf or the policy file itself (single reader, no second owner).
#
#   switch ON              -> full mtime-parity verdict (PASS / FAIL).
#   switch OFF or unknown  -> announced SKIP, exit 2 (BLIND/UNVERIFIED).
#
# Exit 2 for the OFF case is deliberate and load-bearing: the defect this gate
# was written to close is exactly "`--check` exited 0 while the format stage was
# skipped", i.e. a silent green over an unverifiable artefact set. A disabled
# switch is NOT compliance, so it must not report PASS (§11.4.201(1) — a
# false-positive PASS is the same class of bluff as a false-negative FAIL).
# Callers that only care about "no drift" MUST treat 2 as "cannot tell", never
# as 0.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_docs_composite_sync.sh [--root <project-root>]
#     --root <dir>   project root (default: the superproject vendoring this
#                    constitution, else the constitution root).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One line per offending instance naming the doc, the sibling and the reason
#   (MISSING / STALE / SUMMARY-STALE), then the fleet summary and the final
#   ✅ PASS / ❌ FAIL / ⚠ SKIPPED banner.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only; never touches mtimes, never exports).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, find, stat-free mtime comparison (`[ file1 -ot file2 ]`), git
#   (optional, to locate the superproject). Sources scripts/lib/doc_class_set.sh
#   (the ONE class enumeration) and scripts/formats_export_lib.sh (the ONE
#   switch). Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.60 (this gate's mandate), §11.4.12 / §11.4.53 / §11.4.56 / §11.4.57 /
#   §11.4.59 / §12.10 (per-class anchors), §11.4.106(E) (announced skip),
#   §11.4.201(1) (no false PASS), §1.1 (paired mutation:
#   cm_docs_composite_sync_mutation_test.sh), scripts/lib/doc_class_set.sh,
#   scripts/formats_export_lib.sh, scripts/testing/export_docs_formats.sh (the
#   exporter that produces the siblings this gate checks),
#   docs/scripts/cm_docs_composite_sync.md (guide),
#   docs/notes/export-toolchain.md (measured toolchain).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS         every class instance has fresh .html + .pdf siblings, and every
#                  Status_Summary.md is no older than its Status.md.
#   1 FAIL         at least one class instance is missing a .html/.pdf sibling, has one older than
#                  its .md, or has a Status_Summary.md older than its Status.md.
#   2 SKIPPED      the formats-export switch is OFF or unresolvable: UNVERIFIED,
#                  deliberately not 0 (see "THE SWITCH" above).
#  64 usage error.
#
# Classification: universal (§11.4.17) — the consumer supplies its root; the
# class set and the switch are owned by the shared libraries.

set -uo pipefail

GATE="CM-DOCS-COMPOSITE-SYNC"
ANCHOR="11.4.60"
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
const="$(cd -- "${here}/../.." && pwd -P)"

root=""
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "$GATE: --root needs a value" >&2; exit 64; }; root="$2"; shift 2 ;;
        -h | --help) sed -n '2,72p' "${BASH_SOURCE[0]:-$0}"; exit 0 ;;
        *) echo "$GATE: unknown argument $1" >&2; exit 64 ;;
    esac
done
if [ -z "$root" ]; then
    root="$(git -C "${const:?}" rev-parse --show-superproject-working-tree 2>/dev/null || true)"
    [ -n "$root" ] || root="$const"
fi
if [ ! -d "$root" ]; then
    echo "$GATE: root not found: $root" >&2
    exit 64
fi

# ── the ONE class enumeration (§11.4.28 reuse — never re-list the classes) ───
class_lib="${const}/scripts/lib/doc_class_set.sh"
if [ ! -r "$class_lib" ]; then
    echo "⚠ $GATE: SKIPPED (exit 2, UNVERIFIED) — class-set library missing: $class_lib"
    exit 2
fi
# shellcheck source=/dev/null
. "$class_lib"

# ── the ONE switch reader (§11.4.106(E) — never parse the conf here) ─────────
switch_lib="${const}/scripts/formats_export_lib.sh"
if [ ! -r "$switch_lib" ]; then
    echo "⚠ $GATE: SKIPPED (exit 2, UNVERIFIED) — formats-export switch library missing: $switch_lib"
    exit 2
fi
# shellcheck source=/dev/null
. "$switch_lib"

switch_answer="$(formats_export_resolve "$root")"
switch_state="${switch_answer%% *}"
switch_source="${switch_answer#* }"
[ -n "$switch_state" ] || switch_state="0"

if [ "$switch_state" != "1" ]; then
    echo "⚠ $GATE: SKIPPED (exit 2, UNVERIFIED — NOT a PASS) — the formats-export switch is OFF (source: $switch_source)."
    echo "  The .md files are the source of truth; no .html/.pdf sibling is required while the switch is off (operator order 2026-10-26)."
    echo "  This gate did NOT verify anything: a disabled switch is not compliance. Enable with DOCS_EXPORT=1 or 'enabled=1' in $root/docs/context/doc_export.policy."
    exit 2
fi

# ── parity walk ─────────────────────────────────────────────────────────────
violations=0
checked=0

report() { # <reason> <md-rel> <detail>
    printf '❌ %s: %s — %s: %s\n' "$GATE" "$1" "$2" "$3"
    violations=$((violations + 1))
}

rel() { printf '%s' "${1#"$root"/}"; }

while IFS= read -r md; do
    [ -n "$md" ] || continue
    checked=$((checked + 1))
    sib="$(doc_sibling_paths "$md")"
    html="${sib%%$'\t'*}"
    pdf="${sib##*$'\t'}"
    [ -f "$html" ] || report MISSING "$(rel "$md")" "no .html sibling ($(rel "$html")) — run scripts/testing/export_docs_formats.sh"
    [ -f "$pdf" ] || report MISSING "$(rel "$md")" "no .pdf sibling ($(rel "$pdf")) — run scripts/testing/export_docs_formats.sh"
    # mtime parity: a sibling OLDER than its .md documents a superseded state
    [ ! -f "$html" ] || [ ! "$html" -ot "$md" ] || report STALE "$(rel "$md")" ".html is older than the .md"
    [ ! -f "$pdf" ] || [ ! "$pdf" -ot "$md" ] || report STALE "$(rel "$md")" ".pdf is older than the .md"
done < <(doc_class_instances "$root")

# Status.md -> Status_Summary.md coupling (§11.4.56; only when the summary exists)
if [ -d "${root}/docs" ]; then
    while IFS= read -r status; do
        [ -n "$status" ] || continue
        summary="${status%Status.md}Status_Summary.md"
        [ -f "$summary" ] || continue
        checked=$((checked + 1))
            [ ! "$summary" -ot "$status" ] \
                || report SUMMARY-STALE "$(rel "$status")" \
                    "Status_Summary.md is older than Status.md — regenerate it: scripts/testing/generate_status_summary.sh $(rel "$status")"
    done < <(find "${root}/docs" -type f -name 'Status.md' -print 2>/dev/null | LC_ALL=C sort)
fi

echo "$GATE: $(doc_fleet_summary "$root") · switch ON (source: $switch_source)"

if [ "$violations" -gt 0 ]; then
    echo "❌ $GATE: FAIL — $violations composite-sync violation(s) across $checked check(s). §$ANCHOR requires each class instance's .html and .pdf to be no older than its .md (regenerate: scripts/testing/export_docs_formats.sh) and each Status_Summary.md to be no older than its Status.md (regenerate: scripts/testing/generate_status_summary.sh)."
    exit 1
fi

if [ "$checked" -eq 0 ]; then
    echo "⚠ $GATE: SKIPPED (exit 2, UNVERIFIED) — zero class instances found under $root (an empty fleet and a clean fleet must not look identical)."
    exit 2
fi

echo "✅ $GATE: PASS — $checked check(s), every §$ANCHOR class instance has .html + .pdf siblings no older than its .md and every Status_Summary.md is no older than its Status.md (root=$root)."
exit 0
