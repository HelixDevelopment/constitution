#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_install_upstreams_on_clone_mutation_test.sh — paired §1.1 meta-test for
# cm_install_upstreams_on_clone.sh (CM-INSTALL-UPSTREAMS-ON-CLONE, §11.4.36).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is REAL, on the CONDITION rather than on an artefact. §11.4.36's
# condition is "every upstream the tree DECLARES is INSTALLED as a push target in
# the repository", so every case here builds a scratch GIT REPOSITORY (a real
# work tree with real configured remotes) and asks the gate to judge it. No
# register, ledger or record is mutated anywhere in this harness.
#
# Cases:
#   G1 repo declaring one upstream that IS configured      -> exit 0
#   G2 repo declaring one upstream that is NOT configured  -> exit 1
#      (this is exactly the skipped `install_upstreams` invocation)
#   G3 recipe with no UPSTREAMABLE_REPOSITORY declaration  -> exit 1
#   G4 repo with no upstreams/ directory at all            -> exit 3 (never 0)
#   G5 repo with an empty upstreams/ directory             -> exit 3 (never 0)
#   G6 legacy `Upstreams/` spelling, declared and installed -> exit 0
#      (§11.4.29 transition: the anchor accepts both spellings)
#
# Paired mutations (one-place mutant COPIES of the gate; the real file is never
# edited). A mutant that still passes every case means the check was decorative:
#   GM0 identity control  — an unmodified copy passes every case
#   GM1 C3 disabled       — the declared-URL-installed check is neutered, so G2
#                           must be caught
#   GM2 C2 disabled       — the declares-nothing check is neutered, so G3 must
#                           be caught
#   GM3 SKIP promoted     — the vacuous case reports PASS instead of SKIP, so G4
#                           must be caught (a null must never read as a pass)
#   GM4 legacy dropped    — the `Upstreams/` fallback removed, so G6 must be
#                           caught (§11.4.29 transition is live, not decorative)
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_install_upstreams_on_clone_mutation_test.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   CM_UPSTREAMS_GATE_UNDER_TEST  optional override of the gate path (the
#   harness sets it for mutants; it never affects the real gate's verdict logic).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines per case and mutation, then `SUMMARY pass=N fail=M`.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   A private `mktemp -d` holding throwaway git repositories (removed on exit).
#   Read-only w.r.t. the real repository — no remote is added or removed there.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, git, python3, mktemp.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §1.1 (paired mutation), §11.4.36, §2.1, §11.4.29, §11.4.201(1)/(6)/(7)(b),
#   §11.4.6, §11.4.18 (guide: docs/scripts/cm_install_upstreams_on_clone.md).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught · 1 a case or a mutation
#   failed · 2 environment error.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
GATE="${CM_UPSTREAMS_GATE_UNDER_TEST:-$HERE/cm_install_upstreams_on_clone.sh}"
command -v python3 >/dev/null 2>&1 || { echo "BLIND: python3 required for mutant generation" >&2; exit 2; }
command -v git >/dev/null 2>&1 || { echo "BLIND: git required" >&2; exit 2; }
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_upstreams_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

CONFIGURED_URL="git@example.invalid:org/installed.git"
DECLARED_URL="git@example.invalid:org/declared.git"

# fixture <dir> <mode> : build a real git repository with real remotes
fixture() {
    local d="$1" mode="$2"
    mkdir -p "$d"
    git -C "$d" init -q >/dev/null 2>&1 || { echo "BLIND: git init failed in $d" >&2; exit 2; }
    git -C "$d" remote add installed "$CONFIGURED_URL" >/dev/null 2>&1 || true
    case "$mode" in
        installed)
            mkdir -p "$d/upstreams"
            printf '%s\n' '#!/bin/bash' "export UPSTREAMABLE_REPOSITORY=\"$CONFIGURED_URL\"" > "$d/upstreams/installed.sh"
            ;;
        not-installed)
            mkdir -p "$d/upstreams"
            printf '%s\n' '#!/bin/bash' "export UPSTREAMABLE_REPOSITORY=\"$DECLARED_URL\"" > "$d/upstreams/declared.sh"
            ;;
        no-declaration)
            mkdir -p "$d/upstreams"
            printf '%s\n' '#!/bin/bash' 'echo "this recipe declares nothing"' > "$d/upstreams/empty_recipe.sh"
            ;;
        no-dir) : ;;
        empty-dir)
            mkdir -p "$d/upstreams"
            ;;
        legacy-dir)
            mkdir -p "$d/Upstreams"
            printf '%s\n' '#!/bin/bash' "export UPSTREAMABLE_REPOSITORY=\"$CONFIGURED_URL\"" > "$d/Upstreams/installed.sh"
            ;;
        *) echo "BLIND: unknown fixture mode $mode" >&2; exit 2 ;;
    esac
}

expect() {
    local id="$1" want="$2" mode="$3" gate="$4" d out rc
    d="$TMP/case_${id}_$(basename "$gate" .sh)"
    fixture "$d" "$mode"
    out="$(bash "$gate" --root "$d" --quiet 2>&1)"; rc=$?
    if [ "$rc" -eq "$want" ]; then
        ok "${id} $(basename "$gate") -> exit $rc as expected"
    else
        bad "${id} $(basename "$gate") -> exit $rc, expected $want | out=[$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-160)]"
    fi
}

run_cases() {
    local g="$1"
    expect G1 0 installed      "$g"
    expect G2 1 not-installed  "$g"
    expect G3 1 no-declaration "$g"
    expect G4 3 no-dir         "$g"
    expect G5 3 empty-dir      "$g"
    expect G6 0 legacy-dir     "$g"
}

echo "== the real gate, judged on the CONDITION (a scratch git repository) =="
run_cases "$GATE"

echo "== paired mutations =="
mutate() {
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
            bad "GM0 identity control: an unmodified copy failed a case ($(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140))"
        fi
    elif [ "${mf:-0}" -gt 0 ]; then
        ok "MUTATION ${name} caught — ${mf} case(s) FAIL on the mutant, first: $(grep -m1 '^FAIL' "$TMP/mut_${name}.out" | cut -c1-140)"
    else
        bad "MUTATION ${name} SURVIVED — the check it disables is decorative"
    fi
}

mutate GM0_identity 'set -uo pipefail' 'set -uo pipefail'
mutate GM1_C3_installed_check_disabled \
    '    if is_configured "$url"; then
        continue
    fi' \
    '    if true; then
        continue
    fi'
mutate GM2_C2_declaration_check_disabled \
    '    if [ -z "$url" ]; then
        fail "C2 ${r#"$ROOT"/} declares no UPSTREAMABLE_REPOSITORY — a recipe that declares nothing installs nothing"
        continue
    fi' \
    '    if [ -z "$url" ]; then
        pass "C2 disabled by the mutation harness"
        continue
    fi'
mutate GM3_vacuous_case_reported_pass \
    '    echo "⏭  ${GATE}: SKIP — the repository declares no upstream recipes (a null is not a PASS)"
    exit 3' \
    '    echo "✅ ${GATE}: PASS — (mutant: a null is reported as a pass)"
    exit 0'
mutate GM4_legacy_spelling_dropped \
    'if [ ! -d "$DIR" ] && [ "$DIRNAME" = "upstreams" ] && [ -d "$ROOT/Upstreams" ]; then' \
    'if false; then'

echo "SUMMARY pass=$PASS fail=$FAIL"
if [ "$FAIL" -eq 0 ]; then
    echo "MUTATION PAIR VALID"
    exit 0
fi
exit 1
