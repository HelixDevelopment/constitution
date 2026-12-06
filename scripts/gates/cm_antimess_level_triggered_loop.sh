#!/usr/bin/env bash
# cm_antimess_level_triggered_loop.sh — CM-ANTIMESS-LEVEL-TRIGGERED-LOOP gate
# (§11.4.233(B) — the anti-mess control plane MUST be LEVEL-TRIGGERED: the loop
# re-derives the ACTUAL state and diffs it against the declared catalogue BEFORE
# every gated transition AND on a standing cadence, so a mess that arises with no
# edge event firing is still caught).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.233's forensic anchor: every older consistency enforcer in this tree was
# EDGE-TRIGGERED (a hook on an action, a check at a seam), so a mess that arose
# WITHOUT an edge firing stayed un-observed until it caused harm. Clause (B)
# fixes that by requiring the control plane's check set to be (i) declared ONCE
# as a registry and (ii) reachable from BOTH trigger classes — a gated-transition
# seam and a standing-cadence seam — which is what makes the loop level- rather
# than edge-triggered.
#
# This gate asserts exactly that mechanism, no more:
#   1. a single sweep registry (config/constitution_rules_sweep.tsv) exists,
#      parses, and declares at least one executable check row;
#   2. the registry's runner (scripts/verify-all-constitution-rules.sh) exists;
#   3. TRIGGER CLASS A — a pull/hook seam outside `scripts/gates/` invokes that
#      runner (scripts/post_update_hook.sh), so the loop re-derives state on a
#      standing cadence with no commit/build edge needed;
#   4. TRIGGER CLASS B — an in-repo pipeline seam (scripts/lib/*.sh) invokes the
#      same runner, so the loop is also wired into the automated pipeline.
# Two DIFFERENT trigger classes are required, because one class alone is the
# edge-triggered shape clause (B) rejects.
#
# HONEST BOUNDARY (§11.4.6): this proves the LOOP is wired to both trigger
# classes. It does NOT prove that every catalogued invariant of
# config/antimess_invariants.tsv is a row of the registry — that per-detector
# coverage is a separate finding (three of the seven catalogued detectors were
# measured unregistered on 2026-12-07) and stays with
# CM-ANTIMESS-INVARIANT-CATALOGUE plus the tracked remediation item. A gate that
# claimed it here would be the second source of truth §11.4.251 forbids.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_antimess_level_triggered_loop.sh [--root <dir>]
#     --root <dir>   project root to inspect (default: two levels above this file)
#     -h|--help      print this header
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   PASS banner naming the registry, its row count and both satisfied trigger
#   classes; on FAIL the specific unmet clause, naming the file examined.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, grep, sed, awk. Parses clean under `bash -n`.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS — registry present, parseable, non-empty, both trigger classes wired.
#   1 FAIL — a clause is unmet (registry missing/empty, runner absent, a trigger
#            class not wired).
#   2 BLIND — the instrument cannot read the registry or the seam files (the
#              control needle did not see a known-present token), never PASS.
#   3 SKIP — latent binding (§11.4.96): no registry AND no catalogue at all, so
#            this project declares no anti-mess control plane yet.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.233(B) (this clause), §11.4.233(A) (the catalogue this loop diffs),
#   §11.4.32 (the sweep registry and its runner), §11.4.201(7)(b) (control
#   needle), §11.4.6 (honest boundary), §11.4.251 (one registry, no fork),
#   §1.1 (paired mutation test cm_antimess_level_triggered_loop_mutation_test.sh).
#
# Classification: universal (§11.4.17).

set -u

GATE="CM-ANTIMESS-LEVEL-TRIGGERED-LOOP"
ANCHOR="11.4.233(B)"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

root=""
while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="$2"; shift 2 ;;
        -h|--help) sed -n '1,70p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done
if [ -z "$root" ]; then
    root="$(cd "${here}/../.." && pwd)"
fi
[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"

registry="${root}/config/constitution_rules_sweep.tsv"
catalogue="${root}/config/antimess_invariants.tsv"
runner_rel="scripts/verify-all-constitution-rules.sh"
runner="${root}/${runner_rel}"

# ---- SKIP path (§11.4.96 latent binding): no registry AND no catalogue ----
if [ ! -f "$registry" ] && [ ! -f "$catalogue" ]; then
    echo "${GATE}: SKIP — this project declares neither a sweep registry nor an anti-mess catalogue; the control plane is not yet adopted (§${ANCHOR}, latent binding, never PASS)"
    exit 3
fi

[ -f "$registry" ] || {
    echo "${GATE}: FAIL — no sweep registry at config/constitution_rules_sweep.tsv; §${ANCHOR} requires the check set to be declared ONCE so the loop has something to re-derive" >&2
    exit 1
}

# ---- control needle (§11.4.201(7)(b)): before ANY verdict about the registry's
# contents is believed, the instrument must prove it can SEE the file's lines at
# all (a readable, non-empty file has lines), and must NOT match a fabricated
# token (an over-broad reader would). Measured 2026-12-07: the first version
# needle-probed for a GATE ROW, so a comments-only registry returned BLIND (2)
# instead of FAIL (1) — blindness was being claimed for what is really an EMPTY
# registry, i.e. a missing condition. Blind is reserved for unreadable.
if [ ! -r "$registry" ]; then
    echo "${GATE}: BLIND — ${registry} is unreadable" >&2
    exit 2
fi
seen_lines=$(awk '$0 !~ /^[[:space:]]*$/ {n++} END {print n+0}' "$registry" 2>/dev/null)
neg_needle="CM-ZZ-FABRICATED-CONTROL-NEEDLE"
if grep -qF -e "$neg_needle" "$registry" 2>/dev/null; then
    echo "${GATE}: BLIND — negative control '${neg_needle}' matched in ${registry}; the reader is too broad to certify anything (§11.4.201(7)(b))" >&2
    exit 2
fi
if [ "${seen_lines:-0}" -eq 0 ] && [ -s "$registry" ]; then
    echo "${GATE}: BLIND — the instrument saw zero non-blank lines in a non-empty ${registry}; it cannot read the file, so an empty verdict would be a FALSE-NULL (§11.4.201(6))" >&2
    exit 2
fi
echo "${GATE}: control needle — instrument read ${seen_lines} non-blank line(s) of the registry and did not match the fabricated token"

gate_rows="$(awk -F'\t' '$1 !~ /^#/ && NF >= 4 && $3 == "gate" {n++} END {print n+0}' "$registry")"
builtin_rows="$(awk -F'\t' '$1 !~ /^#/ && NF >= 4 && $3 == "builtin" {n++} END {print n+0}' "$registry")"
echo "${GATE}: registry — ${gate_rows} gate row(s) + ${builtin_rows} builtin audit row(s)"

if [ "$gate_rows" -eq 0 ]; then
    echo "${GATE}: FAIL — ${registry} declares no executable gate row; a registry with nothing to run is not a control plane (§${ANCHOR})" >&2
    exit 1
fi

# ---- the runner the registry feeds ----
if [ ! -f "$runner" ]; then
    echo "${GATE}: FAIL — the registry's runner ${runner_rel} is absent; the declared checks have nothing to execute them (§${ANCHOR})" >&2
    exit 1
fi

# ---- TRIGGER CLASS A: a pull/hook seam outside scripts/gates/ ----
# A cadence seam is a checked-in executable that invokes the runner and is NOT
# itself a gate (a gate invoking the sweep would be circular, not a cadence).
cadence_ok=""
gate_transition_ok=""
# Only an EXECUTABLE .sh seam counts: a non-script mention (a fixture baseline
# file, a Markdown doc) is a CARRIER, not a trigger (§11.4.201(7)(a)) — measured
# 2026-12-07, the first version of this gate accepted a fastcycle fixture .txt.
cadence_seams=""
while IFS= read -r f; do
    rel="${f#${root}/}"
    case "$rel" in
        scripts/gates/*) continue ;;
        scripts/verify-all-constitution-rules.sh) continue ;;
        *.sh) : ;;
        *) continue ;;
    esac
    [ -x "$f" ] || continue
    grep -qF "$runner_rel" "$f" 2>/dev/null || continue
    cadence_seams="${cadence_seams} ${rel}"
    cadence_ok="yes"
done <<EOF
$(grep -rlF "$runner_rel" "${root}/scripts" 2>/dev/null | sort)
EOF

# ---- TRIGGER CLASS B: an in-repo pipeline/lib seam ----
lib_seam=""
while IFS= read -r f; do
    rel="${f#${root}/}"
    case "$rel" in
        scripts/lib/*) lib_seam="$rel"; break ;;
    esac
done <<EOF
$(grep -rlF "$runner_rel" "${root}/scripts" 2>/dev/null | sort)
EOF

# The two classes must resolve to DIFFERENT seams: one file that both pulls and
# pipelines is one trigger, not two, and one trigger is the edge-triggered shape
# §11.4.233(B) rejects.
if [ -n "$cadence_ok" ] && [ -n "$lib_seam" ]; then
    distinct=""
    for s in $cadence_seams; do
        [ "$s" = "$lib_seam" ] || distinct="${distinct} ${s}"
    done
    if [ -z "$distinct" ]; then
        echo "${GATE}: FAIL — the only seam invoking ${runner_rel} is ${lib_seam}, which is both the cadence and the pipeline seam; one trigger class is the edge-triggered shape §${ANCHOR} rejects" >&2
        exit 1
    fi
fi

if [ -n "$cadence_ok" ]; then
    echo "${GATE}: trigger class A (standing cadence, no edge event needed) — seam(s):${cadence_seams}"
else
    echo "${GATE}: FAIL — no cadence seam outside scripts/gates/ invokes ${runner_rel}; the loop is EDGE-TRIGGERED only, which §${ANCHOR} rejects (a mess arising with no edge event fires would stay un-observed)" >&2
    exit 1
fi

if [ -n "$lib_seam" ]; then
    gate_transition_ok="$lib_seam"
    echo "${GATE}: trigger class B (automated pipeline) — seam: ${lib_seam}"
else
    echo "${GATE}: FAIL — no in-repo pipeline seam (scripts/lib/*.sh) invokes ${runner_rel}; the loop is not wired into the automated pipeline, so a gated transition can proceed without the consistency diff (§${ANCHOR})" >&2
    exit 1
fi

echo "${GATE}: PASS — level-triggered control plane: one registry (${gate_rows} gate rows), one runner, and BOTH trigger classes wired (cadence:${cadence_seams}; pipeline: ${gate_transition_ok}), so the loop is not edge-triggered (§${ANCHOR}, §11.4.32)"
exit 0
