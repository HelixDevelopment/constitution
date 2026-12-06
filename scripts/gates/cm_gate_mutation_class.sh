#!/usr/bin/env bash
# cm_gate_mutation_class.sh — CM-GATE-MUTATION-CLASS gate
# (docs/research/root_cause_mistake_pattern.md 4.1-4.2, §11.4.249, §11.4.201(6)-(8))
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Five instruments in this repository reported a PROXY as the condition, and the
# §1.1 paired-mutation discipline did not catch them. Why it did not is the
# load-bearing finding of the root-cause analysis (4.2):
#
#   "They mutate the ledger and assert the gate notices. They pass. And the gate
#    still could not tell a clean tree from a stale ledger, because mutating the
#    artefact the gate reads makes gate and mutation test change together. That
#    is §11.4.249's third collapse — gate = verifier — and it is invisible to
#    mutation tests that operate on the artefact instead of the condition."
#
# A mutation test proves a gate is falsifiable WITH RESPECT TO ITS INPUTS. It
# cannot prove those inputs are the right ones. This gate is the instrument that
# tells the two apart, for each gate, by class:
#
#   condition — the mutation moves the TREE (or the document/code the assertion
#               is ABOUT) and the gate fails. A real mutation.
#   artefact  — the mutation moves only a proxy RECORD the gate READS (ledger,
#               manifest, registry, ratchet baseline). The gate fails, and it
#               proves nothing about the condition. DANGEROUS: it looks rigorous.
#   none      — no paired mutation test exists.
#   unknown   — not examined. Reported per gate, NEVER counted as `condition`.
#
# ── HOW IT DECIDES — declared classification, mechanically cross-checked ─────
# The distinction between "a proxy record" and "the thing the assertion is
# about" is a JUDGEMENT, so this gate does not make it by parsing. It reads a
# DECLARED coverage table (--coverage) in which a human recorded the class AND
# the evidence they read, and then it does three mechanical things the human
# cannot fake by declaring:
#
#   (1) NONE IS DERIVED, NOT DECLARED. Whether a paired mutation test exists is
#       a fact of the filesystem, so it is computed every run. A declaration of
#       `condition`/`artefact` whose mutation test has vanished — or a
#       declaration of `none` whose mutation test has appeared — is a
#       STALE-DECLARATION finding and FAILs. A class cannot outlive its evidence.
#
#   (2) CONDITION IS CROSS-CHECKED. For every gate declared `condition`, a
#       mechanical hint engine (gate_mutation_class_hint.py) measures what the
#       mutation test actually WRITES and whether those writes reach anything
#       the gate names other than a proxy record. If the mutation writes ONLY
#       gate-named proxy records while the table claims `condition`, that is a
#       CONTRADICTION and FAILs: the declaration says the verification is real,
#       the measurement says it never left the artefact. This is the specific
#       self-deception the instrument exists to refuse, so it is refused
#       mechanically rather than trusted.
#
#   (3) A BLIND HINT IS NOT AGREEMENT. When the artefact vocabulary is
#       unusable the hint engine reports `vocab=degraded`; a degraded hint can
#       never corroborate a `condition` declaration, so it is reported and a
#       `condition` row is flagged HINT-DEGRADED rather than silently accepted
#       (§11.4.201(1)/(6): an unmeasured row that reads as verified is the bluff
#       class this whole gate is about).
#
# A gate NOT in the coverage table is `unknown`. It is never inferred to be
# `condition`: the mechanical hint engine was measured against hand-read pairs
# and produced false `artefact`, false `condition` and 125/244 `unresolved`
# results (see gate_mutation_class_hint.py's header for the three measured
# error classes), so its proposal is printed as a hint for the next human to
# read — never written down as a class.
#
# ── THE RATCHET (§11.4.135 pattern, root_cause_mistake_pattern.md 4.2) ───────
# `artefact`, `unknown` and `none` are all debt and all may only DECREASE. The
# ceilings live in --ratchet (gate_mutation_class_ratchet.tsv) and a measured
# count above its ceiling FAILs. `unknown` falls only by declaring more gates,
# which requires reading them; there is no path to a lower number by guessing.
# `none` is ratcheted because a gate moving from `unknown` to `none` LOWERS
# `unknown`: without a ceiling on `none`, deleting a mutation test would read as
# an improvement. `condition` is recorded for provenance and is not ratcheted —
# a rising `condition` count is the goal, not the debt.
#
# ── PROVENANCE (root_cause_mistake_pattern.md 4.3, §11.4.6) ─────────────────
# Every number this gate prints is accompanied by the coverage file it was
# derived from and that file's sha256, so a reader can re-derive the count
# instead of trusting the report. A count with no provenance is a guess.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_gate_mutation_class.sh [--root <project-root>]
#                             [--coverage <path>] [--ratchet <path>]
#                             [--gates-dir <dir>] [--tests-dir <dir>]
#                             [--vocab <path>]
#                             [--list] [--hints]
#     --root <dir>      project root (default: $CONSUMER_ROOT or ".").
#     --coverage <p>    the declared coverage table (default:
#                       scripts/gates/gate_mutation_class_coverage.tsv).
#     --ratchet <p>     the ceiling snapshot (default:
#                       scripts/gates/gate_mutation_class_ratchet.tsv).
#     --gates-dir <d>   the gate directory to census (default:
#                       <root>/scripts/gates).
#     --tests-dir <d>   the SECOND directory searched for a gate's paired
#                       mutation test (default: tests/gates). A pair is resolved
#                       in --gates-dir first, then here: measured 2026-12-07, a
#                       pair that lives only at tests/gates/ (cm_skill_name_grammar)
#                       was reported `none`, i.e. a false null on a ratcheted
#                       metric — the instrument could not see a file that exists.
#     --vocab <p>       artefact vocabulary passed to the hint engine.
#     --list            also print one line per gate with its class and hint.
#     --hints           also run the hint engine for UNDECLARED gates (slow:
#                       one interpreter start per pair) so the next declaration
#                       is tractable. Changes no class.
#
# ── Inputs ──────────────────────────────────────────────────────────────────
#   --coverage TSV: `<gate>\t<class>\t<evidence>`; class ∈ {condition,
#     artefact, none}; `#` comment lines and blank lines tolerated. A malformed
#     row, a duplicate gate, an out-of-set class or a row naming a gate that
#     does not exist is a FAIL (never a silently ignored row).
#   --ratchet TSV: `<metric>\t<ceiling>`; the metrics `artefact`, `unknown` and
#     `none` are REQUIRED (a missing ceiling is a FAIL — an unratcheted metric
#     is the silent-pass shape this gate refuses). `condition` is an optional
#     provenance row.
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   Per-finding lines (STALE-DECLARATION / CONTRADICTION / HINT-DEGRADED /
#   RATCHET_EXCEEDED / COVERAGE_*), then one `DISTRIBUTION` line, two `RATCHET`
#   lines, one `PROVENANCE` line and a final PASS/FAIL banner.
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   None — read-only. Writes nothing, edits no ratchet.
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash, python3 (the hint engine), sha256sum (provenance; absent is reported,
#   never fabricated). Parses clean under `bash -n` (§11.4.67).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   docs/research/root_cause_mistake_pattern.md (4.1 classify, 4.2 ratchet,
#   4.3 provenance), §11.4.249 (gate ≠ verifier — the collapse measured),
#   §11.4.201(1) (a false-positive refusal is a FAIL-bluff), §11.4.201(6)-(8)
#   (a measurement must assert the real condition; a null needs a control
#   needle), §11.4.240 (producer ≠ verifier), §11.4.273 (census instruments),
#   §11.4.6 (unknown over a guess; every count carries provenance), §11.4.35
#   (the vocabulary and the tables are consumer DATA), §11.4.135 (the monotone
#   ratchet pattern), §1.1 (paired mutation test
#   cm_gate_mutation_class_mutation_test.sh).
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 — every gate is `condition` or `none`, or its debt is within ceiling; no
#       stale declaration, no contradiction, no coverage-table defect.
#   1 — at least one finding: RATCHET_EXCEEDED, STALE-DECLARATION,
#       CONTRADICTION, HINT-DEGRADED on a `condition` row, or a coverage/ratchet
#       table defect.
#   2 — BLIND: the project root, the gates directory or the hint engine is
#       absent, or the coverage table / ratchet file is missing.
#
# Classification: universal (§11.4.17).

set -u

GATE="CM-GATE-MUTATION-CLASS"
ANCHOR="11.4.249"

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v

root="${CONSUMER_ROOT:-.}"
coverage_rel="scripts/gates/gate_mutation_class_coverage.tsv"
ratchet_rel="scripts/gates/gate_mutation_class_ratchet.tsv"
gates_dir_rel="scripts/gates"
tests_dir_rel="tests/gates"
vocab_rel=""
do_list=0
do_hints=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="$2"; shift 2 ;;
        --coverage) coverage_rel="$2"; shift 2 ;;
        --ratchet) ratchet_rel="$2"; shift 2 ;;
        --gates-dir) gates_dir_rel="$2"; shift 2 ;;
        --tests-dir) tests_dir_rel="$2"; shift 2 ;;
        --vocab) vocab_rel="$2"; shift 2 ;;
        --list) do_list=1; shift ;;
        --hints) do_hints=1; shift ;;
        -h|--help) sed -n '1,120p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done

[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"

abs_of() {
    case "$1" in
        /*) printf '%s' "$1" ;;
        *) printf '%s/%s' "$root" "$1" ;;
    esac
}

coverage="$(abs_of "$coverage_rel")"
ratchet="$(abs_of "$ratchet_rel")"
gates_dir="$(abs_of "$gates_dir_rel")"
tests_dir="$(abs_of "$tests_dir_rel")"

# mutation_pair <base> — resolve a gate's paired mutation test across EVERY
# declared location, not just the gate directory. Measured 2026-12-06: this
# instrument resolved the pair ONLY at ${gates_dir}/<base>_mutation_test.sh, so
# cm_skill_name_grammar (whose pair lives at tests/gates/, the path its own
# header names) was reported `none` — a MISSING PAIR that exists. That is
# §11.4.201(6) false-null applied to this instrument itself: a null is not
# evidence until the needle can be found (§11.4.273(7)(b)), and here the needle
# was sitting one directory over. The `none` metric is ratcheted, so the
# blindness also inflated a DEBT count — a false-positive refusal (§11.4.201(1)).
mutation_pair() {
    local b="$1" d
    for d in "$gates_dir" "$tests_dir"; do
        if [ -f "${d}/${b}_mutation_test.sh" ]; then
            printf '%s' "${d}/${b}_mutation_test.sh"
            return 0
        fi
    done
    return 1
}

if [ ! -d "$gates_dir" ]; then
    echo "${GATE}: BLIND — gate directory not found: ${gates_dir}" >&2
    exit 2
fi
HINT_ENGINE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/gate_mutation_class_hint.py"
if [ ! -f "$HINT_ENGINE" ]; then
    echo "${GATE}: BLIND — hint engine not found: ${HINT_ENGINE}" >&2
    exit 2
fi
if [ ! -f "$coverage" ]; then
    echo "${GATE}: BLIND — coverage table not found: ${coverage}" >&2
    exit 2
fi
if [ ! -f "$ratchet" ]; then
    echo "${GATE}: BLIND — ratchet snapshot not found: ${ratchet}" >&2
    exit 2
fi

findings=0
finding() { findings=$((findings + 1)); echo "${GATE}: $*"; }
note() { [ "$do_list" -eq 1 ] && echo "${GATE}: $*"; }

# ---- load the declared coverage table (validated, never silently ignored) ----
declare -A declared_class declared_evidence
cov_rows=0
lineno=0
while IFS= read -r raw || [ -n "$raw" ]; do
    lineno=$((lineno + 1))
    trimmed="$(printf '%s' "$raw" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
    [ -z "$trimmed" ] && continue
    case "$trimmed" in \#*) continue ;; esac
    gate_name="$(printf '%s' "$trimmed" | awk -F'\t' '{print $1}')"
    cls="$(printf '%s' "$trimmed" | awk -F'\t' '{print $2}')"
    evid="$(printf '%s' "$trimmed" | awk -F'\t' '{print $3}')"
    if [ -z "$gate_name" ] || [ -z "$cls" ]; then
        finding "COVERAGE_ROW_MALFORMED at ${coverage}:${lineno} (need <gate>\\t<class>\\t<evidence>)"
        continue
    fi
    case "$cls" in
        condition|artefact|none) : ;;
        *) finding "COVERAGE_CLASS_INVALID at ${coverage}:${lineno} gate='${gate_name}' class='${cls}' (closed set: condition|artefact|none)"
           continue ;;
    esac
    if [ -n "${declared_class[$gate_name]:-}" ]; then
        finding "COVERAGE_DUPLICATE_ROW at ${coverage}:${lineno} gate='${gate_name}' (already declared '${declared_class[$gate_name]}')"
        continue
    fi
    if [ -z "$evid" ]; then
        finding "COVERAGE_EVIDENCE_MISSING at ${coverage}:${lineno} gate='${gate_name}' — a class recorded with no evidence of what was read is a §11.4.6 assertion, not a measurement"
    fi
    declared_class["$gate_name"]="$cls"
    declared_evidence["$gate_name"]="$evid"
    cov_rows=$((cov_rows + 1))
done < "$coverage"

# every declared row must name a gate that exists (§11.4.6 — a stale row is a
# claim about a file that is not there)
for gate_name in "${!declared_class[@]}"; do
    if [ ! -f "${gates_dir}/${gate_name}.sh" ]; then
        finding "COVERAGE_ROW_GATE_MISSING gate='${gate_name}' declared='${declared_class[$gate_name]}' — no ${gates_dir}/${gate_name}.sh in this tree"
    fi
done

# ---- census every gate and classify -----------------------------------------
count_condition=0
count_artefact=0
count_none=0
count_unknown=0
total=0
hint_corroborated=0
hint_silent=0
hint_disagrees=0

# sorted enumeration so the output is deterministic (§11.4.50)
gate_list="$(find "$gates_dir" -maxdepth 1 -type f -name 'cm_*.sh' 2>/dev/null | sort)"
if [ -z "$gate_list" ]; then
    echo "${GATE}: BLIND — no cm_*.sh gates enumerated under ${gates_dir}" >&2
    exit 2
fi

while IFS= read -r gate_path; do
    [ -n "$gate_path" ] || continue
    base="$(basename "$gate_path" .sh)"
    case "$base" in
        *_mutation_test|*_selftest) continue ;;
    esac
    total=$((total + 1))
    mut=""
    if mut="$(mutation_pair "$base")"; then :; else mut=""; fi
    declared="${declared_class[$base]:-}"

    if [ -z "$mut" ]; then
        # `none` is a filesystem fact, derived every run, never taken on trust.
        count_none=$((count_none + 1))
        if [ -n "$declared" ] && [ "$declared" != "none" ]; then
            finding "STALE-DECLARATION gate='${base}' declared='${declared}' actual='none' — the paired mutation test ${base}_mutation_test.sh exists in neither ${gates_dir_rel} nor ${tests_dir_rel}; the class cannot outlive its evidence"
            note "$base	none	STALE(declared=$declared)"
        else
            note "$base	none	no-paired-mutation"
        fi
        continue
    fi

    if [ "$declared" = "none" ]; then
        finding "STALE-DECLARATION gate='${base}' declared='none' actual='has-paired-mutation' — ${base}_mutation_test.sh now exists, so the 'none' declaration must be re-read and re-declared"
        count_unknown=$((count_unknown + 1))
        note "$base	unknown	STALE(declared=none)"
        continue
    fi

    # hint: only for declared rows (and for undeclared ones under --hints)
    hint=""
    hint_vocab=""
    if [ -n "$declared" ] || [ "$do_hints" -eq 1 ]; then
        if [ -n "$vocab_rel" ]; then
            hint_line="$(python3 "$HINT_ENGINE" --gate "$gate_path" --mutation "$mut" --vocab "$(abs_of "$vocab_rel")" 2>/dev/null)"
        else
            hint_line="$(python3 "$HINT_ENGINE" --gate "$gate_path" --mutation "$mut" 2>/dev/null)"
        fi
        hint="$(printf '%s' "$hint_line" | awk -F'\t' '{print $1}')"
        hint_vocab="$(printf '%s' "$hint_line" | awk -F'\t' '{print $2}')"
        hint_detail="$(printf '%s' "$hint_line" | awk -F'\t' '{print $3}')"
        [ -n "$hint" ] || { hint="unresolved"; hint_vocab="degraded"; hint_detail="hint engine produced no output"; }
    fi

    if [ -z "$declared" ]; then
        count_unknown=$((count_unknown + 1))
        note "$base	unknown	hint=${hint:-not-run} ${hint_detail:-}"
        continue
    fi

    # a declared condition must not be contradicted by artefact-only writes
    if [ "$declared" = "condition" ]; then
        if [ "$hint_vocab" = "degraded" ]; then
            finding "HINT-DEGRADED gate='${base}' declared='condition' — the artefact vocabulary is unusable, so the condition declaration was NOT cross-checked; a blind hint never corroborates (§11.4.201(6))"
        elif [ "$hint" = "artefact-only" ]; then
            finding "CONTRADICTION gate='${base}' declared='condition' hint='artefact-only' — the ENTIRE write set of ${base}_mutation_test.sh is a proxy record (${hint_detail}); the mutation never leaves the artefact, so the verification is NOT real (§11.4.249). The declaration it contradicts, quoted so the correction can be argued rather than re-derived: ${declared_evidence[$base]}"
        fi
    fi

    # Cross-check tally: how much of the declared set the parser could actually
    # corroborate. Reported (never treated as a verdict) so a reader can see how
    # much of the classification rests on a second, mechanical look.
    case "$declared:$hint" in
        artefact:artefact-only|condition:tree) hint_corroborated=$((hint_corroborated + 1)) ;;
        *:unresolved) hint_silent=$((hint_silent + 1)) ;;
        artefact:tree|condition:artefact-only) hint_disagrees=$((hint_disagrees + 1)) ;;
    esac

    case "$declared" in
        condition) count_condition=$((count_condition + 1)) ;;
        artefact) count_artefact=$((count_artefact + 1)) ;;
        none) count_none=$((count_none + 1)) ;;
    esac
    note "$base	${declared}	hint=${hint:-not-run} ${hint_detail:-}"
done <<< "$gate_list"

# ---- the ratchet: artefact and unknown may only decrease ---------------------
declare -A ceiling
ratchet_rows=0
rlineno=0
while IFS= read -r raw || [ -n "$raw" ]; do
    rlineno=$((rlineno + 1))
    trimmed="$(printf '%s' "$raw" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
    [ -z "$trimmed" ] && continue
    case "$trimmed" in \#*) continue ;; esac
    metric="$(printf '%s' "$trimmed" | awk -F'\t' '{print $1}')"
    value="$(printf '%s' "$trimmed" | awk -F'\t' '{print $2}')"
    case "$metric" in
        artefact|unknown|condition|none) : ;;
        *) finding "RATCHET_METRIC_UNKNOWN at ${ratchet}:${rlineno} metric='${metric}' (closed set: artefact|unknown|condition|none)"
           continue ;;
    esac
    case "$value" in
        ''|*[!0-9]*) finding "RATCHET_VALUE_INVALID at ${ratchet}:${rlineno} metric='${metric}' value='${value}' (a ceiling is a non-negative integer)"
                     continue ;;
    esac
    ceiling["$metric"]="$value"
    ratchet_rows=$((ratchet_rows + 1))
done < "$ratchet"

# `none` is ratcheted as well, and deliberately so: a gate moving from
# `unknown` to `none` DECREASES `unknown`, so without a ceiling on `none` the
# ratchet would reward the one action that least deserves reward — deleting a
# mutation test. Closing that channel is not scope creep; it is the difference
# between a ratchet that measures quality and one that measures arithmetic.
for metric in artefact unknown none; do
    if [ -z "${ceiling[$metric]:-}" ]; then
        finding "RATCHET_METRIC_MISSING metric='${metric}' in ${ratchet} — an unratcheted metric cannot grow-or-shrink and is the silent-pass shape this gate refuses (§11.4.6)"
    fi
done

if [ -n "${ceiling[artefact]:-}" ]; then
    echo "${GATE}: RATCHET metric=artefact actual=${count_artefact} ceiling=${ceiling[artefact]}"
    if [ "$count_artefact" -gt "${ceiling[artefact]}" ]; then
        finding "RATCHET_EXCEEDED metric=artefact actual=${count_artefact} ceiling=${ceiling[artefact]} — artefact-class verification may only decrease (root_cause_mistake_pattern.md 4.2)"
    fi
fi
if [ -n "${ceiling[unknown]:-}" ]; then
    echo "${GATE}: RATCHET metric=unknown actual=${count_unknown} ceiling=${ceiling[unknown]}"
    if [ "$count_unknown" -gt "${ceiling[unknown]}" ]; then
        finding "RATCHET_EXCEEDED metric=unknown actual=${count_unknown} ceiling=${ceiling[unknown]} — unknown may only decrease; reduce it by READING and declaring more gates, never by inference"
    fi
fi
if [ -n "${ceiling[none]:-}" ]; then
    echo "${GATE}: RATCHET metric=none actual=${count_none} ceiling=${ceiling[none]}"
    if [ "$count_none" -gt "${ceiling[none]}" ]; then
        finding "RATCHET_EXCEEDED metric=none actual=${count_none} ceiling=${ceiling[none]} — an unpaired gate is decoration (§1.1); a mutation test that disappears must not be able to lower the unknown count"
    fi
fi

echo "${GATE}: DISTRIBUTION condition=${count_condition} artefact=${count_artefact} none=${count_none} unknown=${count_unknown} total=${total} declared_rows=${cov_rows}"
echo "${GATE}: HINT-CROSSCHECK corroborated=${hint_corroborated} silent=${hint_silent} disagrees=${hint_disagrees} declared=${cov_rows} — a silent row is one the parser could NOT corroborate, never one it acquitted; a disagreeing row is a re-read candidate"

# ---- provenance: every count above is re-derivable from these two files ------
cov_sha="(sha256sum unavailable — provenance UNCONFIRMED)"
if command -v sha256sum >/dev/null 2>&1; then
    cov_sha="$(sha256sum "$coverage" | awk '{print $1}')"
fi
echo "${GATE}: PROVENANCE coverage=${coverage} sha256=${cov_sha} rows=${cov_rows} ratchet=${ratchet} ratchet_rows=${ratchet_rows} command='cm_gate_mutation_class.sh --root ${root}'"

if [ "$findings" -gt 0 ]; then
    echo "${GATE}: FAIL findings=${findings} (${ANCHOR})"
    exit 1
fi
echo "${GATE}: PASS condition=${count_condition} artefact=${count_artefact} (within ceiling) none=${count_none} unknown=${count_unknown} (within ceiling) — every declared class survived its mechanical cross-check"
exit 0
