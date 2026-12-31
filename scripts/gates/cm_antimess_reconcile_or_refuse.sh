#!/usr/bin/env bash
# cm_antimess_reconcile_or_refuse.sh — CM-ANTIMESS-RECONCILE-OR-REFUSE gate
# (§11.4.233(C) — every catalogued drift takes EXACTLY ONE dedup-keyed action:
# a reversible auto-safe reconcile, or a refusal plus a bounded operator
# decision; an invariant whose disposition is undefined cannot be reconciled OR
# refused, so it is silently skipped — the anti-mess failure itself).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.233(C) requires each drift to resolve to one of two decidable
# dispositions and to be idempotent on a clean state. That contract is only real
# if every catalogue row CARRIES a decidable disposition, an owner when the
# decision is not automated, a unique dedup key, a machine-readable evidence
# shape, and a CONDITION that is actually a condition (not a restatement of the
# detector's name — a row whose "condition" is the detector's own title states
# nothing the detector can be wrong about).
#
# This gate asserts, per catalogue row:
#   1. the id is `INV-<plane>-NN`, the plane in the closed set {R,G,S,P}, and the
#      id's plane agrees with the row's plane field (the dedup key, §11.4.54
#      discipline: stable, never reused);
#   2. ids are UNIQUE across the catalogue (a dedup key that repeats is not a
#      key);
#   3. reconcile_class is in the closed set {auto-safe, operator-gated} or
#      `owned-by:<CM-NAME>`, and an `owned-by:` owner RESOLVES to a real gate
#      script or to a registered §11.4.227(A) deferral row — an owner that names
#      nothing is the refusal that never happens;
#   4. the evidence shape is in the closed set
#      {verdict-log, tsv-row, exit-code, ratchet-count} (machine-readable only);
#   5. desired_condition is non-empty and is NOT the detector's own basename —
#      the condition must be statable independently of the instrument.
#
# HONEST BOUNDARY (§11.4.6): this proves every catalogued invariant has a
# DECIDABLE reconcile-or-refuse disposition. It does NOT prove any disposition is
# the right one, and it does not prove the reconciler is idempotent — that stays
# with each detector's own §1.1 paired test, which §11.4.233(E) binds.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_antimess_reconcile_or_refuse.sh [--root <dir>]
#     --root <dir>   project root to inspect (default: two levels above this file)
#     -h|--help      print this header
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   PASS banner with the row count and the distribution of dispositions; on FAIL
#   every offending row id with the unmet clause.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, grep, sed, awk. Parses clean under `bash -n`.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 PASS. 1 FAIL — at least one row's disposition is undecidable. 2 BLIND —
#   the catalogue is unreadable, the control needle saw nothing, or a deferral
#   registry that EXISTS cannot be loaded by lib/deferrals_load.sh (unreadable or
#   dangling baseline, symlinked / unreadable deferrals.d, bad fragment); a root
#   with no registry at all counts as zero deferral rows (never PASS on BLIND).
#   3 SKIP — no catalogue exists (latent binding, §11.4.96).
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.233(C) (this clause), §11.4.233(A) (the catalogue), §11.4.233(E)
#   (every detector is a guard — the sibling gate), §11.4.101 (reversible-safe
#   default), §11.4.66 (operator decision for high-blast drift), §11.4.227(A)
#   (deferral registry used to resolve an `owned-by:` owner), §11.4.54 (stable
#   never-reused ids), §11.4.201(7)(b) (control needle), §1.1 (paired mutation
#   test cm_antimess_reconcile_or_refuse_mutation_test.sh).
#
# Classification: universal (§11.4.17).

set -u

GATE="CM-ANTIMESS-RECONCILE-OR-REFUSE"
ANCHOR="11.4.233(C)"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

root=""
while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="$2"; shift 2 ;;
        -h|--help) sed -n '1,60p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done
if [ -z "$root" ]; then
    root="$(cd "${here}/../.." && pwd)"
fi
[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"

catalogue="${root}/config/antimess_invariants.tsv"
# S8: deferral rows are read through the loader (baseline file + deferrals.d fragments), see lib/deferrals_load.sh;
# loaded once below; a loader failure is BLIND (exit 2), never an owner-unresolved FAIL.

if [ ! -f "$catalogue" ]; then
    echo "${GATE}: SKIP — no anti-mess catalogue at config/antimess_invariants.tsv; this project declares no control-plane invariants (§${ANCHOR}, latent binding, never PASS)"
    exit 3
fi
[ -r "$catalogue" ] || { echo "${GATE}: BLIND — ${catalogue} is unreadable" >&2; exit 2; }

# ---- control needle (§11.4.201(7)(b)): a known-present id must be seen, and a
# fabricated one must NOT be (negative control against an over-broad reader).
neg_needle="INV-ZZ-99"
if ! grep -qE '^INV-[RGSP]-[0-9]{2}[[:space:]]' "$catalogue"; then
    if grep -qF -e "$neg_needle" "$catalogue" 2>/dev/null; then
        echo "${GATE}: FAIL — the negative control '${neg_needle}' is present as a row; a fabricated id in the catalogue is a row no reconciler owns" >&2
        exit 1
    fi
    echo "${GATE}: BLIND — control needle found no INV-<plane>-NN row in ${catalogue}; an empty verdict would be a FALSE-NULL (§11.4.201(6))" >&2
    exit 2
fi
if grep -qF -e "$neg_needle" "$catalogue" 2>/dev/null; then
    echo "${GATE}: FAIL — the negative control '${neg_needle}' matched a row; a fabricated id in the catalogue is a row no reconciler owns" >&2
    exit 1
fi

# No baseline file and no deferrals.d at all = a project with no deferral registry = ZERO rows (as before S8, where
# an absent file only meant "no owner resolvable"). A registry that EXISTS (baseline, dangling link or fragment dir)
# must load, or the gate is BLIND (exit 2).
_defl_rows=""
if [ -e "${root}/scripts/gates/gate_ledger_deferrals.tsv" ] || [ -L "${root}/scripts/gates/gate_ledger_deferrals.tsv" ] \
   || [ -e "${root}/scripts/gates/deferrals.d" ] || [ -L "${root}/scripts/gates/deferrals.d" ]; then #MUT-ABSENT
    _defl_rows="$("${here}/lib/deferrals_load.sh" "${root}/scripts/gates")" \
        || { echo "${GATE}: BLIND — deferral registry not loadable via ${here}/lib/deferrals_load.sh (see message above)" >&2; exit 2; }
fi

rows=0
fails=0
auto_safe=0
operator_gated=0
owned_by=0

# Pre-collect ids to detect duplicates (the dedup key must be unique).
ids="$(awk -F'\t' '$1 ~ /^INV-/ {print $1}' "$catalogue" | sort)"
dup_ids="$(printf '%s\n' "$ids" | uniq -d | tr '\n' ' ')"

while IFS=$'\t' read -r id plane condition detector paired_test reconcile evidence; do
    case "$id" in ''|\#*) continue ;; esac
    case "$id" in INV-*) : ;; *) continue ;; esac
    rows=$((rows + 1))
    bad=""

    # 1. id shape + plane agreement
    if ! printf '%s' "$id" | grep -qE '^INV-[RGSP]-[0-9]{2}$'; then
        bad="${bad} id-not-INV-plane-NN;"
    else
        id_plane="$(printf '%s' "$id" | cut -d- -f2)"
        [ "$id_plane" = "$plane" ] || bad="${bad} plane-mismatch(id=${id_plane},field=${plane});"
    fi

    # 2. duplicate dedup key
    case " ${dup_ids} " in
        *" ${id} "*) bad="${bad} duplicate-dedup-key;" ;;
    esac

    # 3. reconcile disposition
    case "$reconcile" in
        auto-safe) auto_safe=$((auto_safe + 1)) ;;
        operator-gated) operator_gated=$((operator_gated + 1)) ;;
        owned-by:*)
            owned_by=$((owned_by + 1))
            owner="${reconcile#owned-by:}"
            owner_slug="$(printf '%s' "$owner" | tr 'A-Z' 'a-z' | tr '-' '_')"
            resolved=""
            [ -f "${root}/scripts/gates/${owner_slug}.sh" ] && resolved="gate-script"
            if [ -z "$resolved" ] && printf '%s\n' "$_defl_rows" | grep -qE "^${owner}[[:space:]]"; then
                resolved="deferral-row"
            fi
            [ -n "$resolved" ] || bad="${bad} owned-by-owner-unresolved(${owner});"
            ;;
        ''|*) bad="${bad} reconcile-class-not-in-closed-set(${reconcile:-empty});" ;;
    esac

    # 4. evidence shape
    case "$evidence" in
        verdict-log|tsv-row|exit-code|ratchet-count) : ;;
        *) bad="${bad} evidence-shape-not-machine-readable(${evidence:-empty});" ;;
    esac

    # 5. the condition must be a CONDITION, not the detector's own title
    det_base="$(basename "${detector:-none}" .sh)"
    if [ -z "$condition" ]; then
        bad="${bad} desired-condition-empty;"
    elif [ "$condition" = "$det_base" ]; then
        bad="${bad} desired-condition-is-the-detector-name;"
    fi

    if [ -n "$bad" ]; then
        fails=$((fails + 1))
        echo "${GATE}: FAIL — ${id}:${bad}"
    fi
done < "$catalogue"

echo "${GATE}: catalogue — ${rows} invariant row(s); dispositions auto-safe=${auto_safe} operator-gated=${operator_gated} owned-by=${owned_by}"

if [ "$rows" -eq 0 ]; then
    echo "${GATE}: FAIL — the catalogue declares no INV- row; an empty control plane reconciles nothing (§${ANCHOR})" >&2
    exit 1
fi
if [ "$fails" -ne 0 ]; then
    echo "${GATE}: FAIL — ${fails} row(s) carry an undecidable reconcile-or-refuse disposition; §${ANCHOR} refuses a drift whose disposition is undefined, so such a row is silently skipped" >&2
    exit 1
fi

echo "${GATE}: PASS — every one of ${rows} catalogued invariant carries a unique dedup key, a closed-set disposition (auto-safe / operator-gated / resolvable owned-by), a machine-readable evidence shape and a real condition, so reconcile-or-refuse is defined for every drift (§${ANCHOR})"
exit 0
