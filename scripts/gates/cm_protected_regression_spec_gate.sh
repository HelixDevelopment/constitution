#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_protected_regression_spec_gate.sh — CM-PROTECTED-REGRESSION-SPEC-GATE gate
# (§11.4.248(B)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.248(B): a regression test that codifies a known-broken defect's fix MAY
# be tagged `[PROTECTED-SPEC: <ID>]` (target-language comment equivalent),
# naming the workable item it guards, "marking test as load-bearing regression
# guard whose modification requires elevated review". The discipline only works
# if the tag is (i) resolvable, (ii) applied DELIBERATELY (never blanket — "that
# voids the discipline"), and (iii) actually backed by a required reviewer:
# "consuming project's CODEOWNERS declares modifications to [PROTECTED-SPEC]-
# tagged tests OR regression/**/* path scope require designated required-reviewer
# approval BEFORE merge".
#
# This gate asserts that CONDITION:
#   (i)   every tag's id is well-formed (`<KEY>-NNN`) and RESOLVES to a tracked
#         item recorded in the project's tracker documents;
#   (ii)  the tag is not blanket — tagged test files may not exceed the declared
#         fraction of all test files;
#   (iii) a required-reviewer rule (CODEOWNERS, owner-bearing) COVERS every
#         tagged test path and the declared regression path scope.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_protected_regression_spec_gate.sh [--root DIR]
#
# ── Inputs (the seven names are TEST SEAMS — §11.4.201(6)-(8)) ───────────────
#   Each of the seven steers the verdict: it selects the files scanned, the tag
#   vocabulary, the documents an id must resolve in, the CODEOWNERS candidates,
#   the exclude list that prunes offenders, or the blanket-tagging threshold. All
#   are honoured ONLY under HELIX_TEST_MODE=1 via scripts/lib/gate_env_override.sh;
#   with the switch off the defaults below are used and an ambient value is
#   ignored with a stderr note (a stray FAIL->PASS override is what §11.4.201(6)
#   forbids).
#   CM_TEST_FILE_RE            extended regex selecting TEST files to scan
#                              (default: (^|/)(tests?|__tests__)/|(_test\.|
#                              \.test\.|\.spec\.|^test_))
#   CM_ITEM_ID_RE              extended regex a tag id must match
#                              (default: ^[A-Z][A-Z0-9]+-[0-9]{3,}$)
#   CM_ITEM_SOURCES            colon-separated tracker documents an id must
#                              resolve in (default: docs/Issues.md:docs/Fixed.md:
#                              docs/Issues_Summary.md:docs/Fixed_Summary.md)
#   CM_REGRESSION_DIR          repo-relative regression path scope
#                              (default: regression)
#   CM_CODEOWNERS_FILE         colon-separated candidate CODEOWNERS paths, first
#                              existing wins (default: .github/CODEOWNERS:
#                              CODEOWNERS:docs/CODEOWNERS:.gitlab/CODEOWNERS)
#   CM_PROTECTED_MAX_RATIO     max tagged/all test-file fraction, as a decimal
#                              (default: 0.5)
#   CM_PROTECTED_SCAN_EXCLUDE_RE  extended regex of FIXTURE-CARRIER paths that
#                              are not real regression guards and are excluded
#                              from BOTH the tag scan and the ratio denominator
#                              (default: (^|/)scripts/gates/|(^|/)fixtures/|
#                              _mutation_test\.). Without it a gate's own
#                              golden-bad payload — a tag planted on purpose —
#                              would be read as a live protected spec and the
#                              gate would refuse a clean tree (§11.4.201(1)).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : `VERDICT: PASS|FAIL|BLIND|SKIP` + one line per finding
#   exit   : 0 PASS · 1 FAIL · 2 BLIND (extractor or config unusable) ·
#            3 SKIP (no tag and no regression subject — latent binding, never a
#            PASS) · 64 usage
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None. Read-only.
#
# ── Honest boundary (§11.4.6) ────────────────────────────────────────────────
#   The CODEOWNERS matcher implements the common forms (`*`, `dir/`, `dir/*`,
#   `*.ext`) on repo-relative paths; a negation (`!`) or an unusually anchored
#   pattern may be read differently from the hosting platform — the declared
#   NOT-CHECKED gap. It proves a rule with an OWNER exists, not that the
#   platform enforces it (§11.4.297(G): "no branch is called protected on the
#   platform without the platform's read-back"), and it does not judge whether
#   the guard actually catches the defect it guards (§11.4.245's oracle
#   question).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.248(B) (mandate) · §11.4.248(A) (sibling: CM-FLAKY-TEST-QUARANTINE-
#   WIRED) · §11.4.54 (item id) · §11.4.135 (permanent-guard suite) · §11.4.201
#   · §1.1 (paired test: cm_protected_regression_spec_gate_mutation_test.sh)
#   guide: docs/scripts/cm_protected_regression_spec_gate.md
# Classification: universal (§11.4.17).
set -uo pipefail

GATE="CM-PROTECTED-REGRESSION-SPEC-GATE"
ROOT="."
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        -h|--help) sed -n '1,64p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done

blind() { echo "VERDICT: BLIND"; echo "${GATE}: BLIND -- $1"; exit 2; }
[ -d "$ROOT" ] || blind "root not found: $ROOT"

# verdict-affecting ambient overrides are guarded (11.4.201(6)-(8)): honoured only under HELIX_TEST_MODE=1. Every one of the
# seven selects WHAT is scanned (test-file matcher, tag matcher, tracker documents, regression scope, CODEOWNERS candidates,
# the exclude list that prunes offenders) or the threshold that condemns a blanket tagging, so an ambient value can hide a
# real violation; with the switch off the defaults below are used and the ambient value is ignored with a stderr note.
_ge_lib="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set TEST_RE CM_TEST_FILE_RE '(^|/)(tests?|__tests__)/|(_test\.|\.test\.|\.spec\.|^test_)' value
# Assigned in two steps on purpose: a `{n,}` brace inside a `${VAR:-default}`
# word is terminated by its own `}` — measured 2026-12-06, the one-step form
# yielded the broken pattern `^[A-Z][A-Z0-9]+-[0-9]{3,$}` and refused every
# legitimate id (§11.4.201(1) false-positive refusal, caught by the golden-good).
cm_gate_env_set ID_RE CM_ITEM_ID_RE '' value
[ -n "$ID_RE" ] || ID_RE='^[A-Z][A-Z0-9]+-[0-9]{3,}$'
cm_gate_env_set SOURCES CM_ITEM_SOURCES 'docs/Issues.md:docs/Fixed.md:docs/Issues_Summary.md:docs/Fixed_Summary.md' value
cm_gate_env_set REGDIR CM_REGRESSION_DIR regression value
cm_gate_env_set COFILES CM_CODEOWNERS_FILE '.github/CODEOWNERS:CODEOWNERS:docs/CODEOWNERS:.gitlab/CODEOWNERS' value
cm_gate_env_set RATIO CM_PROTECTED_MAX_RATIO 0.5 value
cm_gate_env_set EXCL_RE CM_PROTECTED_SCAN_EXCLUDE_RE '(^|/)scripts/gates/|(^|/)fixtures/|_mutation_test\\.' value
printf '%s' "$RATIO" | grep -qE '^[01](\.[0-9]+)?$|^1\.0+$' || blind "CM_PROTECTED_MAX_RATIO is not a 0..1 decimal: $RATIO"

# ── CONTROL NEEDLE: the tag extractor must SEE a planted tag (both directions).
probe=$(mktemp "${TMPDIR:-/tmp}/cm_prs.XXXXXX")
printf '# [PROTECTED-SPEC: ATM-001]\n' > "$probe"
if ! grep -oE '\[PROTECTED-SPEC:[[:space:]]*[^]]+\]' "$probe" >/dev/null; then
    rm -f "$probe"; blind "control needle not seen: the PROTECTED-SPEC tag extractor is blind"
fi
printf 'nothing here\n' > "$probe"
if grep -oE '\[PROTECTED-SPEC:[[:space:]]*[^]]+\]' "$probe" >/dev/null; then
    rm -f "$probe"; blind "control needle: the tag extractor invents a tag where none exists"
fi
rm -f "$probe"

# Discover test files (tracked-order-independent; git-ignored build dirs excluded).
all_tests=$(find "$ROOT" -type f \( -name '*.sh' -o -name '*.py' -o -name '*.js' -o -name '*.ts' -o -name '*.go' -o -name '*.rs' \) 2>/dev/null \
    | sed "s|^$ROOT/||" | grep -E "$TEST_RE" | grep -vE '^(\.git|node_modules|submodules)/' \
    | grep -vE "$EXCL_RE" | sort -u || true)

tags=""
tagged_files=""
if [ -n "$all_tests" ]; then
    while IFS= read -r rel; do
        [ -n "$rel" ] || continue
        found=$(grep -oE '\[PROTECTED-SPEC:[[:space:]]*[^]]+\]' "$ROOT/$rel" 2>/dev/null || true)
        [ -n "$found" ] || continue
        tagged_files="$tagged_files$rel"$'\n'
        while IFS= read -r full; do
            [ -n "$full" ] || continue
            id=$(printf '%s' "$full" | sed -E 's/^\[PROTECTED-SPEC:[[:space:]]*//; s/\][[:space:]]*$//')
            tags="$tags$rel"$'\t'"$id"$'\n'
        done <<< "$found"
    done <<< "$all_tests"
fi
tagged_files=$(printf '%s' "$tagged_files" | grep -v '^$' || true)

reg_files=""
[ -d "$ROOT/$REGDIR" ] && reg_files=$(find "$ROOT/$REGDIR" -type f 2>/dev/null | head -1 || true)

if [ -z "$tags" ] && [ -z "$reg_files" ]; then
    echo "VERDICT: SKIP"
    echo "${GATE}: SKIP -- no [PROTECTED-SPEC: …] tag and no $REGDIR/ subject in this tree (needle-certified extractors): the discipline has nothing to protect here (§11.4.96 latent binding, never a PASS)"
    exit 3
fi

findings=0
bad() { echo "${GATE}: FAIL -- $*"; findings=$((findings+1)); }

# ── (i) every tag id is well-formed AND resolves to a tracked item ───────────
n_tags=0
if [ -n "$tags" ]; then
    IFS=':' read -r -a srcs <<< "$SOURCES"
    while IFS=$'\t' read -r rel id; do
        [ -n "${id:-}" ] || continue
        n_tags=$((n_tags+1))
        if ! printf '%s' "$id" | grep -qE "$ID_RE"; then
            bad "$rel tags a malformed id '$id' (must match $ID_RE, §11.4.54)"
            continue
        fi
        resolved=0
        for s in "${srcs[@]}"; do
            [ -n "$s" ] && [ -f "$ROOT/$s" ] || continue
            # A WHOLE id, never a substring: ATM-101 must not resolve because the tracker names ATM-1010 or XATM-101
            # (review r4 of vehicle/gates-main, the id-substring class). $id already matched ID_RE above, and
            # CM_ITEM_ID_RE has no override seam (gate_env_override ignores it), so the id carries no ERE metacharacter;
            # the escape below is defence in depth only (a mutant dropping it is equivalent; measured, review r4).
            id_ere="$(printf '%s' "$id" | sed 's/[][\.*^$+?(){}|/]/\\&/g')"
            grep -qE -- "(^|[^A-Za-z0-9_])${id_ere}([^A-Za-z0-9_]|\$)" "$ROOT/$s" && { resolved=1; break; }
        done
        [ -d "$ROOT/docs/issues/$id" ] && resolved=1
        [ "$resolved" -eq 1 ] || bad "$rel tags '$id' which resolves to NO tracked item in {$SOURCES} — the guard names a debt nobody tracks (§11.4.248(B))"
    done <<< "$tags"
fi

# ── (ii) the tag is deliberate, not blanket ─────────────────────────────────
n_all=$(printf '%s\n' "$all_tests" | grep -c . || true)
n_tag=$(printf '%s\n' "$tagged_files" | grep -c . || true)
if [ "$n_tag" -gt 0 ] && [ "$n_all" -gt 0 ]; then
    over=$(awk -v a="$n_tag" -v b="$n_all" -v r="$RATIO" 'BEGIN{ print (a/b > r) ? 1 : 0 }')
    if [ "$over" = "1" ]; then
        bad "$n_tag of $n_all test files carry the tag, over the declared $RATIO fraction — a blanket tag voids the discipline (§11.4.248(B))"
    fi
fi

# ── (iii) a required-reviewer rule covers every protected path scope ────────
co=""
IFS=':' read -r -a cof <<< "$COFILES"
for c in "${cof[@]}"; do
    [ -n "$c" ] && [ -f "$ROOT/$c" ] && { co="$c"; break; }
done
if [ -z "$co" ]; then
    bad "no CODEOWNERS file among {$COFILES} — modifications to protected tests require NO reviewer, which is the bluff the anchor forbids"
else
    # A covering rule: pattern (field 1) matches the path, and at least one
    # owner token (a later field) begins with '@'.
    covers() {
        local path="$1" pat owners
        while IFS= read -r line; do
            case "$line" in ''|'#'*) continue ;; esac
            pat=$(printf '%s' "$line" | awk '{print $1}')
            owners=$(printf '%s' "$line" | awk '{$1=""; print}' | grep -oE '@[A-Za-z0-9_./-]+' | head -1 || true)
            [ -n "$owners" ] || continue
            p="${pat#/}"
            case "$p" in
                '*') return 0 ;;
                */) case "$path" in "$p"*) return 0 ;; esac
                    case "$path" in "${p%/}"/*) return 0 ;; esac ;;
                *)  case "$path" in $p) return 0 ;; esac
                    case "$path" in "$p"/*) return 0 ;; esac ;;
            esac
        done < "$ROOT/$co"
        return 1
    }
    if [ -n "$tagged_files" ]; then
        while IFS= read -r rel; do
            [ -n "$rel" ] || continue
            covers "$rel" || bad "$co has no owner-bearing rule covering the protected test '$rel' — the tag would carry no elevated review"
        done <<< "$tagged_files"
    fi
    if [ -n "$reg_files" ] && [ -n "$(find "$ROOT/$REGDIR" -type f -name '*.sh' -o -type f -name '*.py' 2>/dev/null | head -1)" ]; then
        covers "$REGDIR" || bad "$co has no owner-bearing rule covering the $REGDIR/ path scope"
    fi
fi

if [ "$findings" -gt 0 ]; then echo "VERDICT: FAIL"; exit 1; fi
echo "VERDICT: PASS"
echo "${GATE}: PASS -- $n_tags tag(s) over $n_tag/$n_all test file(s), every id resolved, required reviewer declared ($co)"
exit 0
