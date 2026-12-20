#!/usr/bin/env bash
# tests/constitution/test_verify_all_constitution_rules_mutation.sh — the PAIRED
# §1.1 META-TEST of the §11.4.32 sweep: it plants a known violation of every
# enforced check and asserts the sweep reports FAIL for THAT check.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.32's own anti-bluff clause: "A sweep that exits PASS without actually
# running every implementable gate is a §11.4.32 violation. The sweep's own
# meta-test (paired mutation, §1.1) MUST plant a known violation of each enforced
# gate and assert the sweep reports FAIL for the planted gate." Without this file
# the sweep is the decoration the anchor warns about: a script that reports green
# because nothing was ever shown able to make it red (§11.4.115(F)).
#
# ── How each check is planted ────────────────────────────────────────────────
#   BUILT-IN audits (CONST-053, CONST-052, CONST-050A, CONST-035): a real
#     violation is created in a mktemp fixture and the sweep is pointed at it
#     with --root (+ CRA_FILE_LIST for the path source). The SAME fixture, with
#     the violation removed, must report PASS — the golden-FALSE control that
#     proves the audit is not simply always-red.
#   DELEGATED gates (the governance-cascade family, CONST-051(C)): the sweep's
#     propagation is planted with a stub runner that exits 1 (must FAIL) and 3
#     (must PARTIAL-SKIP, since exit 3 means "no topology, nothing inspected"),
#     AND the gate's own declared §1.1 mutation test is executed so the chain is
#     closed end-to-end: the gate is shown able to fail, and the sweep is shown
#     to carry that failure. Planting inside another gate's target tree is not
#     attempted here — that is the gate's own mutation test's job, named in the
#     registry's `paired_test` column.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/constitution/test_verify_all_constitution_rules_mutation.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   none (reads config/constitution_rules_sweep.tsv for the delegated gates).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `[ok]` / `[FAIL]` line per plant + a `RESULT tests=N failures=N` line.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   mktemp fixtures only, removed on exit. XDG_STATE_HOME is pointed into the fixture dir so the sweep's
#   per-user timing store never receives fixture records. The audited tree is never modified;
#   the delegated gates' own mutation tests build and remove their own fixtures.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash 4+, coreutils, the sweep + its audit library, and the two delegated
#   gates' paired mutation tests (~16 s and ~28 s respectively).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every plant was caught   1 at least one plant survived (a bluff), or a
#   clean control reported FAIL (a false-positive refusal)
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.32 (anti-bluff guarantee), §1.1, §11.4.115(F), §11.4.201(1),
#   §11.4.226 (evidence class), guide: docs/scripts/verify-all-constitution-rules.md
#
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SWEEP="$ROOT/scripts/verify-all-constitution-rules.sh"
REGISTRY="$ROOT/config/constitution_rules_sweep.tsv"

pass=0; fail=0; total=0
ok()  { pass=$((pass + 1)); total=$((total + 1)); printf '[ok]   %s\n' "$1"; }
bad() { fail=$((fail + 1)); total=$((total + 1)); printf '[FAIL] %s\n' "$1"; }
expect_eq() { if [ "$2" = "$3" ]; then ok "$1 (= $2)"; else bad "$1: expected [$3], got [$2]"; fi; }

[ -f "$SWEEP" ]    || { printf '[FAIL] sweep missing at %s\n' "$SWEEP";    exit 1; }
[ -f "$REGISTRY" ] || { printf '[FAIL] registry missing at %s\n' "$REGISTRY"; exit 1; }

tmpd="$(mktemp -d)" || { printf '[FAIL] mktemp failed\n'; exit 1; }
trap 'rm -rf -- "$tmpd"' EXIT
export XDG_STATE_HOME="$tmpd/xdg_state"   # fixture records must not reach the real per-user timing store

# one-check registry for a built-in audit: <file> <audit-id>
reg_builtin() {
    printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\n' > "$1"
    printf 'ZZ-PLANT\t§11.4.32-test\tbuiltin\t%s\t-\tplant fixture\t-\n' "$2" >> "$1"
}

# sweep_one <root> <registry> <file-list> -> OUT, RC
sweep_one() {
    OUT="$(CRA_FILE_LIST="$3" bash "$SWEEP" --root "$1" --registry "$2" \
             --exceptions "$tmpd/no-such-exceptions.tsv" --quiet --only ZZ-PLANT 2>&1)"
    RC=$?
}

printf '== planting a violation for each enforced check (§11.4.32 anti-bluff) ==\n\n'

# ── PLANT 1 — CONST-053: a generated log tracked in the tree ────────────────
mkdir -p "$tmpd/p1"
printf 'src/main.c\n' > "$tmpd/p1-clean.list"
printf 'src/main.c\nzz_planted.log\n' > "$tmpd/p1-dirty.list"
reg_builtin "$tmpd/p1.tsv" const053_gitignore
sweep_one "$tmpd/p1" "$tmpd/p1.tsv" "$tmpd/p1-clean.list"
expect_eq "CONST-053 clean fixture -> PASS" "$RC" "0"
sweep_one "$tmpd/p1" "$tmpd/p1.tsv" "$tmpd/p1-dirty.list"
expect_eq "CONST-053 planted tracked log -> FAIL" "$RC" "1"
case "$OUT" in *'FAIL: CONST-053'*'zz_planted.log'*) ok "CONST-053 names the planted path" ;; *) bad "CONST-053 did not name the planted path" ;; esac

# ── PLANT 2 — CONST-052: a non-snake_case directory ─────────────────────────
mkdir -p "$tmpd/p2"
printf 'bad_case/doc.md\n' > "$tmpd/p2-clean.list"
printf 'BadCase/doc.md\n' > "$tmpd/p2-dirty.list"
reg_builtin "$tmpd/p2.tsv" const052_case
sweep_one "$tmpd/p2" "$tmpd/p2.tsv" "$tmpd/p2-clean.list"
expect_eq "CONST-052 clean fixture -> PASS" "$RC" "0"
sweep_one "$tmpd/p2" "$tmpd/p2.tsv" "$tmpd/p2-dirty.list"
expect_eq "CONST-052 planted mixed-case directory -> FAIL" "$RC" "1"
case "$OUT" in *'FAIL: CONST-052'*'BadCase'*) ok "CONST-052 names the planted directory" ;; *) bad "CONST-052 did not name the planted directory" ;; esac

# ── PLANT 3 — CONST-050(A): a mock import in production source ──────────────
mkdir -p "$tmpd/p3/src" "$tmpd/p3/tests"
printf 'def run():\n    return 1\n' > "$tmpd/p3/src/app.py"
printf 'import mock\ndef run():\n    return 1\n' > "$tmpd/p3/src/bad.py"
mkdir -p "$tmpd/p3/tests"
printf 'import mock\ndef test_run():\n    pass\n' > "$tmpd/p3/tests/test_app.py"
printf 'src/app.py\ntests/test_app.py\n' > "$tmpd/p3-clean.list"
printf 'src/app.py\nsrc/bad.py\ntests/test_app.py\n' > "$tmpd/p3-dirty.list"
reg_builtin "$tmpd/p3.tsv" const050a_mock_from_production
sweep_one "$tmpd/p3" "$tmpd/p3.tsv" "$tmpd/p3-clean.list"
expect_eq "CONST-050(A) clean fixture (mock only under tests/) -> PASS" "$RC" "0"
sweep_one "$tmpd/p3" "$tmpd/p3.tsv" "$tmpd/p3-dirty.list"
expect_eq "CONST-050(A) planted production mock import -> FAIL" "$RC" "1"
case "$OUT" in *'src/bad.py'*) ok "CONST-050(A) names the planted production file and not the test file" ;; *) bad "CONST-050(A) did not name the planted file" ;; esac

# ── PLANT 4 — CONST-035: a gate-backed row with no paired mutation test ─────
mkdir -p "$tmpd/p4/gates"
printf '#!/usr/bin/env bash\nexit 0\n' > "$tmpd/p4/gates/zz_gate.sh"
printf '#!/usr/bin/env bash\nexit 0\n' > "$tmpd/p4/gates/zz_gate_mutation_test.sh"
# The sweep hands its OWN registry to the CONST-035 audit (CRA_REGISTRY), so the
# fixture registry must carry the gate row CONST-035 inspects AND the built-in
# row the sweep runs. Clean = paired test present; dirty = pointed at a name that
# does not exist.
reg35() { # <file> <paired-column-value>
    printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\n' > "$1"
    printf 'ZZ-GATE\t§11.4.32-test\tgate\tgates/zz_gate.sh\t%s\tplant\t-\n' "$2" >> "$1"
    printf 'ZZ-PLANT\t§11.4.32-test\tbuiltin\tconst035_antibluff_pairing\t-\tplant\t-\n' >> "$1"
}
reg35 "$tmpd/p4-clean.tsv" "gates/zz_gate_mutation_test.sh"
reg35 "$tmpd/p4-dirty.tsv" "gates/zz_absent_mutation_test.sh"
printf 'src/main.c\n' > "$tmpd/p4.list"
OUT="$(CRA_FILE_LIST="$tmpd/p4.list" bash "$SWEEP" --root "$tmpd/p4" \
    --registry "$tmpd/p4-clean.tsv" --exceptions "$tmpd/none.tsv" --quiet --only ZZ-PLANT 2>&1)"
RC=$?
expect_eq "CONST-035 clean registry (paired test present) -> PASS" "$RC" "0"
OUT="$(CRA_FILE_LIST="$tmpd/p4.list" bash "$SWEEP" --root "$tmpd/p4" \
    --registry "$tmpd/p4-dirty.tsv" --exceptions "$tmpd/none.tsv" --quiet --only ZZ-PLANT 2>&1)"
RC=$?
expect_eq "CONST-035 planted unpaired gate -> FAIL" "$RC" "1"
case "$OUT" in *'zz_absent_mutation_test.sh'*) ok "CONST-035 names the missing pairing" ;; *) bad "CONST-035 did not name the missing pairing" ;; esac

# ── PLANT 5 — delegated gate: the sweep must carry a gate's FAIL / SKIP ─────
printf '#!/usr/bin/env bash\nexit 1\n' > "$tmpd/zz_gate_fail.sh"
printf '#!/usr/bin/env bash\necho "nothing checked out"; exit 3\n' > "$tmpd/zz_gate_skip.sh"
printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\n' > "$tmpd/p5.tsv"
printf 'ZZ-PLANT\t§11.4.32-test\tgate\t%s\t-\tplant\t-\n' "$tmpd/zz_gate_fail.sh" >> "$tmpd/p5.tsv"
OUT="$(bash "$SWEEP" --root "$ROOT" --registry "$tmpd/p5.tsv" --quiet --only ZZ-PLANT 2>&1)"; RC=$?
expect_eq "delegated gate FAIL is carried by the sweep -> exit 1" "$RC" "1"
printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\n' > "$tmpd/p5b.tsv"
printf 'ZZ-PLANT\t§11.4.32-test\tgate\t%s\t-\tplant\t-\n' "$tmpd/zz_gate_skip.sh" >> "$tmpd/p5b.tsv"
OUT="$(bash "$SWEEP" --root "$ROOT" --registry "$tmpd/p5b.tsv" --quiet --only ZZ-PLANT 2>&1)"; RC=$?
expect_eq "delegated gate SKIP is a PARTIAL sweep, never PASS -> exit 4" "$RC" "4"

# ── PLANT 6 — the two REAL delegated gates can fail (end-to-end chain) ─────
for gid in S11-4-32-1-governance-cascade CONST-051C-nested-own-org; do
    paired="$(awk -F'\t' -v id="$gid" '$1==id {print $5}' "$REGISTRY")"
    if [ -z "$paired" ] || [ "$paired" = "-" ]; then
        bad "$gid declares no paired mutation test in the registry"
        continue
    fi
    if [ ! -f "$ROOT/$paired" ]; then
        bad "$gid paired mutation test missing: $paired"
        continue
    fi
    if timeout 600 bash "$ROOT/$paired" > "$tmpd/paired.out" 2>&1; then
        ok "$gid paired §1.1 mutation test demonstrates the gate CAN fail ($paired)"
    else
        bad "$gid paired mutation test failed: $(tail -2 "$tmpd/paired.out" | tr '\n' ' ' | cut -c1-160)"
    fi
done

# ── ISOLATION — a planted violation of one check must not condemn another ──
printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\n' > "$tmpd/p7.tsv"
printf 'ZZ-PLANT\t§11.4.32-test\tbuiltin\tconst053_gitignore\t-\tplant\t-\n' >> "$tmpd/p7.tsv"
printf 'ZZ-OTHER\t§11.4.32-test\tbuiltin\tconst052_case\t-\tplant\t-\n' >> "$tmpd/p7.tsv"
OUT="$(CRA_FILE_LIST="$tmpd/p1-dirty.list" bash "$SWEEP" --root "$tmpd/p1" --registry "$tmpd/p7.tsv" \
        --exceptions "$tmpd/none.tsv" --quiet --only ZZ-OTHER 2>&1)"; RC=$?
expect_eq "a CONST-053 violation does not fail the CONST-052 check (--only isolation)" "$RC" "0"

printf '\nRESULT tests=%d failures=%d\n' "$total" "$fail"
[ "$fail" -eq 0 ] || exit 1
exit 0
