#!/usr/bin/env bash
# cm_extracted_tool_documented_and_tested.sh — CM-EXTRACTED-TOOL-DOCUMENTED-
# AND-TESTED gate (§11.4.274 — mechanical work belongs in a script, and a script
# extracted ONCE must carry documentation, tests and deterministic evidence).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.274(a) makes extraction mandatory ("a mechanical sequence performed by
# hand more than twice is a tooling defect") and §11.4.274(b) makes the EXTRACTED
# TOOL ITSELF governed: it "ships documentation (§11.4.18), an operator-facing
# guide where applicable, and tests proving its behaviour + failure paths +
# exit-code semantics (§11.4.201) ... with deterministic machine evidence". A
# fast-but-unproven extraction is a regression, not an optimisation.
#
# This gate measures the pair for every `.sh` tool under the declared tool roots:
#   T-DOC   an external guide exists at docs/scripts/<tool-basename>.md
#   T-TEST  at least one test artefact REFERENCES the tool by its repo-relative
#           path or its basename
#
# ── Honest boundary (§11.4.6) ────────────────────────────────────────────────
# T-TEST is a REFERENCE test, not an execution test. It proves a test file NAMES
# the tool; it does not prove the test invokes it through the tool's real path.
# §11.4.274(b)'s stronger requirement is owned by each tool's own harness and by
# the §11.4.224(A) real-invocation rule — this gate states the gap rather than
# claiming a coverage it cannot see. The weaker instrument is used deliberately:
# a name census is deterministic, cheap and has no false NEGATIVES, so its debt
# set is trustworthy even though it is not sufficient.
#
# ── Ratchet (§11.4.135 + §11.4.224(E)) ──────────────────────────────────────
# The backlog is pre-existing (measured 2026-12-07 on this tree: 157 tools
# without a guide, and a large set whose name no test references), so the count
# is snapshotted and may only DECREASE. `--strict` demands zero.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_extracted_tool_documented_and_tested.sh [--root <dir>] [--tools-dir <rel>]
#        [--guide-dir <rel>] [--test-globs "<glob> <glob> ..."]
#        [--baseline <file>] [--ratchet] [--strict] [--quiet] [--help]
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `TOOL-VERDICT<TAB><PASS|FAIL|BLIND|SKIP><TAB><undocumented>/<untested>/<total><TAB><baseline>`
#   plus up to 20 `TOOL-UNDOCUMENTED<TAB><path>` / `TOOL-UNTESTED<TAB><path>` lines.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only, EXCEPT `--ratchet`, which rewrites the baseline's value line.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, find, grep, awk. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.274 (this clause), §11.4.18 (guide discipline — the T-DOC half
#   composes with CM-SCRIPT-DOCS-RATCHET and does not restate its census logic:
#   this gate reports the PAIR, which that ratchet does not measure),
#   §11.4.224(A) (real-invocation tests), §11.4.201(1)/(6),
#   §11.4.135 + §11.4.224(E) (ratchet + fence), §1.1 (paired mutation test
#   cm_extracted_tool_documented_and_tested_mutation_test.sh).
#
# Classification: universal (§11.4.17) — every root/glob is consumer DATA.

set -u

GATE="CM-EXTRACTED-TOOL-DOCUMENTED-AND-TESTED"
ANCHOR="11.4.274"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

root=""
tools_dir="scripts"
guide_dir="docs/scripts"
test_globs="scripts/gates/*_test.sh scripts/gates/*_mutation_test.sh tests/*.sh tests/*/*.sh tests/*.py"
self_path="$here/$(basename "${BASH_SOURCE[0]:-$0}")"
baseline=""
do_ratchet=0
strict=0
quiet=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="${2:-}"; shift 2 ;;
        --tools-dir) tools_dir="${2:-}"; shift 2 ;;
        --guide-dir) guide_dir="${2:-}"; shift 2 ;;
        --test-globs) test_globs="${2:-}"; shift 2 ;;
        --baseline) baseline="${2:-}"; shift 2 ;;
        --ratchet) do_ratchet=1; shift ;;
        --strict) strict=1; shift ;;
        --quiet) quiet=1; shift ;;
        -h|--help) sed -n '1,60p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done

[ -n "$root" ] || root="$(cd "${here}/../.." && pwd)"
[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"
[ -n "$baseline" ] || baseline="${here}/cm_extracted_tool_documented_and_tested_baseline.txt"

cd "$root" || { echo "${GATE}: BLIND — cannot enter root $root" >&2; exit 2; }

[ -d "$tools_dir" ] || {
    echo "${GATE}: SKIP — no tool root '${tools_dir}' in ${root}; §${ANCHOR}(b) has no subject here (latent binding)"
    exit 3
}

# ---- the test corpus is the declared file LIST, matched in one grep pass later.
# Concatenating it into a temp file first cost 11.9s of system time (measured
# 2026-12-07) for a copy nothing needed.
n_test_files=0
test_files=""
for g in $test_globs; do
    for f in $g; do
        [ -f "$f" ] || continue
        # self-exclusion: this gate's own text names the negative-control token,
        # so reading its own source would make the needle test itself. A guard is
        # never part of the corpus it measures (§11.4.201(10)).
        [ "$(cd "$(dirname "$f")" && pwd)/$(basename "$f")" = "$self_path" ] && continue
        n_test_files=$((n_test_files + 1))
        test_files="${test_files} ${f}"
    done
done

if [ "$n_test_files" -eq 0 ]; then
    # An EMPTY test corpus is the MAXIMUM-debt state, not instrument blindness:
    # every tool is then untested, which FAILs loudly below. Blindness is
    # reserved for a zero that would be read as CLEAN (§11.4.201(6)); here a zero
    # can only make the verdict worse, so it is reported as debt with a note.
    echo "${GATE}: NOTE — the declared test globs matched no file; every tool will be reported untested" >&2
fi

# ---- CONTROL NEEDLE, positive: at least one enabled test file must actually
# contain readable content. A token-specific needle ('export', 'functions') is
# WRONG here — it fired falsely on a legitimate fixture whose test is
# `bash scripts/tool_a.sh` (measured 2026-12-07), the §11.4.201(1) false-positive
# refusal this corpus must avoid. Readability, not vocabulary, is what the
# instrument needs to prove.
if [ "$n_test_files" -gt 0 ]; then
    readable=0
    for tf in $test_files; do
        if grep -q '[^[:space:]]' "$tf" 2>/dev/null; then readable=$((readable + 1)); break; fi
    done
    if [ "$readable" -eq 0 ]; then
        echo "${GATE}: BLIND — none of the ${n_test_files} test file(s) yielded a non-blank line; the reader cannot see content, so its census is a FALSE-NULL (§11.4.201(6))" >&2
        exit 2
    fi
fi
if grep -qF -- 'CM_ZZ_ABSENT_NEEDLE_TOOL_ZZ' $test_files 2>/dev/null; then
    echo "${GATE}: BLIND — negative control 'CM_ZZ_ABSENT_NEEDLE_TOOL_ZZ' was found in the test corpus; the reader is too broad to certify anything" >&2
    exit 2
fi

total=0
undocumented=0
untested=0
undoc_list=""
untest_list=""

tool_list="$(find "$tools_dir" -type f -name '*.sh' 2>/dev/null | sort)"

# ONE pass over the corpus with every tool name as a fixed pattern. A per-tool
# `grep -qF` costs O(tools x corpus) and measured 32s of wall clock on this tree
# (2026-12-07) — too slow for the pre-build sweep §11.4.230(A) puts a gate of
# this class in. `grep -oF -f` matches all patterns in a single Aho-Corasick
# pass, and printing the MATCHED STRING gives exact membership rather than a
# per-pattern exit status.
hit_file="$(mktemp)"
pattern_file="$(mktemp)"
trap 'rm -f "${hit_file:?}" "${pattern_file:?}"' EXIT

printf '%s\n' "$tool_list" | while IFS= read -r t; do
    [ -n "$t" ] || continue
    printf '%s\n' "$t"
    printf '%s\n' "${t##*/}"
done > "$pattern_file"

grep -ohF -f "$pattern_file" $test_files 2>/dev/null | sort -u > "$hit_file" || true

# ---- CONTROL NEEDLE, discrimination: if NO tool name is found anywhere in the
# test corpus, the instrument cannot distinguish "nothing references any tool"
# (implausible in a real tree) from "the reader is blind", and the census below
# would report every tool as untested. A zero hit set is BLIND (§11.4.201(6)).
if [ -s "$hit_file" ] || [ "$n_test_files" -eq 0 ]; then : ; else
    echo "${GATE}: BLIND — the matcher found ZERO tool names in a NON-EMPTY test corpus; that cannot be told apart from a blind matcher, and a blind matcher reports every tool untested (§11.4.201(6))" >&2
    exit 2
fi

# load the matched set ONCE. A `grep` per tool would spawn ~3000 processes and
# measured 29s of wall clock (2026-12-07); the associative-array lookup is O(1)
# and process-free.
# the guide set is enumerated from the DIRECTORY once, not stat-ed per tool: 1481
# individual `[ -f ]` calls cost ~5.6s of system time on this filesystem
# (measured 2026-12-07), which is pure overhead for a membership test.
declare -A GUIDES
guide_count=0
if [ -d "$guide_dir" ]; then
    for gf in "$guide_dir"/*.md; do
        [ -f "$gf" ] || continue
        GUIDES["${gf##*/}"]=1
        guide_count=$((guide_count + 1))
    done
fi
if [ "$guide_count" -eq 0 ]; then
    # Same reasoning as the test corpus: an empty guide directory is maximum debt
    # (every tool undocumented) and FAILs below, so it is a note, not blindness.
    echo "${GATE}: NOTE — the guide directory '${guide_dir}' holds no .md file; every tool will be reported undocumented" >&2
fi

declare -A HITS
while IFS= read -r h; do
    [ -n "$h" ] && HITS["$h"]=1
done < "$hit_file"

while IFS= read -r tool; do
    [ -n "$tool" ] || continue
    total=$((total + 1))
    basefile="${tool##*/}"
    base="${basefile%.sh}"

    if [ -z "${GUIDES[${base}.md]+x}" ]; then
        undocumented=$((undocumented + 1))
        undoc_list="${undoc_list}${tool}
"
    fi

    if [ -z "${HITS[$tool]+x}" ] && [ -z "${HITS[$basefile]+x}" ]; then
        untested=$((untested + 1))
        untest_list="${untest_list}${tool}
"
    fi
done <<TOOLS
$tool_list
TOOLS

if [ "$total" -eq 0 ]; then
    echo "${GATE}: BLIND — '${tools_dir}' holds no .sh tool; nothing to certify (§11.4.201(6))" >&2
    exit 2
fi

if [ "$quiet" -eq 0 ]; then
    printf '%s' "$undoc_list" | awk 'NF{printf "TOOL-UNDOCUMENTED\t%s\n", $0}' | head -20
    printf '%s' "$untest_list" | awk 'NF{printf "TOOL-UNTESTED\t%s\n", $0}' | head -20
fi

# the debt is the WORST of the two halves: a tool that is either undocumented or
# unreferenced is not a governed extraction, so the ratcheted number is the union.
debt=0
while IFS= read -r t; do
    [ -n "$t" ] || continue
    debt=$((debt + 1))
done <<DEBT
$(printf '%s\n%s\n' "$undoc_list" "$untest_list" | grep . | sort -u)
DEBT

# ---- the shared VERDICT + RATCHET tail (§11.4.251: one copy, role values as
# data). The baseline file's first non-comment line is the accepted count; the
# invariant IDs it also lists are the IDs already accepted as unmet.
# shellcheck source=lib_invariant_ratchet.sh
. "${here}/lib_invariant_ratchet.sh"

cm_ratchet_finalize "$GATE" "$ANCHOR" "TOOL-VERDICT" "$debt" "${undocumented}/${untested}/${total}" "$baseline" "$do_ratchet" "$strict"
