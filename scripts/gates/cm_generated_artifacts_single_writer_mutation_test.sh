#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_generated_artifacts_single_writer_mutation_test.sh — §1.1 paired-mutation meta-test for
# CM-GENERATED-ARTIFACTS-SINGLE-WRITER.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Prove the gate CAN fail, in both directions, on real throwaway git repositories (the inspected
# tree is never touched):
#
#   PART 1 — the fixture matrix. Each fixture is a real repository with real commits; the REAL gate
#            is run against it and its verdict must be the expected one.
#     PASS-expected : CLEAN            caused twin + caused derivative in one commit
#                     MARKED           uncaused change carrying `Regenerate: <path> — <reason>`
#     FAIL-expected : TWIN-UNCAUSED    the twin moves, its .md does not   (the measured churn class)
#                     DERIV-UNCAUSED   a declared derivative moves, no source does
#                     BARE-MARKER      `Regenerate:` present with NO reason (an unaudited escape)
#                     NO-SOURCES       every change is uncaused because no cause is declared
#     BLIND-expected: NO-TWINS-ROW     twins tracked, exporter set undeclared (refuse, never guess)
#                     STALE            a declared artefact that is not tracked
#                     EMPTY-SOURCES    a declared artefact whose cause set is empty
#     SKIP-expected : NOTHING          no twin and no declared derivative
#
#   PART 2 — the classifier mutants. The classifier is copied to a scratch dir, ONE defect is
#            injected per mutant, and the gate is pointed at that copy through
#            HELIX_GENERATED_ARTIFACT_CLASSIFIER (honoured only under HELIX_TEST_MODE=1 with a path
#            under the temp root, §11.4.201(6)-(8)). A mutant MUST change at least one fixture
#            verdict — i.e. be KILLED. A surviving mutant means the gate cannot see that defect
#            class, which is §11.4.115(F) unvalidated instrumentation.
#
# ── Why the mutants are the load-bearing half ───────────────────────────────
#   Part 1 alone would pass on a classifier that happens to be right today. Part 2 asks the
#   question §1.1 actually asks: is each decision point load-bearing? Six of the classifier's
#   decisions are separately disabled (cause detection, twin detection, marker-reason requirement,
#   empty-source refusal, twins-row refusal, stale-declaration refusal); every one must be visible
#   in a verdict.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_generated_artifacts_single_writer_mutation_test.sh
#   Exit: 0 proof holds · 1 a fixture misclassified or a mutant survived · 2 environment error.
# Side-effects: one temp dir under $TMPDIR (trap-cleaned); the caller's git configuration is NOT
# read (identity and dates are set explicitly so the needle commits are reproducible).
# Dependencies: bash, git, python3. Classification: universal (§11.4.17).
set -uo pipefail

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY \
             GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE \
             GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH \
             GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done
unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first

export HELIX_TEST_MODE=1   # the mutant runs point the gate at a scratch classifier (§11.4.201(6)-(8))

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd -P)"
GATE="$HERE/cm_generated_artifacts_single_writer.sh"
CLASSIFIER="$HERE/lib/generated_artifact_causality.py"
[ -r "$GATE" ] || { echo "META: gate missing: $GATE" >&2; exit 2; }
[ -r "$CLASSIFIER" ] || { echo "META: classifier missing: $CLASSIFIER" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "META: python3 not found" >&2; exit 2; }

TMP="$(mktemp -d)" || { echo "META: cannot create a sandbox" >&2; exit 2; }
# shellcheck disable=SC2064
trap "rm -rf -- $(printf '%q' "$TMP")" EXIT

export GIT_AUTHOR_NAME=meta GIT_AUTHOR_EMAIL=meta@invalid
export GIT_COMMITTER_NAME=meta GIT_COMMITTER_EMAIL=meta@invalid
export GIT_AUTHOR_DATE="2026-01-01T00:00:00+0000" GIT_COMMITTER_DATE="2026-01-01T00:00:00+0000"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null

bad=0
note() { printf 'META: %s\n' "$*" >&2; }

# ── Fixture builders ─────────────────────────────────────────────────────────────────────────────
TWIN_SRC='twins	bash scripts/testing/export_docs_formats.sh	scripts/testing/export_docs_formats.sh	export twins'
DERIV_SRC='data.tsv	tool --write	src/	declared derivative'

seed_twin() { # dir
    local d="$1"
    mkdir -p "$d/scripts/testing"
    git -C "$d" init -q
    printf 'export nothing\n' >"$d/scripts/testing/export_docs_formats.sh"
    printf '# doc\n' >"$d/doc.md"
    printf '<html>v1</html>\n' >"$d/doc.html"
    printf '%s\n' "$TWIN_SRC" >"$d/config.tsv"
    git -C "$d" add -A >/dev/null && git -C "$d" commit -q -m "seed: doc + twin, caused"
}

seed_deriv() { # dir
    local d="$1"
    mkdir -p "$d/src"
    git -C "$d" init -q
    printf 'a\n' >"$d/src/a.txt"
    printf 'derived v1\n' >"$d/data.tsv"
    printf '%s\n' "$DERIV_SRC" >"$d/config.tsv"
    git -C "$d" add -A >/dev/null && git -C "$d" commit -q -m "seed: source + derivative, caused"
}

# ── The fixture matrix: path<TAB>expected-verdict ────────────────────────────────────────────────
FIXTURES="$TMP/fixtures"
mkdir -p "$FIXTURES"

build_fixtures() {
    local f="$FIXTURES"

    # CLEAN — a source change and its derivative change together (PASS, the golden-FALSE case).
    seed_deriv "$f/CLEAN"
    printf 'b\n' >"$f/CLEAN/src/a.txt"; printf 'derived v2\n' >"$f/CLEAN/data.tsv"
    git -C "$f/CLEAN" commit -q -am "source moved; derivative regenerated with it"

    # MARKED — an uncaused change that carries a reasoned regeneration line (PASS, audited escape).
    seed_deriv "$f/MARKED"
    printf 'derived v2\n' >"$f/MARKED/data.tsv"
    git -C "$f/MARKED" commit -q -am "re-accept the pin
Regenerate: data.tsv — reviewer re-accepted the excluded set by name"

    # TWIN-UNCAUSED — the twin moves and its .md does not (FAIL: the measured churn class).
    seed_twin "$f/TWIN-UNCAUSED"
    printf '<html>v2</html>\n' >"$f/TWIN-UNCAUSED/doc.html"
    git -C "$f/TWIN-UNCAUSED" commit -q -am "re-export twins"

    # DERIV-UNCAUSED — a declared derivative moves and no declared source does (FAIL).
    seed_deriv "$f/DERIV-UNCAUSED"
    printf 'derived v2\n' >"$f/DERIV-UNCAUSED/data.tsv"
    git -C "$f/DERIV-UNCAUSED" commit -q -am "refresh the ledger"

    # BARE-MARKER — `Regenerate:` with no reason buys nothing (FAIL: an unaudited escape).
    seed_deriv "$f/BARE-MARKER"
    printf 'derived v2\n' >"$f/BARE-MARKER/data.tsv"
    git -C "$f/BARE-MARKER" commit -q -am "refresh the ledger
Regenerate: data.tsv"

    # NO-SOURCES — the registry declares the artefact with a source that never changes (FAIL).
    seed_deriv "$f/NO-SOURCES"
    printf 'data.tsv\ttool --write\tsrc/elsewhere/\tdeclared derivative with an inert source\n' \
        >"$f/NO-SOURCES/config.tsv"
    printf 'derived v2\n' >"$f/NO-SOURCES/data.tsv"
    git -C "$f/NO-SOURCES" commit -q -am "refresh the ledger"

    # NO-TWINS-ROW — twins tracked, exporter set undeclared (BLIND: refuse, never guess a cause set).
    seed_twin "$f/NO-TWINS-ROW"
    printf '# no rows at all\n' >"$f/NO-TWINS-ROW/config.tsv"
    git -C "$f/NO-TWINS-ROW" commit -q -am "drop the registry rows"

    # STALE — a declared artefact that is not tracked (BLIND: a declaration naming nothing).
    seed_deriv "$f/STALE"
    printf 'data.tsv\ttool --write\tsrc/\tdeclared derivative\ngone.tsv\ttool --write\tsrc/\tuntracked\n' \
        >"$f/STALE/config.tsv"
    printf 'b\n' >"$f/STALE/src/a.txt"; printf 'derived v2\n' >"$f/STALE/data.tsv"
    git -C "$f/STALE" commit -q -am "source moved; derivative regenerated with it"

    # EMPTY-SOURCES — a declared artefact whose cause set is empty (BLIND: nothing could ever cause it).
    seed_deriv "$f/EMPTY-SOURCES"
    printf 'data.tsv\ttool --write\t\thas no source\n' >"$f/EMPTY-SOURCES/config.tsv"
    printf 'b\n' >"$f/EMPTY-SOURCES/src/a.txt"; printf 'derived v2\n' >"$f/EMPTY-SOURCES/data.tsv"
    git -C "$f/EMPTY-SOURCES" commit -q -am "source moved; derivative regenerated with it"

    # NOTHING — no twin, no declared derivative (SKIP, §11.4.96 latent binding; never a silent PASS).
    mkdir -p "$f/NOTHING/src"; git -C "$f/NOTHING" init -q
    printf '# no derivative is declared in this repository\n' >"$f/NOTHING/config.tsv"
    printf 'a\n' >"$f/NOTHING/src/a.txt"; git -C "$f/NOTHING" add -A >/dev/null
    git -C "$f/NOTHING" commit -q -m "seed"
    printf 'b\n' >"$f/NOTHING/src/a.txt"; git -C "$f/NOTHING" commit -q -am "source moved"
}

# run_matrix <classifier|""> — prints one "<fixture>=<verdict>" token per fixture, on one line.
run_matrix() {
    local clf="$1" dir got line="" name
    for dir in "$FIXTURES"/*; do
        name="$(basename "$dir")"
        if [ -n "$clf" ]; then
            HELIX_GENERATED_ARTIFACT_CLASSIFIER="$clf" \
                bash "$GATE" --root "$dir" --config "$dir/config.tsv" --quiet >/dev/null 2>&1
            got=$?
        else
            bash "$GATE" --root "$dir" --config "$dir/config.tsv" --quiet >/dev/null 2>&1
            got=$?
        fi
        line="$line $name=$got"
    done
    printf '%s\n' "${line# }"
}

build_fixtures

EXPECTED="BARE-MARKER=1 CLEAN=0 DERIV-UNCAUSED=1 EMPTY-SOURCES=2 MARKED=0 NO-SOURCES=1 NO-TWINS-ROW=2 NOTHING=3 STALE=2 TWIN-UNCAUSED=1"

# ── PART 1: the real gate against the fixture matrix ─────────────────────────────────────────────
BASELINE="$(run_matrix "")"
note "PART1 baseline: $BASELINE"
# shellcheck disable=SC2086  # intentional: split the one-line matrix into tokens to sort them
expect_sorted="$(printf '%s\n' $EXPECTED | sort | tr '\n' ' ')"
# shellcheck disable=SC2086  # intentional: same split for the observed matrix
actual_sorted="$(printf '%s\n' $BASELINE | sort | tr '\n' ' ')"
if [ "$expect_sorted" = "$actual_sorted" ]; then
    note "PART1 ok: every fixture got its expected verdict"
else
    note "PART1 FAIL: fixture verdicts differ from the expectation"
    note "  expected: $expect_sorted"
    note "  actual  : $actual_sorted"
    bad=1
fi

# ── PART 2: classifier mutants, each MUST change at least one fixture verdict ────────────────────
mutants="$TMP/mutants"
mkdir -p "$mutants"

# mutate <name> <python-literal-old> <python-literal-new> — writes mutants/<name>.py, or reports that
# the mutation could not be applied (a mutation that does not apply proves nothing, §11.4.201(6)).
mutate() {
    local name="$1" old="$2" new="$3" out="$mutants/$1.py"
    OLD="$old" NEW="$new" python3 -I - "$CLASSIFIER" "$out" <<'PY' || return 1
import os, sys
src = open(sys.argv[1], encoding="utf-8").read()
old, new = os.environ["OLD"], os.environ["NEW"]
if src.count(old) != 1:
    sys.stderr.write("mutation anchor occurs %d times, need exactly 1\n" % src.count(old))
    sys.exit(1)
open(sys.argv[2], "w", encoding="utf-8").write(src.replace(old, new))
PY
    printf '%s\n' "$out"
}

declare -a MUT_NAMES=() MUT_FILES=()
killed=0
survived=0

add_mutant() { # name old new
    local name="$1" file
    if ! file="$(mutate "$1" "$2" "$3")"; then
        note "MUTANT $name NOT APPLIED — the mutation anchor moved; the paired proof is void"
        bad=1
        return
    fi
    MUT_NAMES+=("$name"); MUT_FILES+=("$file")
}

# M1 — accept every derivative change as caused (the cause test is removed).
add_mutant M1-CAUSE-ALWAYS-TRUE \
    '            if any(source_hits(path, sources) for path in changed):' \
    '            if True:'
# M2 — never treat an export twin as a suspect (the structural twin class is removed).
add_mutant M2-NO-TWIN-CLASS \
    '            if artefact in twins:' \
    '            if False:'
# M3 — a marker without a reason is accepted (the audited escape becomes unaudited).
add_mutant M3-BARE-MARKER-ACCEPTED \
    '        if not reason:
            # A marker without a reason is an unaudited escape; it buys nothing and is reported.
            marked.setdefault(path, None)
            continue' \
    '        if not reason:
            marked.setdefault(path, "no reason given")
            continue'
# M4 — the empty-cause-set refusal is dropped (an artefact nothing could ever cause).
add_mutant M4-NO-EMPTY-SOURCE-REFUSAL \
    '        if not src:
            raise Blind(' \
    '        if False:
            raise Blind('
# M5 — the undeclared-exporter refusal is dropped (a legitimate exporter change would be misreported).
add_mutant M5-NO-TWINS-ROW-REFUSAL \
    '    if twins and twin_sources is None:
        raise Blind(' \
    '    if False:
        raise Blind('
# M6 — the stale-declaration refusal is dropped (a declaration naming nothing reported clean).
add_mutant M6-NO-STALE-REFUSAL \
    '    if stale:
        raise Blind(' \
    '    if False:
        raise Blind('
# M7 — the directory-source form is dropped, so `src/` stops matching `src/a.txt` (a caused change is
#      misreported as uncaused: the opposite polarity, and a §11.4.201(1) false refusal).
add_mutant M7-DIR-SOURCE-IGNORED \
    '        if src.endswith("/"):' \
    '        if False:'

for i in "${!MUT_NAMES[@]}"; do
    name="${MUT_NAMES[$i]}"; file="${MUT_FILES[$i]}"
    python3 -I -c "import ast,sys; ast.parse(open(sys.argv[1],encoding='utf-8').read())" "$file" 2>/dev/null \
        || { note "MUTANT $name is not parseable — not a valid mutant"; bad=1; continue; }
    matrix="$(run_matrix "$file")"
    if [ "$matrix" = "$BASELINE" ]; then
        note "MUTANT $name SURVIVED — every fixture verdict is unchanged: the gate cannot see this defect"
        survived=$((survived + 1))
        bad=1
    else
        note "MUTANT $name killed — verdicts changed"
        killed=$((killed + 1))
    fi
done

# the fixture count is COUNTED, never typed: a hand-written total is the same class of claim this
# whole change exists to stop (measured 2026-12-08: the first draft printed "fixtures=9" for 10 dirs)
nfix="$(find "$FIXTURES" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')"
echo "META: fixtures=$nfix mutants=$((killed + survived)) mutants_killed=$killed mutants_survived=$survived"
if [ "$bad" -eq 0 ]; then
    echo "META: PASS — every fixture classified as expected and every mutant killed"
    exit 0
fi
echo "META: FAIL — see the META lines above" >&2
exit 1
