#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_generated_artifacts_single_writer.sh — CM-GENERATED-ARTIFACTS-SINGLE-WRITER
# (efficiency audit v77 acceptance condition 3: "no generated artefact is committed outside the
# sync wrapper"; the DECIDABLE form of it, §11.4.6 / §11.4.50 / §11.4.227).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Six of the eight most-churned committed files in this repository are BUILD DERIVATIVES: the same
# build output born, changed and re-committed 9-14 separate times in 20 hours
# (docs/findings/efficiency_audit_v77.md §2). A derivative cannot be forbidden to change — it is
# regenerated whenever its source does, and refusing that would refuse correctness. What CAN be
# required, and what the audit's "committed per-agent instead of per-sync" root cause actually
# reduces to, is that a derivative changes ONLY WITH ITS CAUSE.
#
# THE RULE THIS GATE ENFORCES (one sentence, one verdict):
#   In every judged commit, a declared derivative (or an export twin `<X>.html` / `<X>.pdf` of a
#   tracked `<X>.md`) that CHANGED must have at least one of its DECLARED SOURCES also changed in
#   that same commit, or the commit must carry `Regenerate: <path> — <reason>`.
#   Anything else is an UNCAUSED derivative change and FAILs.
#
# WHY THIS FORM AND NOT THE AUDIT'S "MORE THAN N COMMITS IN A WINDOW" (§11.4.6, §11.4.50)
#   * "More than N in a window" has TWO invented parameters. Any N is arbitrary — the audit's own
#     numbers (9, 10, 13, 14) do not separate churn from a legitimate busy week. And a wall-clock
#     window makes the verdict depend on WHEN the gate ran: the same commit is clean on Monday and
#     dirty on Wednesday. A verdict that is not a function of the recorded history alone violates
#     §11.4.50's determinism (N iterations, identical inputs, identical verdict).
#   * The cause rule has ZERO invented parameters and is a pure function of the git object graph.
#     Frequency is a CONSEQUENCE of it, not a second rule: a derivative re-committed 14 times a day
#     means a SOURCE changed 14 times a day, so the way to reduce the derivative's churn is to batch
#     the source changes — which is the correct lever and the one the audit's table actually shows.
#     The gate still PRINTS the per-artefact churn count under --report, so the audit's metric
#     remains available as a measurement without being turned into an arbitrary gate.
#
# ── Why it cannot false-positive ─────────────────────────────────────────────
#   A derivative's bytes are a function of its declared sources (and nothing else that can change
#   without appearing in one of them). So a change with no source change has no possible cause. The
#   two directions are both covered:
#   * CAUSED  — source changed in the same commit -> PASS (this is what a correct sync does).
#   * MARKED  — an out-of-tree cause (a device that came back, a reviewer re-accepting a pin) ->
#               `Regenerate: <path> — <reason>` in the commit message -> PASS, COUNTED and PRINTED,
#               so the escape can never be silent and a marker with no reason is refused.
#   * NEITHER -> FAIL, naming the artefact, its declared sources, its sanctioned writer and the fix.
#   Measured on THIS tree when the gate was written: 28 export twins exist, and 9 of the last 12
#   commits that touched AGENTS.html did NOT touch AGENTS.md — the twin lagging its own source by two
#   days (2a9eb47e: "Twins last generated at 8c65c8c5; the governance sources were committed AFTER
#   that"). Under this gate that lag FAILs at the commit that shipped it, which is the fix.
#
# ── Scope ────────────────────────────────────────────────────────────────────
#   Judged: DECLARED derivatives from config/generated_artifacts.tsv plus the STRUCTURAL export-twin
#   class discovered from the tree (a new twin is covered the day it lands; no hand list to drift).
#   NOT judged, and deliberately not declared (measured 2026-12-08): config/constitution_rules_sweep.tsv
#   and scripts/gates/gate_mutation_class_coverage.tsv have NO writer in this tree and are
#   hand-reviewed DATA whose commits are row ADDITIONS (+25 -0, +14 -0 ...) — declaring them would
#   demand a regeneration marker for a hand review that legitimately happened. README.md is a HYBRID
#   (prose + two generated sections), so the same rule would fire on every prose edit; its generated
#   sections are covered by CM-README-BADGES-MATCH-COMPUTED and CM-README-DOC-LINK-FRESHNESS, which
#   demand EQUALITY with regeneration instead of causality. See the registry header for the reasoning.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_generated_artifacts_single_writer.sh [--root <dir>] [--range <A..B>] [--config <file>]
#                                          [--report] [--quiet]
#   --root     the repository to judge (default: the constitution directory holding this script).
#   --range    the commits to judge: `A..B` (A exclusive), a single rev (that commit only), or
#              omitted (= HEAD only: judge the commit that is about to become the delivered tip).
#              For an audit over history pass e.g. `--range v1.0.0..HEAD --report`.
#   --config   the derivative->source registry (default <root>/config/generated_artifacts.tsv).
#   --report   also print the churn metric (distinct judged commits per derivative).
#   -h|--help  this text.
#
# ── Verdict ──────────────────────────────────────────────────────────────────
#   0 PASS   every judged derivative change was caused in its own commit (or Marked), and the
#            control needle certified the classifier on all four fixture classes first.
#   1 FAIL   at least one UNCAUSED derivative change (each printed with its expected causes).
#   2 BLIND  the instrument cannot be trusted: the classifier's own control needle did not reproduce
#            the four expected verdicts, the registry is missing/malformed/declares an untracked
#            artefact, export twins exist but no `twins` row is declared, or the range does not
#            resolve. A zero finding from a blind instrument is never PASS (§11.4.201(6)).
#   3 SKIP   nothing inspected: the tree has neither an export twin nor a declared derivative
#            (§11.4.96 latent binding) — never a silent PASS.
#   64       usage error.
#
# ── Control needle (§11.4.273(f): every member of the FAIL set, on real repos) ──
#   Before the tree is judged, the SAME classifier is run over two throwaway git repositories it
#   did not read the verdict from:
#     NC1 uncaused export-twin change        -> MUST report UNCAUSED       (the twin class)
#     NC2 uncaused declared-derivative change-> MUST report UNCAUSED       (the registry class)
#     NC3 caused change (source + derivative)-> MUST be clean              (golden-FALSE, §11.4.201(1))
#     NC4 uncaused change + `Regenerate:` line -> MUST be clean and MARKED  (the audited escape)
#   A classifier that misses any member ends the gate BLIND, never PASS.
#
# ── Side-effects / dependencies ─────────────────────────────────────────────
#   Read-only on the inspected repository; a trap-cleaned temp dir for the needles. Needs bash, git,
#   python3. The caller's repository-locating git variables are cleared first (an ambient GIT_DIR
#   would otherwise aim both the needles and the judgement at the wrong repository). Classification:
#   universal (§11.4.17) — the registry path and its rows are consumer DATA (§11.4.35).
#   Cross-references: config/generated_artifacts.tsv,
#   scripts/gates/lib/generated_artifact_causality.py,
#   scripts/gates/cm_generated_artifacts_single_writer_mutation_test.sh,
#   docs/scripts/cm_generated_artifacts_single_writer.md, docs/findings/efficiency_audit_v77.md.
set -uo pipefail

GATE="CM-GENERATED-ARTIFACTS-SINGLE-WRITER"

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY \
             GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE \
             GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH \
             GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done
unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
CONST="$(cd -- "$HERE/../.." && pwd -P)"

# verdict-affecting ambient overrides are guarded (§11.4.201(6)-(8)): honoured only under
# HELIX_TEST_MODE=1 (and, for a path, only under the temp root).
_ge_lib="$HERE/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then
    . "$_ge_lib"
else
    cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }
fi
cm_gate_env_set CLASSIFIER HELIX_GENERATED_ARTIFACT_CLASSIFIER \
    "$HERE/lib/generated_artifact_causality.py" path --trusted "$HERE/lib/generated_artifact_causality.py"

usage() { sed -n '2,120p' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; }
die() { local c="$1"; shift; printf '%s: %s\n' "$GATE" "$*" >&2; exit "$c"; }

ROOT=""
RANGE_SPEC=""
CONFIG=""
REPORT=0
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || die 64 "--root needs a value"; ROOT="$2"; shift 2 ;;
        --range) [ $# -ge 2 ] || die 64 "--range needs a value"; RANGE_SPEC="$2"; shift 2 ;;
        --config) [ $# -ge 2 ] || die 64 "--config needs a value"; CONFIG="$2"; shift 2 ;;
        --report) REPORT=1; shift ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die 64 "unknown argument '$1' (try --help)" ;;
    esac
done
[ -n "$ROOT" ] || ROOT="$CONST"
[ -d "$ROOT" ] || die 2 "root not found: $ROOT"
ROOT="$(cd -- "$ROOT" && pwd -P)"
[ -n "$CONFIG" ] || CONFIG="$ROOT/config/generated_artifacts.tsv"

command -v python3 >/dev/null 2>&1 || die 2 "BLIND (exit 2) — python3 not found: the classifier cannot run"
[ -r "$CLASSIFIER" ] || die 2 "BLIND (exit 2) — classifier missing: $CLASSIFIER"

classify() { # <root> <config> <range-spec> [extra args...] -> classifier exit code; output on stdout
    python3 -I "$CLASSIFIER" --root "$1" --config "$2" --range "$3" "${@:4}"
}

# ── Control needle: the SAME classifier, on real throwaway repositories ───────────────────────────
needle() {
    local tmp rc1 rc2 rc3 rc4 out1 out2 out3 out4
    tmp="$(mktemp -d)" || die 2 "BLIND (exit 2) — cannot create a needle sandbox"
    # shellcheck disable=SC2064
    trap "rm -rf -- $(printf '%q' "${tmp:?}")" EXIT

    export GIT_AUTHOR_NAME=needle GIT_AUTHOR_EMAIL=needle@invalid
    export GIT_COMMITTER_NAME=needle GIT_COMMITTER_EMAIL=needle@invalid
    export GIT_AUTHOR_DATE="2026-01-01T00:00:00+0000" GIT_COMMITTER_DATE="2026-01-01T00:00:00+0000"

    _mk_twin_repo() { # dir -> a repo with one caused twin commit then the given second commit
        local d="$1"
        mkdir -p "$d" "$d/scripts/testing"
        git -C "$d" init -q
        printf 'export nothing\n' >"$d/scripts/testing/export_docs_formats.sh"
        printf '# doc\n' >"$d/doc.md"
        printf '<html>v1</html>\n' >"$d/doc.html"
        printf 'twins\tbash scripts/testing/export_docs_formats.sh\tscripts/testing/export_docs_formats.sh\ttwins\n' \
            >"$d/config.tsv"
        git -C "$d" add -A && git -C "$d" commit -q -m "seed doc + twin (caused)"
    }
    _mk_deriv_repo() { # dir — a repo whose registry declares data/derived.tsv <- src/
        local d="$1"
        mkdir -p "$d/src"
        git -C "$d" init -q
        printf 'a\n' >"$d/src/a.txt"
        printf 'derived v1\n' >"$d/data.tsv"
        printf 'data.tsv\ttool --write\tsrc/\tdeclared derivative\n' >"$d/config.tsv"
        git -C "$d" add -A && git -C "$d" commit -q -m "seed source + derivative (caused)"
    }

    # NC1: an export twin changes and its .md does not -> MUST be UNCAUSED.
    _mk_twin_repo "$tmp/nc1"
    printf '<html>v2</html>\n' >"$tmp/nc1/doc.html"
    git -C "$tmp/nc1" commit -q -am "regenerate twins" || true
    out1="$(classify "$tmp/nc1" "$tmp/nc1/config.tsv" "" 2>&1)"; rc1=$?

    # NC2: a declared derivative changes and its declared sources do not -> MUST be UNCAUSED.
    _mk_deriv_repo "$tmp/nc2"
    printf 'derived v2\n' >"$tmp/nc2/data.tsv"
    git -C "$tmp/nc2" commit -q -am "refresh the ledger" || true
    out2="$(classify "$tmp/nc2" "$tmp/nc2/config.tsv" "" 2>&1)"; rc2=$?

    # NC3 (golden-FALSE, §11.4.201(1)): source AND derivative change together -> MUST be clean.
    _mk_deriv_repo "$tmp/nc3"
    printf 'b\n' >"$tmp/nc3/src/a.txt"
    printf 'derived v2\n' >"$tmp/nc3/data.tsv"
    git -C "$tmp/nc3" commit -q -am "source moved, derivative regenerated with it" || true
    out3="$(classify "$tmp/nc3" "$tmp/nc3/config.tsv" "" 2>&1)"; rc3=$?

    # NC4: an uncaused change carrying `Regenerate: <path> — <reason>` -> MUST be clean and MARKED.
    _mk_deriv_repo "$tmp/nc4"
    printf 'derived v2\n' >"$tmp/nc4/data.tsv"
    git -C "$tmp/nc4" commit -q -am "re-accept the pin
Regenerate: data.tsv — reviewer re-accepted the excluded set by name" || true
    out4="$(classify "$tmp/nc4" "$tmp/nc4/config.tsv" "" 2>&1)"; rc4=$?

    local bad=""
    [ "$rc1" = 1 ] || bad="$bad NC1(expected FAIL got rc=$rc1)"
    [ "$rc2" = 1 ] || bad="$bad NC2(expected FAIL got rc=$rc2)"
    [ "$rc3" = 0 ] || bad="$bad NC3(expected PASS got rc=$rc3)"
    [ "$rc4" = 0 ] || bad="$bad NC4(expected PASS got rc=$rc4)"
    case "$out4" in *"MARKED"*) ;; *) bad="$bad NC4(no MARKED line)";; esac
    if [ -n "$bad" ]; then
        printf '%s: BLIND (exit 2) — the classifier failed its own control needle:%s\n' "$GATE" "$bad" >&2
        printf '  NC1 %s\n  NC2 %s\n  NC3 %s\n  NC4 %s\n' \
            "$(printf '%s' "$out1" | tail -1)" "$(printf '%s' "$out2" | tail -1)" \
            "$(printf '%s' "$out3" | tail -1)" "$(printf '%s' "$out4" | tail -1)" >&2
        exit 2
    fi
    [ "$QUIET" -eq 1 ] || printf '%s: NEEDLE NC1=detected NC2=detected NC3=clean NC4=clean+marked\n' "$GATE" >&2
    rm -rf -- "${tmp:?}"
    trap - EXIT
}

needle

# ── Judge ────────────────────────────────────────────────────────────────────────────────────────
extra=()
[ "$REPORT" -eq 1 ] && extra+=(--report)
[ "$QUIET" -eq 1 ] && extra+=(--quiet)

out="$(classify "$ROOT" "$CONFIG" "$RANGE_SPEC" "${extra[@]+"${extra[@]}"}" 2>&1)"
rc=$?
printf '%s\n' "$out"

case "$rc" in
    0) printf '✅ %s: PASS (root=%s range=%s)\n' "$GATE" "$ROOT" "${RANGE_SPEC:-HEAD}" ; exit 0 ;;
    1) printf '❌ %s: FAIL — a generated artefact changed in a commit that did not change any of its declared sources. Regenerate it in the SAME commit as its source, or record `Regenerate: <path> — <reason>` (see the FAIL lines; guide: docs/scripts/cm_generated_artifacts_single_writer.md)\n' "$GATE" >&2 ; exit 1 ;;
    2) printf '⚠ %s: BLIND (exit 2) — the derivative causality could not be certified (see BLIND lines); this is not a PASS\n' "$GATE" ; exit 2 ;;
    3) printf '⚠ %s: SKIP (exit 3) — nothing to judge in this tree (no export twin, no declared derivative)\n' "$GATE" ; exit 3 ;;
    *) printf '⚠ %s: BLIND (exit 2) — classifier returned unexpected rc=%s\n' "$GATE" "$rc" ; exit 2 ;;
esac
