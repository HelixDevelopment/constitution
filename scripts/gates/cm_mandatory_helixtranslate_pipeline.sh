#!/usr/bin/env bash
# cm_mandatory_helixtranslate_pipeline.sh — CM-MANDATORY-HELIXTRANSLATE-PIPELINE gate (§11.4.255).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.255 makes the canonical translation pipeline the ONLY producer of a
# translated string and names `scripts/translation/translate-pipeline.sh` as its
# landed location. For the pipeline to be that single source it must be a real,
# runnable script that (a) drives the HelixTranslate engine supplied by the
# consumer through HELIX_TRANSLATE_BIN rather than a machine-specific absolute
# path, (b) contains NO second engine — a foreign translation API inside the
# canonical pipeline re-opens exactly the "which engine produced this string"
# drift the anchor closes, and (c) FAILS LOUD on engine exhaustion instead of
# quietly emitting the source string, a partial result or an empty file.
#
# Every one of those three is mechanically checkable, so this gate checks them
# rather than restating the anchor. Nothing here is a claim that a translation is
# accurate — that stays §11.4.256/§11.4.237; this gate asserts the PIPELINE's
# shape, and says so below on every verdict.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_mandatory_helixtranslate_pipeline.sh [--root DIR]
#
# ── Inputs (consumer DATA — §11.4.35; no project path is hardcoded here) ─────
#   CM_TRANSLATION_DIR         repo-relative pipeline directory
#                              (default: scripts/translation)
#   CM_TRANSLATE_PIPELINE      pipeline script name inside that directory
#                              (default: translate-pipeline.sh)
#   CM_FOREIGN_ENGINE_RE       extended regex of engines that MUST NOT appear in
#                              the canonical pipeline (default below: the foreign
#                              translation APIs §11.4.255(b) forbids by name)
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : `VERDICT: PASS|FAIL|BLIND|SKIP` then one line per finding, then a
#            `NOTE:` line naming the honest boundary of this check
#   exit   : 0 PASS · 1 FAIL · 2 BLIND (an input the gate cannot read) ·
#            3 SKIP (a directory explicitly declared absent — never a PASS) · 64 usage
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None. Read-only (`bash -n`, `test -x`, `grep`). `bash -n` parses without
#   executing, so nothing in the pipeline runs.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils, grep
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.255 (mandate) · §11.4.256 (independent review) · §11.4.289 (no fakes)
#   §11.4.201 (honest verdicts, BLIND is not PASS) · §11.4.28(B) (engine supplied
#   by the consumer, not vendored into the gate)
#   paired test: cm_mandatory_helixtranslate_pipeline_mutation_test.sh
#   guide: docs/scripts/cm_mandatory_helixtranslate_pipeline.md
set -uo pipefail

GATE="CM-MANDATORY-HELIXTRANSLATE-PIPELINE"
ROOT="."
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        -h|--help) sed -n '1,48p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1 (+ temp path for paths)
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi

# All three decide the verdict: the translation directory is ROOT-RELATIVE (joined as "$ROOT/$TDIR", so value not path —
# a resolved absolute path would be mangled by the join; "-" means an explicit SKIP), the pipeline is a file NAME inside
# it, and the foreign-engine regex decides which engines count as foreign.
cm_gate_env_set TDIR CM_TRANSLATION_DIR "scripts/translation" value
cm_gate_env_set PIPE_NAME CM_TRANSLATE_PIPELINE "translate-pipeline.sh" value
cm_gate_env_set FOREIGN_RE CM_FOREIGN_ENGINE_RE 'translate\.google|googleapis\.com/translate|deepl\.com|api\.deepl|api\.openai\.com|api\.anthropic\.com' value

blind() { echo "VERDICT: BLIND"; echo "${GATE}: BLIND -- $1"; exit 2; }
note()  { echo "NOTE: pipeline SHAPE only — translation ACCURACY is §11.4.256/§11.4.237 territory, not asserted here"; }

[ -d "$ROOT" ] || blind "root not found: $ROOT"

# An explicitly disabled declaration is an honest SKIP, never a PASS.
if [ "$TDIR" = "-" ]; then
    echo "VERDICT: SKIP"; echo "${GATE}: SKIP -- CM_TRANSLATION_DIR=- (no translation pipeline declared)"; exit 3
fi

DIR="$ROOT/$TDIR"
if [ ! -d "$DIR" ]; then
    echo "VERDICT: FAIL"; echo "${GATE}: FAIL -- declared translation directory missing: $TDIR"; exit 1
fi

PIPE="$DIR/$PIPE_NAME"
findings=0

if [ ! -f "$PIPE" ]; then
    echo "VERDICT: FAIL"
    echo "${GATE}: FAIL -- canonical pipeline missing: $TDIR/$PIPE_NAME (§11.4.255 names it as THE producer)"
    exit 1
fi

if [ ! -x "$PIPE" ]; then
    echo "${GATE}: FAIL -- $TDIR/$PIPE_NAME is not executable: a pipeline no caller can run produces nothing"; findings=$((findings+1))
fi

if ! bash -n "$PIPE" 2>/dev/null; then
    echo "${GATE}: FAIL -- $TDIR/$PIPE_NAME does not parse (§11.4.67): $(bash -n "$PIPE" 2>&1 | head -1)"
    findings=$((findings+1))
fi

# (a) the engine is supplied by the consumer through HELIX_TRANSLATE_BIN — and
#     it must be ASSIGNED from it. A bare mention (an error message that names
#     the variable) does not make the engine consumer-supplied, so the check is
#     on an assignment, not on a string match.
if ! sed 's/#.*$//' "$PIPE" | grep -qE '^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*=.*HELIX_TRANSLATE_BIN'; then
    echo "${GATE}: FAIL -- $TDIR/$PIPE_NAME never assigns its engine from HELIX_TRANSLATE_BIN: the HelixTranslate engine would not be the producer"
    findings=$((findings+1))
fi

# (a2) no machine-specific absolute engine path may be baked in.
if sed 's/#.*$//' "$PIPE" | grep -nE '^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*=.*/(home|Users|root|opt|usr|srv|mnt)/' >/dev/null 2>&1; then
    echo "${GATE}: FAIL -- $TDIR/$PIPE_NAME bakes a machine-specific absolute engine path (must come from HELIX_TRANSLATE_BIN)"
    findings=$((findings+1))
fi

# (b) no second engine inside the canonical pipeline. Comments are stripped
#     FIRST: prose that NAMES a foreign engine ("deliberately not deepl.com") is
#     documentation of the discipline, not a second engine, and rejecting it
#     would be the §11.4.201(1) false-positive refusal this gate must not make.
foreign=$(sed 's/#.*$//' "$PIPE" | grep -nEi "$FOREIGN_RE" || true)
if [ -n "$foreign" ]; then
    echo "${GATE}: FAIL -- $TDIR/$PIPE_NAME references a foreign translation engine (§11.4.255(b) forbids any second engine):"
    printf '%s\n' "$foreign" | sed 's/^/    /'
    findings=$((findings+1))
fi

# (c) fail-loud: a non-zero exit path must exist for engine exhaustion. The
#     check is statement-shaped (`then exit 1`, `; exit 1;`, line-leading), not
#     line-leading only — a one-line `if … then exit 1; fi` guards just as hard
#     as a multi-line one, and refusing it would be a false positive.
if ! sed 's/#.*$//' "$PIPE" | grep -qE '(^|[;&|({[:space:]])(exit|return)[[:space:]]+[1-9]'; then
    echo "${GATE}: FAIL -- $TDIR/$PIPE_NAME has no non-zero exit path: exhaustion would degrade silently instead of failing loud (§11.4.255(c))"
    findings=$((findings+1))
fi

# (c2) the ENGINE INVOCATION ITSELF must be guarded. A non-zero exit somewhere in
#      the file (a usage branch, say) does not make exhaustion loud: if the engine
#      call's status is discarded, a failed translation is written out as if it
#      had succeeded. Accept any of the three decidable guards — `set -e` in
#      effect, a `if ! …ENGINE` test, or a `|| … exit N` on the invocation.
if ! sed 's/#.*$//' "$PIPE" | grep -qE '(^|[;&|[:space:]])set[[:space:]]+-[a-zA-Z]*e|if[[:space:]]+![^;]*ENGINE|\|\|[^;&]*exit[[:space:]]+[1-9]'; then
    echo "${GATE}: FAIL -- $TDIR/$PIPE_NAME invokes the engine without a failure guard: a failed translation would be written as if it succeeded (§11.4.255(c))"
    findings=$((findings+1))
fi

if [ "$findings" -gt 0 ]; then echo "VERDICT: FAIL"; note; exit 1; fi
echo "VERDICT: PASS"
echo "${GATE}: PASS -- $TDIR/$PIPE_NAME present, executable, parse-clean, engine via HELIX_TRANSLATE_BIN, no foreign engine, non-zero fail path present"
note
exit 0
