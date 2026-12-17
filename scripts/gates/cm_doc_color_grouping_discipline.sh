#!/usr/bin/env bash
# cm_doc_color_grouping_discipline.sh — CM-DOC-COLOR-GROUPING-DISCIPLINE gate
# (§11.4.23 — tracked-item docs MUST apply type/status visual-cue colouring AND
# status grouping to their HTML + PDF exports, with print fidelity preserved).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# A long multi-column tracked-item table where every row looks identical is a
# §11.4 operational-readability defect: operators must READ every Status cell to
# tell queued from in-progress from fixed, so they skim and the document becomes
# write-only. §11.4.23 requires the colour cues + grouping to be applied by a
# POST-PROCESSOR on the rendered exports, and names five invariants. This gate
# checks each independently.
#
#   C1 CLASS-SET            the declared class source carries EVERY required
#                           type + status class literal (§11.4.23's colour map:
#                           bug/task/feature x queued/fixed/in-progress/
#                           reopened/blocker)
#   C2 POSTPROCESSOR        the declared post-processor exists
#   C3 POSTPROCESSOR-RUNS   it is RUNNABLE: an `executable` kind must be +x; an
#                           `engine-module` kind must have its declared engine
#                           binary present and executable
#   C4 WRAPPER-INVOKES      the declared doc-sync wrapper actually invokes it
#   C5 PRINT-FIDELITY       the class source declares `print-color-adjust: exact`
#                           (otherwise a weasyprint PDF silently strips the
#                           backgrounds and HTML/PDF stop being visually
#                           equivalent)
#   C6 RENDERED-PROOF       the rendered HTML carries the grouping heading AND at
#                           least one per-cell colour class. §11.4.23 is explicit
#                           that without this last invariant "a stub
#                           post-processor could silently pass the static gate".
#                           When the export does not exist this invariant is
#                           REPORTED, never silently PASSed.
#
# ── Ratchet (§11.4.135 + §11.4.224(E)) ──────────────────────────────────────
# The baseline file lists the invariant IDs ACCEPTED AS UNMET; any unmet
# invariant OUTSIDE that set is a regression and FAILs. `--strict` demands all.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_doc_color_grouping_discipline.sh [--root <dir>] [--config <tsv>]
#        [--baseline <file>] [--strict] [--quiet] [--help]
#
#   config/doc_color_groups.tsv keys (consumer DATA, §11.4.35):
#     class_source        file carrying the class literals (CSS or engine source)
#     postprocessor       the colouring implementation
#     postprocessor_kind  executable | engine-module
#     engine_binary       required when kind=engine-module
#     sync_wrapper        the doc-sync wrapper that must invoke the post-processor
#     rendered_html       a rendered export to prove the classes reached the page
#     classes             comma-separated required class literals
#     grouping_heading    the heading text the grouping produces
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `COLOR-VERDICT<TAB><PASS|FAIL|BLIND|SKIP><TAB><unmet>/<evaluated><TAB><baseline>`
#   plus one `COLOR-UNMET<TAB><C-id><TAB><reason>` line per unmet invariant.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None. Read-only: opens files, never runs the post-processor, never renders.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, grep, awk. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.23 (this clause), §11.4.12 / §11.4.53 (the docs it colours),
#   §11.4.60 (composite docs sync), §11.4.201(1)/(6), §11.4.135 + §11.4.224(E),
#   §1.1 (paired mutation test cm_doc_color_grouping_discipline_mutation_test.sh).
#
# Classification: universal (§11.4.17) — every path is consumer DATA.

set -u

GATE="CM-DOC-COLOR-GROUPING-DISCIPLINE"
ANCHOR="11.4.23"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

root=""
config=""
baseline=""
strict=0
quiet=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="${2:-}"; shift 2 ;;
        --config) config="${2:-}"; shift 2 ;;
        --baseline) baseline="${2:-}"; shift 2 ;;
        --strict) strict=1; shift ;;
        --quiet) quiet=1; shift ;;
        -h|--help) sed -n '1,68p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done

[ -n "$root" ] || root="$(cd "${here}/../.." && pwd)"
[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"
[ -n "$config" ] || config="${root}/config/doc_color_groups.tsv"
[ -n "$baseline" ] || baseline="${here}/cm_doc_color_grouping_discipline_baseline.txt"

cd "${root:?}" || { echo "${GATE}: BLIND — cannot enter root ${root:?}" >&2; exit 2; }

declare -A cfg
if [ ! -f "$config" ]; then
    echo "${GATE}: BLIND — no declaration at ${config}; §${ANCHOR}'s colour map is project-specific (CSS classes, renderer), so this gate refuses to guess it (§11.4.6)" >&2
    exit 2
fi
while IFS=$'\t' read -r k v; do
    case "$k" in ''|'#'*) continue ;; esac
    cfg["$k"]="$v"
done < "$config"

class_source="${cfg[class_source]:-}"
postprocessor="${cfg[postprocessor]:-}"
pp_kind="${cfg[postprocessor_kind]:-executable}"
engine_binary="${cfg[engine_binary]:-}"
sync_wrapper="${cfg[sync_wrapper]:-}"
rendered_html="${cfg[rendered_html]:-}"
classes="${cfg[classes]:-}"
grouping_heading="${cfg[grouping_heading]:-}"

if [ -z "$class_source" ] || [ -z "$postprocessor" ] || [ -z "$classes" ]; then
    echo "${GATE}: BLIND — ${config} must declare class_source, postprocessor and classes" >&2
    exit 2
fi

unmet_id=""
unmet_reason=""
add_unmet() { unmet_id="${unmet_id} $1"; unmet_reason="${unmet_reason}
$1	$2"; }
evaluated=0

# ---- C1 the full class set is declared by the class source
evaluated=$((evaluated + 1))
if [ ! -f "$class_source" ]; then
    add_unmet "C1" "class source '${class_source}' does not exist"
else
    missing=""
    IFS=',' read -r -a want <<WANT
$classes
WANT
    for c in ${want[@]+"${want[@]}"}; do
        c="$(printf '%s' "$c" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
        [ -n "$c" ] || continue
        grep -qF -- "$c" "$class_source" 2>/dev/null || missing="${missing} ${c}"
    done
    [ -z "$missing" ] || add_unmet "C1" "class source '${class_source}' is missing class literal(s):${missing}"
fi

# ---- C2 the post-processor exists
evaluated=$((evaluated + 1))
[ -f "$postprocessor" ] || add_unmet "C2" "post-processor '${postprocessor}' does not exist"

# ---- C3 the post-processor is RUNNABLE (an engine module needs its binary)
evaluated=$((evaluated + 1))
case "$pp_kind" in
    executable)
        if [ -f "$postprocessor" ] && [ ! -x "$postprocessor" ]; then
            add_unmet "C3" "post-processor '${postprocessor}' is not executable, so no export can actually be coloured"
        fi
        ;;
    engine-module)
        if [ -z "$engine_binary" ]; then
            add_unmet "C3" "postprocessor_kind=engine-module requires engine_binary to be declared; the module cannot run itself"
        elif [ ! -f "$engine_binary" ]; then
            add_unmet "C3" "declared engine binary '${engine_binary}' is absent, so the colouring module '${postprocessor}' is not runnable"
        elif [ ! -x "$engine_binary" ]; then
            add_unmet "C3" "declared engine binary '${engine_binary}' is not executable"
        fi
        ;;
    *)
        add_unmet "C3" "postprocessor_kind must be 'executable' or 'engine-module', got '${pp_kind}'"
        ;;
esac

# ---- C4 the sync wrapper invokes it
evaluated=$((evaluated + 1))
if [ -z "$sync_wrapper" ]; then
    add_unmet "C4" "no sync_wrapper declared, so nothing can be proven to invoke the post-processor"
elif [ ! -f "$sync_wrapper" ]; then
    add_unmet "C4" "declared sync wrapper '${sync_wrapper}' does not exist"
else
    pp_base="$(basename "$postprocessor")"
    pp_stem="${pp_base%.*}"
    if ! grep -qF -- "$pp_base" "$sync_wrapper" 2>/dev/null && \
       ! grep -qF -- "$pp_stem" "$sync_wrapper" 2>/dev/null; then
        add_unmet "C4" "sync wrapper '${sync_wrapper}' never invokes '${pp_base}' — the exports are rendered without any colour pass"
    fi
fi

# ---- C5 print fidelity
evaluated=$((evaluated + 1))
if [ -f "$class_source" ] && ! grep -qF -- 'print-color-adjust' "$class_source" 2>/dev/null; then
    add_unmet "C5" "class source '${class_source}' declares no 'print-color-adjust' — a PDF export strips the cell backgrounds and stops being visually equivalent to the HTML"
fi

# ---- C6 the rendered proof. §11.4.23: without it a stub post-processor passes
# the whole static gate. An absent export is REPORTED as unmet, never PASSed.
evaluated=$((evaluated + 1))
if [ -z "$rendered_html" ]; then
    add_unmet "C6" "no rendered_html declared, so nothing proves the classes reached a real export"
elif [ ! -f "$rendered_html" ]; then
    add_unmet "C6" "declared rendered export '${rendered_html}' does not exist; the colour pass is unproven (§11.4.23 — a stub post-processor would pass every static check)"
else
    proof_fail=""
    # The heading check only applies when a heading string is declared: an empty
    # declaration means the project's grouping produces no fixed heading text, and
    # inventing one here would be a §11.4.6 guess.
    if [ -n "$grouping_heading" ] && ! grep -qF -- "$grouping_heading" "$rendered_html" 2>/dev/null; then
        proof_fail="${proof_fail} grouping-heading('${grouping_heading}')"
    fi
    # The class must be used as an HTML CLASS, never merely appear as cell text.
    # A `grep -F bug` would match the word "bug" in an ordinary cell and let a
    # completely uncoloured page pass — the FALSE-PASS this invariant exists to
    # stop, so the attribute shape is required.
    # The class must appear as a CLASS TOKEN of a class attribute. Tokens are
    # split on whitespace and compared on `-` segment boundaries, so a project
    # that prefixes its classes (`type-bug`, `status-fixed`) is honoured while the
    # plain word "bug" in an ordinary cell still counts for nothing.
    class_tokens="$(grep -oE 'class="[^"]*"' "$rendered_html" 2>/dev/null \
        | sed -e 's/^class="//' -e 's/"$//' | tr ' ' '\n' | grep . | sort -u)"
    colour_hits=0
    IFS=',' read -r -a want <<WANT
$classes
WANT
    for c in ${want[@]+"${want[@]}"}; do
        c="$(printf '%s' "$c" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
        [ -n "$c" ] || continue
        if printf '%s\n' "$class_tokens" | grep -qE "(^|-)${c}$" 2>/dev/null; then
            colour_hits=$((colour_hits + 1))
        fi
    done
    [ "$colour_hits" -gt 0 ] || proof_fail="${proof_fail} no per-cell colour class used as an HTML class attribute"
    [ -z "$proof_fail" ] || add_unmet "C6" "rendered export '${rendered_html}' lacks:${proof_fail}"
fi

# count without a throwaway loop variable (an unused loop var is SC2034 noise and
# hides that the value is never needed)
unmet_count="$(printf '%s\n' $unmet_id | grep -c . || true)"
unmet_count="${unmet_count:-0}"

if [ "$quiet" -eq 0 ] && [ "$unmet_count" -gt 0 ]; then
    printf '%s\n' "$unmet_reason" | awk -F'\t' 'NF>=2 && $1!=""{printf "COLOR-UNMET\t%s\t%s\n", $1, $2}'
fi

if [ "$evaluated" -eq 0 ]; then
    echo "${GATE}: BLIND — zero invariants were evaluable; a clean verdict would be a FALSE-NULL (§11.4.201(6))" >&2
    exit 2
fi

base_ids=""
have_baseline=0
if [ -f "$baseline" ]; then
    have_baseline=1
    base_ids="$(awk '/^[ \t]*#/ {next} /^[ \t]*$/ {next} {print $1}' "$baseline" | sort -u | tr '\n' ' ')"
fi

if [ "$strict" -eq 1 ]; then
    if [ "$unmet_count" -gt 0 ]; then
        printf 'COLOR-VERDICT\tFAIL\t%s/%s\tstrict\n' "$unmet_count" "$evaluated"
        echo "${GATE}: FAIL — ${unmet_count} of ${evaluated} §${ANCHOR} invariant(s) unmet (--strict demands all)" >&2
        exit 1
    fi
    printf 'COLOR-VERDICT\tPASS\t0/%s\tstrict\n' "$evaluated"
    echo "${GATE}: PASS — all ${evaluated} §${ANCHOR} colour/grouping invariant(s) hold (strict)"
    exit 0
fi

if [ "$have_baseline" -eq 0 ]; then
    printf 'COLOR-VERDICT\tSKIP\t%s/%s\tnone\n' "$unmet_count" "$evaluated"
    echo "${GATE}: SKIP — no ratchet baseline at ${baseline}; ${unmet_count} of ${evaluated} invariant(s) unmet. Seed one, or run --strict (§${ANCHOR})"
    exit 3
fi

regressions=""
for x in $unmet_id; do
    case " $base_ids " in
        *" $x "*) : ;;
        *) regressions="${regressions} ${x}" ;;
    esac
done

if [ -n "$regressions" ]; then
    printf 'COLOR-VERDICT\tFAIL\t%s/%s\t%s\n' "$unmet_count" "$evaluated" "$(printf '%s' "$base_ids" | tr ' ' ',' | sed 's/,$//')"
    echo "${GATE}: FAIL — invariant(s)${regressions} are unmet and NOT in the accepted baseline set [${base_ids}]" >&2
    exit 1
fi

printf 'COLOR-VERDICT\tPASS\t%s/%s\t%s\n' "$unmet_count" "$evaluated" "$(printf '%s' "$base_ids" | tr ' ' ',' | sed 's/,$//')"
echo "${GATE}: PASS — ${unmet_count} of ${evaluated} invariant(s) unmet, all inside the accepted baseline set [${base_ids}] (§${ANCHOR})"
exit 0
