#!/usr/bin/env bash
# cm_readme_badges_match_computed.sh — CM-README-BADGES-MATCH-COMPUTED
# (§11.4.259 README badge row + §11.4.202/§11.4.227 the artifact must agree
#  with the machine that derives it; §11.4.6 no hand-typed badge value)
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# The README badge row is the project's first visual claim about itself — and
# the Readiness badge in it is the PRODUCTION-RELEASE SIGNAL (§11.4.259,
# §11.4.260). A row that says "ready" while the machine that derives it says
# "blocked" is the exact "green badge that proves nothing" §11.4.259 exists to
# forbid: a §11.4 PASS-bluff at the release layer.
#
# Measured when this gate was written (CON-707, 2026-12-05): every derived badge
# in README.md was GREEN while `scripts/badges/compute_badges.sh` computed five
# of them otherwise — anchors red, gates amber, progressive red, twins red,
# readiness BLOCKED. `compute_badges.sh --check` already knew all of it and
# exited 1; NOTHING RAN IT. A check that exists but is reached by no seam is not
# enforcement, it is a file (§11.4.227(A), the same defect one layer down).
#
# ── What this gate asserts (three independent conditions) ───────────────────
#   C1 SOURCE DIGEST — the `source_sha256` recorded by constitution_index.yaml
#      AND by progressive/catalog.json equals sha256(Constitution.md). A stale
#      digest is the ROOT CAUSE form of this drift: the index and the
#      progressive catalog are both generated FROM Constitution.md, so once the
#      digest lags, the derived Anchors/Progressive badges are red and the
#      Readiness gauge cascades to blocked. Read from the computer's own
#      `--facts` output (CANON_SHA / INDEX_SHA / CATALOG_SHA) rather than
#      re-hashed here: one implementation of "what is the source digest",
#      never a second one that can disagree (§11.4.251).
#   C2 ROW EQUALITY — README.md's badge row equals `compute_badges.sh --print`
#      byte for byte (delegated to `compute_badges.sh --check`, so the gate
#      carries no second badge comparison).
#   C3 NOT BLIND — the computer must ANSWER. A missing computer, a missing
#      source, or an unreadable facts dump is exit 2 BLIND, never a pass: a
#      gate that cannot see must not report clean (§11.4.201(6)).
#
# ── What it deliberately does NOT do ────────────────────────────────────────
# It never WRITES a badge and never repairs anything. Rewriting the row is
# `scripts/testing/update_readme_badges.sh`'s job (the release engine and the
# docs-sync path call it); a gate that auto-fixes its own subject can never
# fail, which is the §11.4.249 gate==verifier collapse. It also does not decide
# what a badge SHOULD say — if the truth is red, the gate demands red.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_readme_badges_match_computed.sh [--root DIR] [--compute PATH] [--quiet]
#     --root DIR      project root (default: two levels above this script)
#     --compute PATH  badge computer (default: <root>/scripts/badges/compute_badges.sh)
#     --quiet         print only the verdict line
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   one PASS/FAIL verdict line; on FAIL, the resolved evidence for every failed
#   condition (both digests, and the computed-vs-README row pair).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0  C1 and C2 hold (the README row is the machine's own row)
#   1  drift (C1 stale source digest, and/or C2 row mismatch) — named
#   2  BLIND (computer or a source of truth missing/unreadable) — never a pass
#   64 usage error
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   none (read-only; writes nothing, repairs nothing)
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash, sha256sum (via the computer), and scripts/badges/compute_badges.sh
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.259 (badge row, closed colour vocabulary, Readiness gauge)
#   §11.4.260 (production-readiness tracker — the gauge's source of truth)
#   §11.4.201 (assert the real condition; false finding is a FAIL-bluff)
#   §11.4.227(A) (a gate no seam reaches is a file, not enforcement)
#   §11.4.251 (one implementation of a derivation, never two)
#   §1.1 (paired mutation: cm_readme_badges_match_computed_mutation_test.sh)
#   scripts/badges/compute_badges.sh, scripts/testing/update_readme_badges.sh,
#   config/constitution_rules_sweep.tsv, docs/scripts/cm_readme_badges_match_computed.md
set -uo pipefail

GATE="CM-README-BADGES-MATCH-COMPUTED"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
COMPUTE=""
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "$GATE: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --compute) [ $# -ge 2 ] || { echo "$GATE: --compute needs a value" >&2; exit 64; }; COMPUTE="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '2,80p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 64 ;;
        *) echo "$GATE: unknown argument: $1" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "$GATE: BLIND -- root is not a directory: $ROOT" >&2; exit 2; }
[ -n "$COMPUTE" ] || COMPUTE="$ROOT/scripts/badges/compute_badges.sh"
[ -f "$COMPUTE" ] && [ -r "$COMPUTE" ] || { echo "$GATE: BLIND -- badge computer missing or unreadable: $COMPUTE" >&2; exit 2; }
[ -s "$ROOT/README.md" ] || { echo "$GATE: BLIND -- README.md missing or empty under $ROOT" >&2; exit 2; }

tmp="$(mktemp "${TMPDIR:-/tmp}/cm_badges_match.XXXXXX")" || { echo "$GATE: BLIND -- mktemp failed" >&2; exit 2; }
trap 'rm -f "$tmp"' EXIT

# C1 facts. The computer returns 2 (BLIND) when a source of truth it needs is
# missing — that is BLIND here too, never a pass.
if ! bash "$COMPUTE" --root "$ROOT" --facts >"$tmp" 2>/dev/null; then
    echo "$GATE: BLIND -- compute_badges.sh --facts did not answer (a source of truth is missing); this is not a PASS" >&2
    exit 2
fi
fact() { sed -n "s/^$1=//p" "$tmp" | head -1; }
CANON_SHA="$(fact CANON_SHA)"
INDEX_SHA="$(fact INDEX_SHA)"
CATALOG_SHA="$(fact CATALOG_SHA)"
if [ -z "$CANON_SHA" ] || [ -z "$INDEX_SHA" ] || [ -z "$CATALOG_SHA" ]; then
    echo "$GATE: BLIND -- the facts dump carries no CANON_SHA/INDEX_SHA/CATALOG_SHA; cannot assert the source digest" >&2
    exit 2
fi

rc=0
# C1 — both generated artifacts must record the CURRENT Constitution.md digest.
if [ "$CANON_SHA" != "$INDEX_SHA" ]; then
    echo "$GATE: FAIL -- C1 constitution_index.yaml records a STALE source digest"
    echo "  Constitution.md      = $CANON_SHA"
    echo "  constitution_index   = $INDEX_SHA"
    echo "  repair: python3 scripts/anchors/constitution_generate.py generate --source Constitution.md --groups-dir groups --index-out constitution_index.yaml"
    rc=1
fi
if [ "$CANON_SHA" != "$CATALOG_SHA" ]; then
    echo "$GATE: FAIL -- C1 progressive/catalog.json records a STALE source digest"
    echo "  Constitution.md      = $CANON_SHA"
    echo "  progressive/catalog  = $CATALOG_SHA"
    echo "  repair: python3 progressive/generate_split.py"
    rc=1
fi

# C2 — the README row must BE the computed row. Delegated: one comparator.
if ! bash "$COMPUTE" --root "$ROOT" --check >"$tmp.check" 2>&1; then
    echo "$GATE: FAIL -- C2 README.md's badge row is not the computed row"
    sed -n 's/^/  /p' "$tmp.check" | head -6
    echo "  repair: bash scripts/testing/update_readme_badges.sh   (then regenerate the README twins in the SAME commit"
    echo "          so README.md and README.html/.pdf share a commit time — otherwise the Twins badge is stale)"
    rc=1
fi

[ "$rc" -eq 0 ] || exit "$rc"
[ "$QUIET" -eq 1 ] || echo "$GATE: source digest $CANON_SHA recorded by both constitution_index.yaml and progressive/catalog.json; README badge row is the computed row"
echo "$GATE: PASS -- the README badge row IS the machine's row, and no generated artifact records a stale source digest"
exit 0
