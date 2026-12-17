#!/usr/bin/env bash
# cm_state_tracker_mirror.sh — CM-STATE-TRACKER-MIRROR gate (§11.4.294(I) — the
# external-tracker mirror carries BOTH workable-item states, one-way from the
# database, and reports offline honestly).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.294 binds the reproduction/investigation states into the workable-item
# lifecycle. Clause (I) pins the MIRROR half: "The external-tracker mirror is
# one-way database to tracker: two description header lines and two tags, the
# §11.4.86 fingerprint extended with both values, a sink-side read-back of at
# least three sampled items, offline reported UNCONFIRMED."
#
# That is a mechanism contract on the mirror ENGINE, and it can rot silently: a
# refactor that drops the two header lines leaves every mirrored issue looking
# current while the states never reach it. This gate checks the mechanism
# invariants every run, and the SINK-READBACK invariant only when the mirror is
# actually enabled in this project.
#
#   X1 ENGINE-PRESENT       the declared mirror engine exists
#   X2 REPRODUCTION-HEADER  the engine emits a `Reproduction:` description header
#   X3 INVESTIGATION-HEADER the engine emits an `Investigation:` description header
#   X4 TAGS-DECLARED        the engine declares both state TAG names
#   X5 FINGERPRINT-EXTENDED the §11.4.86 content fingerprint includes both states
#   X6 OFFLINE-UNCONFIRMED  an offline run is reported UNCONFIRMED, never "synced"
#   X7 SINK-READBACK        a read-back artefact sampling >= 3 items exists.
#                           Only evaluable when the mirror is ENABLED; with the
#                           mirror off (the §11.4.300(A) default) it is not
#                           evaluable and is therefore not evaluated — an honest
#                           SKIP-per-invariant, never a PASS and never a FAIL.
#
# ── Ratchet ──────────────────────────────────────────────────────────────────
# Shared tail (lib_invariant_ratchet.sh), retain-IDs semantics: an unmet
# invariant outside the accepted baseline set is a REGRESSION.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_state_tracker_mirror.sh [--root <dir>] [--engine-dir <rel>]
#        [--declaration <rel>] [--readback <rel>] [--baseline <file>]
#        [--ratchet] [--strict] [--quiet] [--help]
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `MIRROR-VERDICT<TAB><PASS|FAIL|BLIND|SKIP><TAB><unmet>/<evaluated><TAB><baseline>`
#   plus one `MIRROR-UNMET<TAB><X-id><TAB><reason>` line per unmet invariant.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only, EXCEPT `--ratchet`, which rewrites the baseline's value line.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, grep, awk. Parses clean under `bash -n`.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.294(I) (this clause), §11.4.300 (the mirror engine + its default-off
#   declaration — NOT restated here), §11.4.86 (the content fingerprint),
#   §11.4.296 (the inbound direction, which is the OPPOSITE flow and is owned by a
#   different gate), §11.4.201(1)/(6), §11.4.251, §1.1 (paired mutation test
#   cm_state_tracker_mirror_mutation_test.sh).
#
# Classification: universal (§11.4.17) — every path is consumer DATA.

set -u

GATE="CM-STATE-TRACKER-MIRROR"
ANCHOR="11.4.294"
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

root=""
engine_dir="scripts/issue_sync"
declaration=".workable-items-sync.yaml"
readback=""
baseline=""
do_ratchet=0
strict=0
quiet=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root) root="${2:-}"; shift 2 ;;
        --engine-dir) engine_dir="${2:-}"; shift 2 ;;
        --declaration) declaration="${2:-}"; shift 2 ;;
        --readback) readback="${2:-}"; shift 2 ;;
        --baseline) baseline="${2:-}"; shift 2 ;;
        --ratchet) do_ratchet=1; shift ;;
        --strict) strict=1; shift ;;
        --quiet) quiet=1; shift ;;
        -h|--help) sed -n '1,58p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done

[ -n "$root" ] || root="$(cd "${here}/../.." && pwd)"
[ -d "$root" ] || { echo "${GATE}: BLIND — project root not found: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"
[ -n "$baseline" ] || baseline="${here}/cm_state_tracker_mirror_baseline.txt"
cd "${root:?}" || { echo "${GATE}: BLIND — cannot enter root ${root:?}" >&2; exit 2; }

if [ ! -d "$engine_dir" ]; then
    echo "${GATE}: SKIP — no mirror engine at '${engine_dir}' in ${root}; §${ANCHOR}(I) has no subject (latent binding, §11.4.96)"
    exit 3
fi

# the engine corpus: its sources, read once
engine_text="$(mktemp)"
trap 'rm -f "${engine_text:?}"' EXIT
engine_files="$(find "$engine_dir" -type f \( -name '*.py' -o -name '*.go' -o -name '*.sh' \) ! -path '*/__pycache__/*' 2>/dev/null | sort)"
n_engine_files=0
for f in $engine_files; do
    [ -f "$f" ] || continue
    n_engine_files=$((n_engine_files + 1))
    grep -h . "$f" >> "$engine_text" 2>/dev/null || true
done
if [ "$n_engine_files" -eq 0 ]; then
    echo "${GATE}: BLIND — the engine directory '${engine_dir}' holds no source file; every invariant would read unmet, which is a FALSE-NULL (§11.4.201(6))" >&2
    exit 2
fi

# ---- CONTROL NEEDLE, positive: the reader must see the engine's own code.
if ! grep -qE 'def |func |^#!/' "$engine_text" 2>/dev/null; then
    echo "${GATE}: BLIND — the engine corpus contains no 'def'/'func'/shebang line; the reader cannot see source content, so its census is a FALSE-NULL (§11.4.201(6))" >&2
    exit 2
fi
# ---- CONTROL NEEDLE, negative: a fabricated token must never be found.
if grep -qF -- 'MIRROR_ZZ_ABSENT_NEEDLE' "$engine_text" 2>/dev/null; then
    echo "${GATE}: BLIND — negative control 'MIRROR_ZZ_ABSENT_NEEDLE' was found in the engine corpus; the reader is too broad to certify anything" >&2
    exit 2
fi

unmet_id=""
unmet_reason=""
evaluated=0
add_unmet() { unmet_id="${unmet_id} $1"; unmet_reason="${unmet_reason}
$1	$2"; }

# ---- X1 the engine is present (already established by the directory check, but
# an empty-but-present directory is a different state and deserves its own row)
evaluated=$((evaluated + 1))

# ---- X2/X3 the two description header lines
for pair in "X2:Reproduction:" "X3:Investigation:"; do
    id="${pair%%:*}"; token="${pair#*:}"
    evaluated=$((evaluated + 1))
    grep -qF -- "$token" "$engine_text" 2>/dev/null || \
        add_unmet "$id" "the engine never emits the '${token}' description header line §${ANCHOR}(I) requires"
done

# ---- X4 both state TAG names are declared. The tag names are consumer DATA; a
# project that names them differently declares them through the readback/decl key
# `state_tags:` in its mirror declaration.
state_tags="reproduction-state investigation-state"
if [ -f "$declaration" ]; then
    declared_tags="$(awk -F: '/^state_tags:/{sub(/^state_tags:[[:space:]]*/,""); print; exit}' "$declaration" 2>/dev/null)"
    [ -n "$declared_tags" ] && state_tags="$declared_tags"
fi
evaluated=$((evaluated + 1))
missing_tags=""
for t in $state_tags; do
    t="$(printf '%s' "$t" | tr -d '[],')"
    [ -n "$t" ] || continue
    grep -qF -- "$t" "$engine_text" 2>/dev/null || missing_tags="${missing_tags} ${t}"
done
[ -z "$missing_tags" ] || add_unmet "X4" "the engine declares no state tag(s):${missing_tags} (§${ANCHOR}(I) requires two tags)"

# ---- X5 the content FINGERPRINT carries both state values. Checking merely that
# the tokens appear SOMEWHERE in the engine is not enough: a fixture that keeps
# them in its description-header helper while dropping them from the fingerprint
# passed a token-only check (measured 2026-12-07, mutation T6 slipped through).
# So the tokens must appear INSIDE the fingerprint function's own body — the
# region from the function's `def`/`func` line to the next top-level
# `def`/`func`/`class`/`}`.
evaluated=$((evaluated + 1))
fp_body=""
while IFS= read -r ef; do
    [ -f "$ef" ] || continue
    body="$(awk '
        /^(def|func)[[:space:]]+[A-Za-z_]*[[:space:]]*(\(|[A-Za-z_ ]*\()/ {
            if (name ~ /(content_hash|fingerprint|payload|build|hash)/) { inblk=0 }
        }
        /^(def|func)[[:space:]]+[A-Za-z_]*(content_hash|fingerprint|payload|build|hash)/ { inblk=1; name=$2; print; next }
        /^(def|func|class)[[:space:]]/ { inblk=0 }
        /^}/ { inblk=0 }
        inblk { print }
    ' "$ef" 2>/dev/null)"
    [ -n "$body" ] && fp_body="${fp_body}
${body}"
done <<EFS
$engine_files
EFS

if [ -z "$fp_body" ]; then
    add_unmet "X5" "no fingerprint function (content_hash/fingerprint/payload/build) is identifiable in the engine, so its state coverage cannot be proven"
elif ! printf '%s' "$fp_body" | grep -q 'reproduction_state' || \
     ! printf '%s' "$fp_body" | grep -q 'investigation_state'; then
    add_unmet "X5" "the fingerprint function does NOT carry BOTH 'reproduction_state' and 'investigation_state' in its own body, so a state change cannot re-arm §11.4.86 freshness"
fi

# ---- X6 offline is reported UNCONFIRMED, never as a successful sync
evaluated=$((evaluated + 1))
if ! grep -qF -- 'UNCONFIRMED' "$engine_text" 2>/dev/null; then
    add_unmet "X6" "the engine never reports UNCONFIRMED; an offline run must not read as 'synced' (§${ANCHOR}(I))"
fi

# ---- X7 sink-side read-back, only evaluable when the mirror is ENABLED
mirror_off=1
if [ -f "$declaration" ] && awk '/^enabled:[[:space:]]*true/{found=1} END{exit !found}' "$declaration" 2>/dev/null; then
    mirror_off=0
fi
if [ "$mirror_off" -eq 0 ]; then
    evaluated=$((evaluated + 1))
    if [ -z "$readback" ] || [ ! -f "$readback" ]; then
        add_unmet "X7" "the mirror is ENABLED but no sink-side read-back artefact exists (${readback:-not declared}); §${ANCHOR}(I) requires a read-back of at least three sampled items"
    else
        sampled="$(grep -c '^' "$readback" 2>/dev/null || true)"
        [ "${sampled:-0}" -ge 3 ] || add_unmet "X7" "the read-back artefact '${readback}' samples ${sampled:-0} item(s), below the required 3"
    fi
fi

# count without a throwaway loop variable (an unused loop var is SC2034 noise and
# hides that the value is never needed)
unmet_count="$(printf '%s\n' $unmet_id | grep -c . || true)"
unmet_count="${unmet_count:-0}"

if [ "$quiet" -eq 0 ] && [ "$unmet_count" -gt 0 ]; then
    printf '%s' "$unmet_reason" | awk -F'\t' 'NF>=2 && $1!=""{printf "MIRROR-UNMET\t%s\t%s\n", $1, $2}'
fi
[ "$mirror_off" -eq 1 ] && [ "$quiet" -eq 0 ] && \
    echo "MIRROR-NOTE	sink-readback	X7 not evaluated: the mirror is OFF in this project (§11.4.300(A) default), so no sink exists to read back"

if [ "$evaluated" -eq 0 ]; then
    echo "${GATE}: BLIND — zero invariants were evaluable (§11.4.201(6))" >&2
    exit 2
fi

# ---- the shared VERDICT + RATCHET tail (§11.4.251)
# shellcheck source=lib_invariant_ratchet.sh
. "${here}/lib_invariant_ratchet.sh"

cm_ratchet_finalize "$GATE" "$ANCHOR" "MIRROR-VERDICT" "$unmet_count" "${unmet_count}/${evaluated}" "$baseline" "$do_ratchet" "$strict" "${unmet_id}"
