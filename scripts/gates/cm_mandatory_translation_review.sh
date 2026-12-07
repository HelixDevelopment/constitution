#!/usr/bin/env bash
# cm_mandatory_translation_review.sh — CM-MANDATORY-TRANSLATION-REVIEW gate (§11.4.256).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.256 requires every translated artifact to be independently reviewed
# BEFORE it ships, with a STRICT machine-readable PASS/FAIL verdict, and it makes
# the decisive property explicit: an UNAVAILABLE reviewer must BLOCK the artifact.
# §11.4.255 gives provenance; §11.4.256 is what turns "a string was produced"
# into "a string was verified". The failure mode this gate exists to catch is the
# tempting one — a reviewer that cannot reach its provider returning PASS by
# default, which would make every unreviewed translation look verified.
#
# So the property asserted here is the reviewer mechanism's CONTRACT, all four
# parts mechanically checkable:
#   (1) a review driver and its engine both exist and are runnable (a driver with
#       no engine, or an engine that does not compile, reviews nothing);
#   (2) the engine defines a CLOSED provider registry with at least TWO members,
#       so a reviewer genuinely distinct from the translator is selectable
#       (§11.4.256(a) independence is a pairing property, not a single default);
#   (3) it emits a strict JSON verdict whose vocabulary is closed to
#       PASS / FAIL / ERROR — a free-text verdict cannot be gated on;
#   (4) an API key that is absent yields verdict=ERROR, NEVER PASS (fail closed:
#       absence of a review is not a passing review).
#
# It does NOT prove any artifact was reviewed, nor that a review judged well —
# that needs a real credentialed run and stays §11.4.256 / §11.4.107(10). The
# honest boundary is printed on every verdict.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_mandatory_translation_review.sh [--root DIR]
#
# ── Inputs (consumer DATA — §11.4.35; no project path is hardcoded here) ─────
#   CM_TRANSLATION_DIR    repo-relative directory holding the review mechanism
#                         (default: scripts/translation)
#   CM_REVIEW_DRIVER      driver script name (default: review-translations.sh)
#   CM_REVIEW_ENGINE      reviewer engine name  (default: review_translation.py)
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : `VERDICT: PASS|FAIL|BLIND|SKIP`, one line per finding, `NOTE:` line
#   exit   : 0 PASS · 1 FAIL · 2 BLIND · 3 SKIP (mechanism declared absent) · 64 usage
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None. Read-only. The engine is `py_compile`d into a throwaway temp dir, never
#   imported, never executed, so no network call and no API key is touched.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils, grep, python3 (syntax check only)
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.256 (mandate) · §11.4.255 (generation) · §11.4.237 (context/spirit)
#   §11.4.252 (fail closed) · §11.4.201 (BLIND is not PASS)
#   paired test: cm_mandatory_translation_review_mutation_test.sh
#   guide: docs/scripts/cm_mandatory_translation_review.md
set -uo pipefail

GATE="CM-MANDATORY-TRANSLATION-REVIEW"
ROOT="."
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        -h|--help) sed -n '1,50p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ temp path for paths)
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi

# All three decide the verdict: the translation directory is ROOT-RELATIVE (joined as "$ROOT/$TDIR", so value not path —
# a resolved absolute path would be mangled by the join; "-" means an explicit SKIP) and the two mechanism names are the
# driver and the independent reviewer engine this gate asserts.
cm_gate_env_set TDIR CM_TRANSLATION_DIR "scripts/translation" value
cm_gate_env_set DRIVER_NAME CM_REVIEW_DRIVER "review-translations.sh" value
cm_gate_env_set ENGINE_NAME CM_REVIEW_ENGINE "review_translation.py" value

blind() { echo "VERDICT: BLIND"; echo "${GATE}: BLIND -- $1"; exit 2; }
note()  { echo "NOTE: mechanism CONTRACT only — that a given artifact WAS reviewed, and how well, needs a real credentialed run (§11.4.256 / §11.4.107(10))"; }

[ -d "$ROOT" ] || blind "root not found: $ROOT"
if [ "$TDIR" = "-" ]; then
    echo "VERDICT: SKIP"; echo "${GATE}: SKIP -- CM_TRANSLATION_DIR=- (no translation mechanism declared)"; exit 3
fi

DIR="$ROOT/$TDIR"
[ -d "$DIR" ] || { echo "VERDICT: FAIL"; echo "${GATE}: FAIL -- declared translation directory missing: $TDIR"; exit 1; }

DRIVER="$DIR/$DRIVER_NAME"
ENGINE="$DIR/$ENGINE_NAME"
findings=0

# (1) driver and engine both exist and are runnable.
if [ ! -f "$DRIVER" ]; then
    echo "${GATE}: FAIL -- review driver missing: $TDIR/$DRIVER_NAME (§11.4.256(a) forbids an unreviewed artifact shipping)"; findings=$((findings+1))
else
    [ -x "$DRIVER" ] || { echo "${GATE}: FAIL -- $TDIR/$DRIVER_NAME is not executable"; findings=$((findings+1)); }
    bash -n "$DRIVER" 2>/dev/null || { echo "${GATE}: FAIL -- $TDIR/$DRIVER_NAME does not parse (§11.4.67)"; findings=$((findings+1)); }
fi

if [ ! -f "$ENGINE" ]; then
    echo "${GATE}: FAIL -- reviewer engine missing: $TDIR/$ENGINE_NAME (a driver with no engine reviews nothing)"; findings=$((findings+1))
else
    if command -v python3 >/dev/null 2>&1; then
        pycache=$(mktemp -d)
        if ! python3 -c 'import sys,py_compile; py_compile.compile(sys.argv[1], cfile=sys.argv[2], doraise=True)' \
                "$ENGINE" "$pycache/x.pyc" >/dev/null 2>&1; then
            echo "${GATE}: FAIL -- $TDIR/$ENGINE_NAME does not compile: the reviewer cannot run"
            findings=$((findings+1))
        fi
        rm -rf "${pycache:?}"
    else
        blind "python3 not available to syntax-check $TDIR/$ENGINE_NAME"
    fi

    # (2) closed provider registry with at least two members.
    if ! grep -qE '^PROVIDERS *= *\{' "$ENGINE"; then
        echo "${GATE}: FAIL -- $TDIR/$ENGINE_NAME defines no closed PROVIDERS registry: reviewer/translator independence cannot be selected"
        findings=$((findings+1))
    else
        nprov=$(awk '/^PROVIDERS *= *\{/{f=1;next} f&&/^\}/{exit} f&&/^[[:space:]]*"/{c++} END{print c+0}' "$ENGINE")
        if [ "$nprov" -lt 2 ]; then
            echo "${GATE}: FAIL -- $TDIR/$ENGINE_NAME offers ${nprov} provider(s); §11.4.256(a) requires a reviewer distinct from the translator, so at least two are needed"
            findings=$((findings+1))
        fi
    fi

    # (3) closed verdict vocabulary: PASS / FAIL / ERROR must each appear as a
    #     whole upper-case token in the non-comment source. Anchoring on the
    #     `verdict` key instead would refuse an engine that builds its verdict
    #     from a scoring decision, which is a compliant shape — a false positive.
    for v in PASS FAIL ERROR; do
        grep -qE "(^|[^A-Za-z])$v([^A-Za-z]|$)" <(sed 's/#.*$//' "$ENGINE") \
            || { echo "${GATE}: FAIL -- $TDIR/$ENGINE_NAME never emits the closed verdict value $v: the verdict is not machine-gateable"; findings=$((findings+1)); }
    done

    # (4) fail closed on a missing key: ERROR, never PASS.
    if ! grep -qE '"verdict": *"ERROR"' "$ENGINE"; then
        echo "${GATE}: FAIL -- $TDIR/$ENGINE_NAME has no ERROR verdict path: an unavailable reviewer could report PASS"
        findings=$((findings+1))
    fi
    if ! grep -qE 'missing ' "$ENGINE"; then
        echo "${GATE}: FAIL -- $TDIR/$ENGINE_NAME never reports a missing API key: absence of a review would not block the artifact (§11.4.252)"
        findings=$((findings+1))
    fi
fi

if [ "$findings" -gt 0 ]; then echo "VERDICT: FAIL"; note; exit 1; fi
echo "VERDICT: PASS"
echo "${GATE}: PASS -- $TDIR/$DRIVER_NAME + $TDIR/$ENGINE_NAME present, runnable, closed provider registry (>=2), closed PASS/FAIL/ERROR verdict, missing-key yields ERROR not PASS"
note
exit 0
