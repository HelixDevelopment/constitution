#!/usr/bin/env bash
# require_independent_digests.sh — release seam for the reviewed-digest lock (§11.4.305 gate paragraph; §11.4.240).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# The reviewed-digest step of the propagation engine (scripts/gates/lib/covenant_propagation_engine.sh,
# _cpe_reviewed_digests) reports a producer-recorded digest as a lock, never as a review, and refuses it only under
# CPE_REQUIRE_INDEPENDENT_DIGESTS=1. The round-1 review of the §11.4.305 structural re-scope (2026-12-08, finding F5)
# found that no hook, release step or pre-build run set that switch, so the refusal existed only on paper. This script
# is the seam: release_all.sh step VALIDATE runs it, and it runs the CM-COVENANT-114-<N>-PROPAGATION gate of every
# anchor that has digest rows, or is in the engine's static digest floor, under that switch. Any non-zero gate refuses
# the release.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   require_independent_digests.sh [--root <canon-repository>]   (default: the repository this script lives in)
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0  every such gate passed with independent-review digests bound to tracked review files
#   1  a gate failed (a producer-recorded digest, a changed locked body, a missing row) or was BLIND
#   2  this script could not run (no digest pack, a gate wrapper missing, the floor unreadable)
#
# ── Honest boundary (§11.4.6) ────────────────────────────────────────────────
# It proves each locked body matches a digest whose row names a tracked review file holding a GO line. It does not
# prove who wrote that file: on a single-uid host the separation is the instance tier at best (§11.4.240(F)).
# Side-effects: none (read-only; runs read-only gates). Dependencies: bash, coreutils, git. Classification:
# universal (§11.4.17).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "require_independent_digests: --root needs a value" >&2; exit 2; }; ROOT="$2"; shift 2 ;;
        -h|--help) sed -n '2,25p' "$0"; exit 0 ;;
        *) echo "require_independent_digests: unknown argument: $1" >&2; exit 2 ;;
    esac
done
GATES="$ROOT/scripts/gates"
PACK="$GATES/covenant_reviewed_digests.tsv"
ENGINE="$GATES/lib/covenant_propagation_engine.sh"
[ -r "$PACK" ] || { echo "require_independent_digests: BLIND — digest pack not readable: $PACK" >&2; exit 2; }
[ -r "$ENGINE" ] || { echo "require_independent_digests: BLIND — engine not readable: $ENGINE" >&2; exit 2; }
# _cpe_contained_regular: byte-identical copy of the path rule in scripts/gates/lib/covenant_propagation_engine.sh
# (round-1 review of the §11.4.305 structural replacement, finding F1). Every file this seam reads or runs must be a
# regular file whose physical path equals its lexical path under the physical root (no symbolic link anywhere).
_cpe_contained_regular() {
    local base="$1" rel="$2" p rp
    case "/${rel}/" in *"/../"*|*"/./"*|*"//"*) return 1 ;; esac
    p="${base}/${rel}"
    if [ ! -f "$p" ] || [ -L "$p" ]; then return 1; fi
    rp="$(realpath -e -- "$p" 2>/dev/null)" || return 1
    [ "$rp" = "$p" ]
}
ROOT_P="$(cd -P "$ROOT" 2>/dev/null && pwd)" || { echo "require_independent_digests: BLIND — root not resolvable: $ROOT" >&2; exit 2; }
for _rel in scripts/gates/covenant_reviewed_digests.tsv scripts/gates/lib/covenant_propagation_engine.sh; do
    _cpe_contained_regular "$ROOT_P" "$_rel" || {
        echo "require_independent_digests: BLIND — $_rel is a symbolic link, lies below one, or is not a regular file under $ROOT_P" >&2; exit 2; }
done
floor="$(bash -c '. "$1" >/dev/null 2>&1 && printf "%s" "${_CPE_DIGEST_FLOOR-UNSET}"' _ "$ENGINE")"
if [ "$floor" = "UNSET" ] || [ -z "$floor" ]; then
    echo "require_independent_digests: BLIND — the engine defines no _CPE_DIGEST_FLOOR" >&2; exit 2
fi
anchors="$( { awk -F'\t' '/^[[:space:]]*(#|$)/ {next} {print $1}' "$PACK"; for a in $floor; do printf '%s\n' "$a"; done; } | sort -u)"
if [ -z "$anchors" ]; then
    echo "require_independent_digests: BLIND — no anchor found in the digest pack or the floor" >&2; exit 2
fi
worst=0; n=0
for a in $anchors; do
    case "$a" in 11.4.[0-9]*) ;; *) echo "require_independent_digests: BLIND — malformed anchor «$a»" >&2; exit 2 ;; esac
    w="$GATES/cm_covenant_114_${a##11.4.}_propagation.sh"
    [ -f "$w" ] || { echo "require_independent_digests: BLIND — gate wrapper missing for §$a: $w" >&2; exit 2; }
    _cpe_contained_regular "$ROOT_P" "scripts/gates/${w##*/}" || {
        echo "require_independent_digests: BLIND — gate wrapper for §$a is a symbolic link, lies below one, or is not a regular file: $w" >&2; exit 2; }
    out="$(CPE_REQUIRE_INDEPENDENT_DIGESTS=1 bash "$w" --root "$ROOT" 2>&1)"; rc=$?
    n=$((n + 1))
    if [ "$rc" -eq 0 ]; then
        echo "✅ §$a: propagation gate passed with CPE_REQUIRE_INDEPENDENT_DIGESTS=1"
    else
        echo "❌ §$a: propagation gate rc $rc with CPE_REQUIRE_INDEPENDENT_DIGESTS=1"
        printf '%s\n' "$out" | grep -E '^(❌|.*BLIND)' | sed 's/^/      /' | head -n 12
        worst=1
    fi
done
if [ "$worst" -ne 0 ]; then
    echo "❌ REQUIRE-INDEPENDENT-DIGESTS: refused — at least one of $n gate(s) failed under the independent-review switch"
    exit 1
fi
echo "✅ REQUIRE-INDEPENDENT-DIGESTS: $n gate(s) passed under the independent-review switch"
exit 0
