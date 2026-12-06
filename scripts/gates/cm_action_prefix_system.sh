#!/usr/bin/env bash
# cm_action_prefix_system.sh — CM-ACTION-PREFIX-SYSTEM gate (§11.4.140 — the
# ACTION_NAME :: prompt-prefix system: a single registry declares the actions,
# the registry's rows are well-formed, and an expansion engine plus a harness
# hook actually consume it; a registry nothing expands is prose in YAML).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.140 mandates that every ACTION_NAME form (NAME ::, DEFAULT::NAME ::,
# /NAME, /DEFAULT::NAME, NAME --->, and the single-colon registered-action form)
# resolves through ONE registered action set. The load-bearing condition is not
# "a YAML file exists" — it is that the declared rows are structurally complete
# (so an unknown form is a NO-OP rather than a guess, §11.4.6) AND that an
# expansion engine consumes them at a live seam. This gate asserts:
#   1. actions/registry.yaml exists and declares at least one action;
#   2. every action block carries name, version, namespaces, summary and
#      expansion — a row missing a field cannot expand deterministically;
#   3. action names are unique (a duplicate shadows one of the two silently);
#   4. the expansion engine script exists, is executable and parses;
#   5. a harness hook or installer references that engine (the seam).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_action_prefix_system.sh [--root <dir>]
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   PASS banner naming the registry, action count, engine and seam; the unmet
#   condition on FAIL.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, awk, grep, sed. Parses clean under `bash -n`. Does NOT require a YAML
#   library: it reads the two-level list-of-mappings shape the registry uses.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.140 (this gate's mandate), §11.4.6 (an unregistered form must be a
#   NO-OP, never a guess), §11.4.196(F) (configured ≠ in use), §11.4.201 (the
#   real condition, needle-proven), §11.4.96 (latent binding), §1.1 (paired
#   mutation test cm_action_prefix_system_mutation_test.sh).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — registry well-formed, engine present+parseable, and referenced by a seam.
#   1 — a condition above is unmet.
#   2 — BLIND: root/registry unreadable, or the control needle fails.
#   3 — SKIP: no actions/registry.yaml — the project declares no prefix system
#       (latent binding, never PASS).
#
# Classification: universal (§11.4.17).

set -u

GATE="CM-ACTION-PREFIX-SYSTEM"
ANCHOR="11.4.140"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

root=""
while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="$2"; shift 2 ;;
        -h|--help) sed -n '1,45p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done
if [ -z "$root" ]; then
    root="$(cd "${here}/../.." && pwd)"
fi
[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"

registry="${root}/actions/registry.yaml"
if [ ! -f "$registry" ]; then
    echo "${GATE}: SKIP — no actions/registry.yaml; this project declares no action-prefix system (§11.4.96 latent binding, never PASS)"
    exit 3
fi

# ---- control needle: the reader must be able to SEE the registry's own
# top-level key before any count is believed (§11.4.201(7)(b), §11.4.273).
grep -qE '^actions:' "$registry" || {
    echo "${GATE}: BLIND — control needle 'actions:' not found in actions/registry.yaml; the reader is not seeing the registry, so no verdict is possible" >&2
    exit 2
}

# ---- conditions 1-3: rows, fields, uniqueness (single awk pass over the
# list-of-mappings shape; a new block starts at '  - name:').
report="$(awk '
    /^actions:[[:space:]]*$/ { inact=1; next }
    /^[A-Za-z_]/ { inact=0 }
    !inact { next }
    /^[[:space:]]*-[[:space:]]+name:/ { if (inb) emit(); inb=1; nm=$0; sub(/^[[:space:]]*-[[:space:]]+name:[[:space:]]*/, "", nm); gsub(/["'"'"']/, "", nm); gsub(/[[:space:]]+$/, "", nm); blocks++; next }
    inb && /^[[:space:]]+[A-Za-z_]+:/ {
        key=$0; sub(/^[[:space:]]+/, "", key); sub(/:.*/, "", key)
        seen[key]=1
    }
    function emit(   k) {
        if (nm == "") { missing_name++ }
        else {
            for (k in seen) { }
            if (!seen["version"])   miss[nm] = miss[nm] " version"
            if (!seen["namespaces"]) miss[nm] = miss[nm] " namespaces"
            if (!seen["summary"])   miss[nm] = miss[nm] " summary"
            if (!seen["expansion"]) miss[nm] = miss[nm] " expansion"
            cnt[nm]++
        }
        split("", seen)
    }
    END {
        if (inb) emit()
        bad=0; dupe=0
        for (n in miss) { bad++; detail = detail " [" n ":" miss[n] "]" }
        for (n in cnt) if (cnt[n] > 1) { dupe++; ddetail = ddetail " [" n "x" cnt[n] "]" }
        printf "%d %d %d %s|%s\n", blocks + 0, bad + 0, dupe + 0, detail, ddetail
    }
' "$registry")"
blocks="${report%% *}"; rest="${report#* }"
bad="${rest%% *}"; rest2="${rest#* }"
dupe="${rest2%% *}"; details="${rest2#* }"
missing_detail="${details%%|*}"; dupe_detail="${details#*|}"

if [ "${blocks:-0}" -lt 1 ]; then
    echo "${GATE}: FAIL — actions/registry.yaml declares no action block: an empty registry cannot expand the §${ANCHOR} forms" >&2
    exit 1
fi
if [ "${bad:-0}" -gt 0 ]; then
    echo "${GATE}: FAIL — ${bad} action block(s) miss a required field (version/namespaces/summary/expansion):${missing_detail} — an incomplete row cannot expand deterministically (§${ANCHOR})" >&2
    exit 1
fi
if [ "${dupe:-0}" -gt 0 ]; then
    echo "${GATE}: FAIL — duplicate action name(s):${dupe_detail} — two rows under one name shadow each other silently (§${ANCHOR})" >&2
    exit 1
fi

# ---- condition 4: the expansion engine exists, is executable, parses
engine=""
for cand in "${root}/scripts/hooks/action_prefix_expand.sh" "${root}/scripts/action_prefix_lib.sh"; do
    [ -f "$cand" ] && { engine="$cand"; break; }
done
if [ -z "$engine" ]; then
    echo "${GATE}: FAIL — no expansion engine (scripts/hooks/action_prefix_expand.sh or scripts/action_prefix_lib.sh): the registry declares rows nothing can expand (§${ANCHOR}, §11.4.196(F))" >&2
    exit 1
fi
bash -n "$engine" 2>/dev/null || { echo "${GATE}: FAIL — expansion engine ${engine} does not parse under bash -n (§11.4.67)" >&2; exit 1; }

# ---- condition 5: a live seam references the engine
seam_hits=0
for seam in "${root}/.claude/settings.json" "${root}/scripts/install_action_prefix.sh" "${root}/scripts/hooks/pre-commit"; do
    [ -f "$seam" ] || continue
    grep -q 'action_prefix_expand\.sh' "$seam" && seam_hits=$((seam_hits + 1))
done
if [ "$seam_hits" -lt 1 ]; then
    echo "${GATE}: FAIL — no harness hook or installer references action_prefix_expand.sh: the expansion engine is never invoked (§${ANCHOR}, §11.4.196(F) configured-is-not-in-use)" >&2
    exit 1
fi

echo "${GATE}: PASS — actions/registry.yaml declares ${blocks} well-formed, uniquely-named action block(s); expansion engine $(basename "$engine") parses and is referenced by ${seam_hits} live seam(s) (§${ANCHOR})"
exit 0
