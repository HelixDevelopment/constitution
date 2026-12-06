#!/usr/bin/env bash
# lib_invariant_ratchet.sh — shared VERDICT + RATCHET tail for the
# documentation-integrity "invariant family" gates.
#
# It deliberately does NOT name those gates' CM-* identifiers anywhere: the
# §11.4.227(A) ledger's structural instrument greps gate scripts for a gate name,
# and a library that MENTIONS a name is a CARRIER, not an implementation
# (§11.4.201(7)(a)). Measured 2026-12-07: naming them here made the ledger credit
# this library as the gate site for two of them.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Each gate in this family computes an independent set of named invariants and a
# DEBT count, then needs the SAME closing behaviour: a monotone-decreasing ratchet
# against a checked-in baseline, a `--strict` hard bar, and the
# 0-PASS / 1-FAIL / 2-BLIND / 3-SKIP exit-code contract. Four byte-identical
# copies of that tail differing only in a variable NAME is exactly the
# near-identical fork §11.4.251 forbids, so the tail lives ONCE here and the
# gates supply DATA (§11.4.251 role-as-data-pack).
#
# ── What the CALLER supplies ─────────────────────────────────────────────────
#   $GATE        gate name (for messages)
#   $ANCHOR      anchor number
#   $verdict_tag the single-line verdict tag, e.g. COMMITDOC-VERDICT
#   $debt        the measured violation/debt count (integer)
#   $summary     an opaque detail string repeated on the verdict line
#   $baseline    baseline file path
#   $do_ratchet  1 to lower the baseline when the debt shrinks
#   $strict      1 to demand zero
#   $retain_ids  optional: the invariant IDs ACCEPTED AS UNMET (space-separated).
#                When set, an unmet ID OUTSIDE this set is a REGRESSION and FAILs
#                even if the debt count did not grow — a count-only ratchet lets
#                one invariant regress while another improves, which is exactly
#                how a governed set silently rots. Empty = count-only ratchet.
#
# ── Contract (§11.4.201(1)/(4)/(6)) ─────────────────────────────────────────
#   The baseline is a file whose single non-comment line is an integer. A gate
#   that cannot read it reports SKIP with no baseline, never PASS — an unmeasured
#   tree is not a clean tree. `--strict` ignores the file entirely.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only, EXCEPT `--ratchet`, which rewrites the baseline's value line.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.251 (one copy of shared logic, role values as data), §11.4.135
#   (ratchet), §11.4.224(E) (adoption fence), §11.4.201(1)/(4)/(6), §1.1.
#
# Classification: universal (§11.4.17).

# cm_ratchet_baseline_value <file> — the single non-comment integer, or empty.
cm_ratchet_baseline_value() {
    [ -f "$1" ] || return 0
    awk '/^[ \t]*#/ {next} /^[ \t]*$/ {next} {gsub(/^[ \t]+|[ \t]+$/,"",$0); print; exit}' "$1"
}

# cm_ratchet_finalize — evaluate and EXIT with the gate's verdict code.
# Args (all positional, in order): gate anchor verdict_tag debt summary
#                                  baseline do_ratchet strict retain_ids
cm_ratchet_finalize() {
    local gate="$1" anchor="$2" tag="$3" debt="$4" summary="$5" baseline="$6"
    local do_ratchet="$7" strict="$8" retain_ids="${9:-}"

    local base
    base="$(cm_ratchet_baseline_value "$baseline")"
    case "$base" in ''|*[!0-9]*) base=-1 ;; esac

    if [ "$do_ratchet" = "1" ] && [ "$base" -ge 0 ] && [ "$debt" -lt "$base" ]; then
        {
            printf '# %s ratchet baseline (§%s).\n' "$gate" "$anchor"
            printf '# One value line: the accepted maximum debt count.\n'
            printf '# Monotone-decreasing: a HIGHER count FAILs (§11.4.135).\n'
            printf '# Tightened by the --ratchet flag.\n'
            printf '%s\n' "$debt"
        } > "$baseline"
        printf '%s: ratchet — baseline lowered %s -> %s\n' "$gate" "$base" "$debt"
        base="$debt"
    fi

    if [ "$strict" = "1" ]; then
        if [ "$debt" -gt 0 ]; then
            printf '%s\tFAIL\t%s\tstrict\n' "$tag" "$summary"
            printf '%s: FAIL — %s unmet §%s invariant(s)/violation(s) (--strict demands zero)\n' "$gate" "$debt" "$anchor" >&2
            exit 1
        fi
        printf '%s\tPASS\t%s\tstrict\n' "$tag" "$summary"
        printf '%s: PASS — no unmet §%s invariant (strict)\n' "$gate" "$anchor"
        exit 0
    fi

    if [ "$base" -lt 0 ]; then
        printf '%s\tSKIP\t%s\tnone\n' "$tag" "$summary"
        printf '%s: SKIP — no ratchet baseline at %s; measured %s §%s violation(s). Seed one with --ratchet, or demand zero with --strict\n' \
            "$gate" "$baseline" "$debt" "$anchor"
        exit 3
    fi

    # retain_ids is a strict SUPERSET check: every unmet ID must be one the
    # baseline already accepts as unmet. The caller has already put them in
    # $retain_ids; an ID outside it is a regression.
    if [ -n "$retain_ids" ]; then
        local base_ids regressions="" x
        base_ids="$(awk '/^[ \t]*#/ {next} /^[ \t]*$/ {next} {print $1}' "$baseline" 2>/dev/null | sort -u | tr '\n' ' ')"
        for x in $retain_ids; do
            case " $base_ids " in
                *" $x "*) : ;;
                *) regressions="${regressions} ${x}" ;;
            esac
        done
        if [ -n "$regressions" ]; then
            printf '%s\tFAIL\t%s\t%s\n' "$tag" "$summary" "$(printf '%s' "$base_ids" | tr ' ' ',' | sed 's/,$//')"
            printf '%s: FAIL — invariant(s)%s are unmet and NOT in the accepted baseline set [%s]\n' "$gate" "$regressions" "$base_ids" >&2
            exit 1
        fi
    elif [ "$debt" -gt "$base" ]; then
        printf '%s\tFAIL\t%s\t%s\n' "$tag" "$summary" "$base"
        printf '%s: FAIL — %s violation(s) exceed the accepted baseline %s: %s NEW\n' \
            "$gate" "$debt" "$base" "$((debt - base))" >&2
        exit 1
    fi

    if [ "$debt" -lt "$base" ]; then
        printf '%s: PASS — %s violation(s), BELOW the baseline %s; run --ratchet to lock the improvement in (§%s)\n' \
            "$gate" "$debt" "$base" "$anchor"
    else
        printf '%s: PASS — %s violation(s), at the accepted baseline %s (§%s; ratchet is monotone-decreasing)\n' \
            "$gate" "$debt" "$base" "$anchor"
    fi
    printf '%s\tPASS\t%s\t%s\n' "$tag" "$summary" "$base"
    exit 0
}
