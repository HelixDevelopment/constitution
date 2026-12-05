#!/usr/bin/env bash
# tests/constitution/test_verify_all_constitution_rules.sh — exactness suite for
# the §11.4.32 post-constitution-pull sweep (scripts/verify-all-constitution-rules.sh).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.32 calls the sweep "the enforcement engine for every other rule" and
# warns that a sweep which exits PASS without running every implementable gate is
# itself a violation. So the sweep's VERDICT ALGEBRA is what must be tested
# first: PASS only from a check that passed; FAIL from a check that failed;
# BLIND from anything undecidable (missing runner, empty registry, unresolvable
# --only, unusable built-in configuration); PARTIAL-SKIP from a topology-absent
# skip. This suite pins every one of those mappings with a stub runner, so it
# never depends on the state of the real gates.
#
# ── What this file does NOT do ───────────────────────────────────────────────
# It does not plant rule violations — the PAIRED meta-test does that
# (test_verify_all_constitution_rules_mutation.sh, §1.1). This file proves the
# executor; that file proves the plants are caught.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash tests/constitution/test_verify_all_constitution_rules.sh
#
# ── Inputs ───────────────────────────────────────────────────────────────────
#   none. Everything runs in mktemp fixtures against the real sweep script.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   One `[ok]` / `[FAIL]` line per case + a `RESULT tests=N failures=N` line.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   mktemp fixtures only, removed on exit. The audited tree is never modified.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash 4+, coreutils, the sweep under test.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 every case passed   1 at least one case failed
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.32, §1.1, §11.4.201(1)(7), §11.4.273,
#   guide: docs/scripts/verify-all-constitution-rules.md
#
# Classification: universal (§11.4.17).
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SWEEP="$ROOT/scripts/verify-all-constitution-rules.sh"
LIB="$ROOT/scripts/lib/constitution_rule_audits.sh"

pass=0; fail=0; total=0
ok()  { pass=$((pass + 1)); total=$((total + 1)); printf '[ok]   %s\n' "$1"; }
bad() { fail=$((fail + 1)); total=$((total + 1)); printf '[FAIL] %s\n' "$1"; }
expect_eq() { # <label> <actual> <expected>
    if [ "$2" = "$3" ]; then ok "$1 (= $2)"; else bad "$1: expected [$3], got [$2]"; fi
}
expect_ne() {
    if [ "$2" != "$3" ]; then ok "$1 (!= $3, is $2)"; else bad "$1: must not be [$3]"; fi
}

[ -f "$SWEEP" ] || { printf '[FAIL] sweep missing at %s\n' "$SWEEP"; exit 1; }
[ -f "$LIB" ]   || { printf '[FAIL] audit lib missing at %s\n' "$LIB"; exit 1; }

tmpd="$(mktemp -d)" || { printf '[FAIL] mktemp failed\n'; exit 1; }
trap 'rm -rf -- "$tmpd"' EXIT

stub() { # <path> <exit-code>
    printf '#!/usr/bin/env bash\nprintf "STUB %%s\\n" "%s"\nexit %s\n' "$2" "$2" > "$1"
}

# ── fixtures: three stub runners + three registries ─────────────────────────
stub "$tmpd/pass.sh" 0
stub "$tmpd/fail.sh" 1
stub "$tmpd/blind.sh" 2
stub "$tmpd/skip.sh" 3

reg() { # <path> <runner> [kind]
    printf '# fixture registry\ncheck_id\trule\tkind\trunner\tpaired_test\tnotes\targs\n' > "$1"
    printf 'ZZ-TEST-CHECK\t§11.4.32-test\t%s\t%s\t-\ttest fixture\t-\n' "${3:-gate}" "$2" >> "$1"
}

reg "$tmpd/r-pass.tsv"  "$tmpd/pass.sh"
reg "$tmpd/r-fail.tsv"  "$tmpd/fail.sh"
reg "$tmpd/r-blind.tsv" "$tmpd/blind.sh"
reg "$tmpd/r-skip.tsv"  "$tmpd/skip.sh"
reg "$tmpd/r-absent.tsv" "$tmpd/zz_does_not_exist.sh"
printf '# only a comment, no checks\n' > "$tmpd/r-empty.tsv"
printf 'check_id\trule\tkind\trunner\tpaired\tnotes\targs\nZZ-X\t§x\tbogus\tfoo.sh\t-\t-\t-\n' > "$tmpd/r-badkind.tsv"

sweep() { # <registry> [extra args…] → sets OUT and RC
    OUT="$(bash "$SWEEP" --root "$ROOT" --registry "$1" --quiet "${@:2}" 2>&1)"
    RC=$?
}

# ── A1: the declared check set is the §11.4.32 six ─────────────────────────
list_out="$(bash "$SWEEP" --list 2>&1)"
n_declared="$(awk -F'\t' '/^[[:space:]]*#/ || NF<4 {next} {c++} END{print c+0}' "$ROOT/config/constitution_rules_sweep.tsv")"
expect_eq "A1 the real registry declares six checks" "$n_declared" "6"
for id in S11-4-32-1-governance-cascade CONST-051C-nested-own-org CONST-053-gitignore \
          CONST-052-case CONST-050A-mock-from-production CONST-035-anti-bluff-smoke; do
    if grep -qF -- "$id" "$ROOT/config/constitution_rules_sweep.tsv"; then ok "A1 declares $id"; else bad "A1 missing $id"; fi
done

# ── A2: every declared runner / built-in audit RESOLVES (a typo would BLIND) ─
while IFS=$'\t' read -r id rule kind runner paired notes args; do
    case "${id:-}" in ''|\#*) continue ;; esac
    if [ "$kind" = "builtin" ]; then
        if bash "$LIB" --list | grep -qxF -- "$runner"; then ok "A2 $id resolves to builtin audit $runner"; else bad "A2 $id names unknown builtin $runner"; fi
    else
        if [ -f "$ROOT/$runner" ]; then ok "A2 $id resolves to gate $runner"; else bad "A2 $id names missing gate $runner"; fi
    fi
done < "$ROOT/config/constitution_rules_sweep.tsv"

# ── A3: PASS only from a passing check ─────────────────────────────────────
sweep "$tmpd/r-pass.tsv"
expect_eq "A3 stub PASS -> exit 0" "$RC" "0"
case "$OUT" in *'SWEEP-RESULT|PASS|checks=1|pass=1|fail=0|blind=0|skip=0'*) ok "A3 verdict line PASS with counts" ;; *) bad "A3 verdict line wrong: $(printf '%s' "$OUT" | grep 'SWEEP-RESULT' || echo none)" ;; esac

# ── A4: FAIL from a failing check ──────────────────────────────────────────
sweep "$tmpd/r-fail.tsv"
expect_eq "A4 stub FAIL -> exit 1" "$RC" "1"
case "$OUT" in *'SWEEP-RESULT|FAIL|checks=1|pass=0|fail=1'*) ok "A4 aggregates FAIL" ;; *) bad "A4 did not aggregate FAIL" ;; esac

# ── A5: BLIND from a check that declares itself blind ──────────────────────
sweep "$tmpd/r-blind.tsv"
expect_eq "A5 stub BLIND -> exit 2" "$RC" "2"

# ── A6: an ABSENT runner is BLIND, never PASS (§11.4.201(1)) ───────────────
sweep "$tmpd/r-absent.tsv"
expect_eq "A6 absent runner -> exit 2 (BLIND)" "$RC" "2"
case "$OUT" in *'ZZ-TEST-CHECK|BLIND'*) ok "A6 absent runner reported BLIND" ;; *) bad "A6 absent runner not BLIND" ;; esac
expect_ne "A6 absent runner is not PASS" "$RC" "0"

# ── A7: SKIP is a partial sweep, exit 4, never a PASS ──────────────────────
sweep "$tmpd/r-skip.tsv"
expect_eq "A7 stub SKIP -> exit 4 (PARTIAL-SKIP)" "$RC" "4"

# ── A8: an EMPTY registry is BLIND — zero checks cannot read as PASS ───────
sweep "$tmpd/r-empty.tsv"
expect_eq "A8 empty registry -> exit 2 (BLIND)" "$RC" "2"
case "$OUT" in *'zero checks'*) ok "A8 names the empty-check-set cause" ;; *) bad "A8 did not name the empty registry" ;; esac

# ── A9: a malformed registry is BLIND ──────────────────────────────────────
sweep "$tmpd/r-badkind.tsv"
expect_eq "A9 unknown kind -> exit 2 (BLIND)" "$RC" "2"

# ── A10: --only with an undeclared id is BLIND, not a pass ─────────────────
sweep "$tmpd/r-pass.tsv" --only NO-SUCH-CHECK
expect_eq "A10 --only typo -> exit 2 (BLIND)" "$RC" "2"

# ── A11: --only selects exactly one check ─────────────────────────────────
sweep "$tmpd/r-pass.tsv" --only ZZ-TEST-CHECK
expect_eq "A11 --only exact id -> exit 0" "$RC" "0"

# ── A12: the JSON artifact carries the same counts the machine line does ──
sweep "$tmpd/r-mixed.tsv" 2>/dev/null || true
reg "$tmpd/r-mixed.tsv" "$tmpd/pass.sh"
printf 'ZZ-SECOND\t§11.4.32-test\tgate\t%s\t-\ttest fixture\t-\n' "$tmpd/fail.sh" >> "$tmpd/r-mixed.tsv"
sweep "$tmpd/r-mixed.tsv" --json-out "$tmpd/v.json"
expect_eq "A12 mixed registry (1 pass, 1 fail) -> exit 1" "$RC" "1"
if [ -s "$tmpd/v.json" ]; then
    if grep -q '"result": "FAIL"' "$tmpd/v.json" && grep -q '"fail": 1' "$tmpd/v.json" && grep -q '"pass": 1' "$tmpd/v.json"; then
        ok "A12 JSON artifact records result=FAIL pass=1 fail=1"
    else
        bad "A12 JSON artifact does not match the run: $(tr -d '\n' < "$tmpd/v.json" | cut -c1-200)"
    fi
    if grep -q '"head": "' "$tmpd/v.json"; then ok "A12 JSON carries the swept HEAD identity"; else bad "A12 JSON lacks HEAD"; fi
else
    bad "A12 no JSON artifact written"
fi

# ── A13: every check gets a machine line (nothing silently dropped) ───────
n_machine="$(printf '%s\n' "$OUT" | grep -c '^SWEEP|')"
expect_eq "A13 one SWEEP| machine line per check" "$n_machine" "2"

# ── A14: a built-in audit's CONFIGURATION ERROR is BLIND, not SKIP ────────
printf 'check_id\trule\tkind\trunner\tpaired\tnotes\targs\nZZ-BUILTIN\t§11.4.32-test\tbuiltin\tconst053_gitignore\t-\tfixture\t-\n' > "$tmpd/r-builtin.tsv"
printf 'const053_gitignore\tsome/glob\tNOT-A-CLASS\tan unjustified class\n' > "$tmpd/bad-exceptions.tsv"
OUT="$(CRA_FILE_LIST="$tmpd/zz_paths" bash "$SWEEP" --root "$ROOT" --registry "$tmpd/r-builtin.tsv" \
        --exceptions "$tmpd/bad-exceptions.tsv" --quiet 2>&1)"
RC=$?
printf 'a.log\n' > "$tmpd/zz_paths"
OUT="$(CRA_FILE_LIST="$tmpd/zz_paths" bash "$SWEEP" --root "$ROOT" --registry "$tmpd/r-builtin.tsv" \
        --exceptions "$tmpd/bad-exceptions.tsv" --quiet 2>&1)"
RC=$?
expect_eq "A14 builtin config error (unknown reason_class) -> exit 2 (BLIND)" "$RC" "2"
case "$OUT" in *'CONFIG-ERROR'*) ok "A14 names the configuration error" ;; *) bad "A14 did not surface the config error" ;; esac

# ── A15: audit ids are a closed list ─────────────────────────────────────
if bash "$LIB" --list >/dev/null 2>&1; then ok "A15 --list works on the audit library"; else bad "A15 --list failed on the audit library"; fi
n_audits="$(bash "$LIB" --list | wc -l)"
expect_eq "A15 the library declares four built-in audits" "$n_audits" "4"
if bash "$LIB" zz_no_such_audit --root "$ROOT" >/dev/null 2>&1; then bad "A15 unknown audit id exited 0"; else ok "A15 unknown audit id refuses (non-zero)"; fi

printf '\nRESULT tests=%d failures=%d\n' "$total" "$fail"
[ "$fail" -eq 0 ] || exit 1
exit 0
