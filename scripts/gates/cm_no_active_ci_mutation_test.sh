#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_no_active_ci_mutation_test.sh — paired §1.1 meta-test for cm_no_active_ci.sh
# (CM-NO-ACTIVE-CI, §11.4.156).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is REAL: each of its checks must be able to FAIL on a
# repository that violates exactly that property, and the gate must never refuse
# a compliant repository — a false-positive refusal is a §11.4.201(1) FAIL-bluff
# of the same severity as a false pass. Each fixture is a scratch `git init`
# repository under `mktemp -d`; the real repository is never touched (§11.4.84).
#
# Cases (golden):
#   G1 clean repository, no CI config                       -> exit 0
#   G2 root `.github/workflows/ci.yml`                      -> exit 1
#   G3 root `.gitlab-ci.yml`                                -> exit 1
#   G4 only a `.disabled-local-only`-renamed workflow       -> exit 0
#   G5 vendored nested `.github/workflows/ci.yml`           -> exit 0
#   G6 root `Jenkinsfile`                                   -> exit 1
#   G8 root `Jenkinsfile.disabled-local-only`               -> exit 0
#      (the disabled-form exemption is load-bearing for a provider whose pattern
#       has no terminal extension; for `*.yml` patterns it is redundant, so G4
#       alone could not kill a mutant that removes it)
#   G7 a directory that is not a git repository             -> exit 2 (BLIND)
#
# Paired mutations (each a one-place mutant COPY of the gate; the real file is
# never edited). A mutant that still passes every case means the corresponding
# check was decorative:
#   GM0 identity control           — the identity copy passes every case
#   GM1 matcher disabled           -> G2, G3 and G6 must be caught
#   GM2 disabled-suffix exemption removed -> G4 must be caught (the §11.4.201(1)
#                                     false-refusal direction)
#   GM3 non-enumerable-root BLIND relaxed -> G7 must be caught
#   GM4 root anchoring removed     -> G5 must be caught (§11.4.156(C) vendored
#                                     trees must never be mass-edited)
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_no_active_ci_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CM_NO_ACTIVE_CI_GATE_UNDER_TEST  optional override of the gate path (the
#   harness sets it for mutants).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines per case and mutation, then `SUMMARY pass=N fail=M`.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   A private `mktemp -d` holding throwaway git repositories (removed on exit).
#   Read-only w.r.t. this repository.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, git, python3, mktemp, grep.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 (paired mutation), §11.4.156, §11.4.75, §11.4.201(1)(6)(7), §11.4.6,
#   §11.4.18 (the gate's guide: docs/scripts/cm_no_active_ci.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or a mutation
#   failed (a surviving mutant is a FAIL) · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_NO_ACTIVE_CI_GATE_UNDER_TEST:-$HERE/cm_no_active_ci.sh}"
command -v python3 >/dev/null 2>&1 || { echo "BLIND: python3 required for mutant generation" >&2; exit 2; }
command -v git >/dev/null 2>&1 || { echo "BLIND: git required for the fixtures" >&2; exit 2; }
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_no_active_ci_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

# repo <dir> : create a scratch git repository with one tracked README
repo() {
    local d="$1"
    mkdir -p "$d"
    git -c init.defaultBranch=main init -q "$d" >/dev/null 2>&1 || return 1
    printf '# fixture\n' > "$d/README.md"
    git -C "$d" add README.md >/dev/null 2>&1 || return 1
}

fixture() { # fixture <dir> <mode>
    local d="$1" mode="$2"
    case "$mode" in
        clean)
            repo "$d" || return 1
            ;;
        github-workflow)
            repo "$d" || return 1
            mkdir -p "$d/.github/workflows"
            printf 'on: push\njobs: {}\n' > "$d/.github/workflows/ci.yml"
            git -C "$d" add -A >/dev/null 2>&1
            ;;
        gitlab-ci)
            repo "$d" || return 1
            printf 'stages: []\n' > "$d/.gitlab-ci.yml"
            git -C "$d" add -A >/dev/null 2>&1
            ;;
        disabled-form)
            repo "$d" || return 1
            mkdir -p "$d/.github/workflows"
            printf 'on: push\njobs: {}\n' > "$d/.github/workflows/ci.yml.disabled-local-only"
            git -C "$d" add -A >/dev/null 2>&1
            ;;
        vendored-nested)
            repo "$d" || return 1
            mkdir -p "$d/vendor/upstream/.github/workflows"
            printf 'on: push\njobs: {}\n' > "$d/vendor/upstream/.github/workflows/ci.yml"
            git -C "$d" add -A >/dev/null 2>&1
            ;;
        jenkinsfile-disabled)
            repo "$d" || return 1
            printf 'pipeline { }\n' > "$d/Jenkinsfile.disabled-local-only"
            git -C "$d" add -A >/dev/null 2>&1
            ;;
        jenkinsfile)
            repo "$d" || return 1
            printf 'pipeline { }\n' > "$d/Jenkinsfile"
            git -C "$d" add -A >/dev/null 2>&1
            ;;
        not-a-repo)
            mkdir -p "$d"
            printf '# not a repository\n' > "$d/README.md"
            ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac
}

expect() { # expect <case-id> <expected-rc> <fixture-mode> <gate>
    local id="$1" want="$2" mode="$3" gate="$4" d out rc
    d="$TMP/case_${id}_$(basename "$gate" .sh)"
    fixture "$d" "$mode" || { bad "fixture ${mode} could not be created"; return; }
    out="$(bash "$gate" --root "$d" --quiet 2>&1)"; rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "${id} $(basename "$gate") -> exit $rc as expected"
    else
        bad "${id} $(basename "$gate") -> exit $rc, expected $want | out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-200)]"
    fi
}

run_cases() { # run_cases <gate>
    local g="$1"
    expect G1 0 clean            "$g"
    expect G2 1 github-workflow  "$g"
    expect G3 1 gitlab-ci        "$g"
    expect G4 0 disabled-form    "$g"
    expect G5 0 vendored-nested  "$g"
    expect G6 1 jenkinsfile      "$g"
    expect G7 2 not-a-repo       "$g"
    expect G8 0 jenkinsfile-disabled "$g"
}

echo "== the real gate =="
run_cases "$GATE"

echo "== paired mutations =="
mutate() { # mutate <name> <old> <new>
    local name="$1" old="$2" new="$3" m
    m="$TMP/mut_${name}.sh"
    if ! python3 - "$GATE" "$m" "$old" "$new" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
n = t.count(old)
if n != 1:
    sys.stderr.write("target occurs %d times (need exactly 1)\n" % n)
    sys.exit(2)
open(dst, "w", encoding="utf-8").write(t.replace(old, new))
PY
    then
        bad "mutation ${name} could not be applied"; return
    fi
    chmod +x "$m"
    local p0=$PASS f0=$FAIL
    run_cases "$m" > "$TMP/mut_${name}.out" 2>&1
    PASS=$p0; FAIL=$f0
    local mf
    mf="$(grep -c '^FAIL' "$TMP/mut_${name}.out" || true)"
    if [ "$name" = GM0_identity ]; then
        if [ "${mf:-0}" -eq 0 ]; then
            ok "GM0 identity control: an unmodified copy passes every case"
        else
            bad "GM0 identity control: an unmodified copy failed a case ($(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-160))"
        fi
    elif [ "${mf:-0}" -gt 0 ]; then
        ok "MUTATION ${name} caught — ${mf} case(s) FAIL on the mutant, first: $(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-160)"
    else
        bad "MUTATION ${name} SURVIVED — the check it disables is decorative"
    fi
}

mutate GM0_identity 'set -uo pipefail' 'set -uo pipefail'
mutate GM1_matcher_disabled \
    '                if (path ~ pat[i]) { printf "%s\t%s\n", prov[i], path; next }' \
    '                if (0) { printf "%s\t%s\n", prov[i], path; next }'
mutate GM2_disabled_suffix_exemption_removed \
    '            if (base ~ /\.disabled$/ || base ~ /\.disabled-local-only$/) next' \
    '            if (0) next'
mutate GM3_non_repo_blind_relaxed \
    '    || blind "C1 no usable index at $ROOT' \
    '    || pass "C1 no usable index at $ROOT'
mutate GM4_root_anchoring_removed \
    'GitHub Actions|^\.github/workflows/[^/]+\.ya?ml$' \
    'GitHub Actions|\.github/workflows/[^/]+\.ya?ml$'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
echo "MUTATION PAIR INVALID"
exit 1
