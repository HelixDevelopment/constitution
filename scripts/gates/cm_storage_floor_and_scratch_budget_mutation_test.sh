#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# Purpose:  §1.1 PAIRED MUTATION TEST for scripts/gates/cm_storage_floor_and_scratch_budget.sh
#           (§12.9 / CM-STORAGE-FLOOR-AND-SCRATCH-BUDGET).
#
#           A gate nobody has watched fail is indistinguishable from a gate that cannot fail. This test
#           watches it fail, once per violation class, and watches it pass on the golden-good tree.
#
#           The stub case is the important structural one: it replaces the mechanism with a STUB THAT
#           ALWAYS RETURNS 0. A presence-only gate would still pass on that stub — the tree has the file,
#           it parses, the §12.9 text is there — while enforcing nothing at all (§11.4.108 layer 3).
#
#           The M1..M8 cases are the mutations an independent adversarial review wrote against the
#           PREVIOUS gate (review 2026-12-04). All eight SURVIVED that gate; each is applied here to a
#           copy of the real library and must now be KILLED by one of the gate's behavioural probes.
#             M1  storage_preflight -> return 0            (the documented seam enforces nothing)
#             M2  storage_check_no_clone CANDIDATE branch -> return OK
#             M3  _storage_is_clone_root stops seeing a .git DIRECTORY (a full clone)
#             M4  a violation reported as code 2 instead of the documented 1
#             M5  the library's own documented `if ! clones=$(...)` pre-flight bug re-introduced
#             M6  the STORAGE_FLOOR_PCT floor collapses to 0 (percentage enforcement gone)
#             M7  "treat 3 as satisfied" in check_floor / check_budget (§12.9's own mandated mutation)
#             M8  §12.9's mandated "delete the pre-write floor check" inside preflight
#           Plus the regressions the assigned fixes could silently reintroduce:
#             M-B1 the gate stops PINNING the documented consumer env (ambient STORAGE_SCRATCH_SCAN_DEPTH
#                  re-defines the fixture) — the ambient-env case must flip to a false FAIL
#             M-B2 storage_check_no_clone folds "the scan could not complete" (3) into "clean" (0)
#             M-B3 storage_dir_bytes accepts a PARTIAL du (stdout-only, exit status discarded)
#             M-B6 the canon block-start count swallows grep's exit 2 ("could not read" -> "duplicated")
#
#           Anchors are matched VERBATIM (no escape interpretation), so a UTF-8 anchor such as an em
#           dash cannot be silently mangled: use $'...' where the anchor needs a real newline, and write
#           a literal backslash as \\ inside $'...'. A missing anchor fails the case, never passes it.
#
# Usage:    bash scripts/gates/cm_storage_floor_and_scratch_budget_mutation_test.sh [--quiet]
# Inputs:   scripts/gates/cm_storage_floor_and_scratch_budget.sh (the gate under test) and
#           scripts/lib/storage_budget.sh (copied into each fixture; the real tree is never modified)
# Outputs:  one PASS/FAIL/SKIP line per case; exit 0 iff every case behaved as required
# Side-effects: fixtures live in a mktemp -d removed by a trap; the repository is never touched
# Dependencies: bash, mktemp, coreutils, grep, python3 (exact-text mutation of a copied file)
# Cross-references: docs/scripts/storage_budget.md, §12.9, §1.1, §11.4.201, §11.4.108, §11.4.227(A)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
CONST="$(cd "$HERE/../.." && pwd -P)"
GATE="$HERE/cm_storage_floor_and_scratch_budget.sh"
LIB_SRC="$CONST/scripts/lib/storage_budget.sh"
GUIDE_SRC="$CONST/docs/scripts/storage_budget.md"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1

[ -f "$GATE" ] || { printf 'FATAL: gate not found at %s\n' "$GATE"; exit 1; }
[ -f "$LIB_SRC" ] || { printf 'FATAL: library not found at %s\n' "$LIB_SRC"; exit 1; }
W="$(mktemp -d "${TMPDIR:-/tmp}/storage-budget-mut.XXXXXX")" || exit 1
trap 'rm -rf "${W:?}"' EXIT

PASS=0; FAIL=0; SKIP=0
ok()  { PASS=$((PASS + 1)); [ "$QUIET" -eq 1 ] || printf 'PASS %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }
skip(){ SKIP=$((SKIP + 1)); printf 'SKIP %s\n' "$1"; }

# fixture <name> — a minimal root carrying the three things the gate looks for. The library is a COPY,
# so a mutation never touches the repository the test is running from.
fixture() {
    local d="$W/$1"
    mkdir -p "$d/scripts/lib" "$d/docs/scripts"
    printf '# Constitution\n\n### §12.9 Free-space floor\n\nBody.\n' >"$d/Constitution.md"
    cp "$LIB_SRC" "$d/scripts/lib/storage_budget.sh"
    cp "$GUIDE_SRC" "$d/docs/scripts/storage_budget.md"
    printf '%s' "$d"
}

# mutate <file> <old> <new> — one exact VERBATIM replacement, refusing to "succeed" when the anchor is
# absent (a mutation that does not apply is a green that proves nothing). The anchors are the fix sites
# themselves, so a fix silently reverted also breaks this meta-test.
mutate() {
    python3 -I - "$1" "$2" "$3" <<'PY'
import sys
path, old, new = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(path, encoding='utf-8').read()
n = s.count(old)
if n != 1:
    sys.stderr.write("MUTANT-NOT-APPLIED: anchor found %d times in %s: %r\n" % (n, path, old[:70]))
    sys.exit(3)
open(path, 'w', encoding='utf-8').write(s.replace(old, new, 1))
PY
    local rc=$?
    [ "$rc" -eq 0 ] || bad "mutation could not be applied to $(basename "$1") (see MUTANT-NOT-APPLIED above)"
    return "$rc"
}

expect() { # <want-rc> <label> <root>
    local want="$1" label="$2" root="$3" rc
    bash "$GATE" --root "$root" --quiet >/dev/null 2>&1; rc=$?
    if [ "$rc" = "$want" ]; then ok "$label (exit $rc)"; else bad "$label (expected exit $want, got $rc)"; fi
}

expect_env() { # <want-rc> <label> <root> <env-var> <env-value>
    local want="$1" label="$2" root="$3" var="$4" val="$5" rc
    env "$var=$val" bash "$GATE" --root "$root" --quiet >/dev/null 2>&1; rc=$?
    if [ "$rc" = "$want" ]; then ok "$label (exit $rc)"; else bad "$label (expected exit $want, got $rc)"; fi
}

gate_copy() { # <name> -> path to a mutable copy of the gate
    local p="$W/gate-$1.sh"
    cp "$GATE" "$p"
    printf '%s' "$p"
}

expect_gate() { # <want-rc> <label> <gate-path> <root> [env-var env-value]
    local want="$1" label="$2" g="$3" root="$4" rc
    if [ "$#" -ge 6 ]; then
        env "$5=$6" bash "$g" --root "$root" --quiet >/dev/null 2>&1; rc=$?
    else
        bash "$g" --root "$root" --quiet >/dev/null 2>&1; rc=$?
    fi
    if [ "$rc" = "$want" ]; then ok "$label (exit $rc)"; else bad "$label (expected exit $want, got $rc)"; fi
}

echo "======================================================================"
echo "§1.1 paired-mutation meta-test for CM-STORAGE-FLOOR-AND-SCRATCH-BUDGET"

# ---------------------------------------------------------------- golden good
bash "$GATE" --quiet >/dev/null 2>&1 && ok "golden-GOOD: the real repository passes" || bad "golden-GOOD: the real repository FAILED the gate"
D="$(fixture clean-copy)"; expect 0 "golden-GOOD: a fixture carrying the real library passes" "$D"

# ------------------------------------------------------- structural mutations
D="$(fixture no-block)"; printf '# Constitution\n\nNo anchor here.\n' >"$D/Constitution.md"
expect 1 "mutation killed: §12.9 normative block removed" "$D"

D="$(fixture dup-block)"; printf '\n### §12.9 Again\n' >>"$D/Constitution.md"
expect 1 "mutation killed: §12.9 block duplicated" "$D"

D="$(fixture stub-lib)"
cat >"$D/scripts/lib/storage_budget.sh" <<'STUB'
#!/usr/bin/env bash
# a library that exists, parses, and enforces NOTHING
STORAGE_OK=0; STORAGE_FAIL=1; STORAGE_USAGE=2; STORAGE_UNKNOWN=3
storage_check_floor() { return 0; }
storage_check_budget() { return 0; }
storage_check_no_clone() { return 0; }
storage_preflight() { return 0; }
storage_floor_bytes() { printf '0\n'; }
storage_dir_bytes() { printf '0\n'; }
STUB
expect 1 "mutation killed: mechanism replaced by an always-return-0 stub" "$D"

D="$(fixture no-guide)"; rm -f "$D/docs/scripts/storage_budget.md"
expect 1 "mutation killed: companion guide removed" "$D"

D="$(fixture no-lib)"; rm -f "$D/scripts/lib/storage_budget.sh"
expect 1 "mutation killed: mechanism file removed" "$D"

D="$(fixture unreadable-canon)"; chmod 000 "$D/Constitution.md"
if [ "$(id -u)" -eq 0 ]; then
    skip "B6 unreadable-canon UNOBSERVABLE (honest, §11.4.3): euid 0 ignores permissions, so the file stays readable"
else
    expect 2 "mutation killed (B6): an UNREADABLE canon is a configuration error (2), never a 'duplicated' claim" "$D"
fi
chmod 644 "$D/Constitution.md"

D="$(fixture unreadable-lib)"; chmod 000 "$D/scripts/lib/storage_budget.sh"
expect 1 "mutation killed: an unreadable mechanism FAILs (it cannot be parsed)" "$D"
chmod 644 "$D/scripts/lib/storage_budget.sh"

# --------------------------------------- reviewer mutations M1..M8 (all survived the old gate)
D="$(fixture m1)"; mutate "$D/scripts/lib/storage_budget.sh" 'storage_preflight() {' $'storage_preflight() {\n    return 0'
expect 1 "M1 killed: storage_preflight -> return 0 (the seam enforces nothing)" "$D"

D="$(fixture m2)"; mutate "$D/scripts/lib/storage_budget.sh" $'    if [ "$#" -gt 0 ]; then\n        for p in "$@"; do' $'    if [ "$#" -gt 0 ]; then\n        return "$STORAGE_OK"\n        for p in "$@"; do'
expect 1 "M2 killed: the CANDIDATE branch of storage_check_no_clone answers OK" "$D"

D="$(fixture m3)"; mutate "$D/scripts/lib/storage_budget.sh" '    [ -d "$d/.git" ] && return 0' '    : # a full clone (.git DIRECTORY) is no longer detected'
expect 1 "M3 killed: a full clone (.git directory) is invisible to the candidate check" "$D"

D="$(fixture m4)"
mutate "$D/scripts/lib/storage_budget.sh" $'short by $(( floor - free )) bytes"\n        return "$STORAGE_FAIL"' $'short by $(( floor - free )) bytes"\n        return "$STORAGE_USAGE"'
mutate "$D/scripts/lib/storage_budget.sh" $'over by $(( used - cap )) bytes"\n        return "$STORAGE_FAIL"' $'over by $(( used - cap )) bytes"\n        return "$STORAGE_USAGE"'
expect 1 "M4 killed: a violation reported as code 2 instead of the documented 1" "$D"

D="$(fixture m5)"; mutate "$D/scripts/lib/storage_budget.sh" '        clones="$( storage_check_no_clone "$scratch" )"; rc=$?' '        if ! clones="$( storage_check_no_clone "$scratch" )"; then rc=$?'
expect 1 "M5 killed: the documented 'if ! clones=\$(...)' pre-flight bug re-introduced" "$D"

D="$(fixture m6)"; mutate "$D/scripts/lib/storage_budget.sh" $'printf \'%s\\n\' "$(( total * pct / 100 ))"' $'printf \'%s\\n\' 0'
expect 1 "M6 killed: the STORAGE_FLOOR_PCT floor collapses to 0" "$D"

D="$(fixture m7)"
mutate "$D/scripts/lib/storage_budget.sh" $'    free="$( storage_free_bytes "$path" )"; rc=$?\n    [ "$rc" -eq 0 ] || return "$rc"' $'    free="$( storage_free_bytes "$path" )"; rc=$?\n    [ "$rc" -eq 0 ] || return 0'
mutate "$D/scripts/lib/storage_budget.sh" $'    used="$( storage_dir_bytes "$dir" )"; rc=$?\n    [ "$rc" -eq 0 ] || return "$rc"' $'    used="$( storage_dir_bytes "$dir" )"; rc=$?\n    [ "$rc" -eq 0 ] || return 0'
expect 1 "M7 killed: 'cannot determine' (3) treated as satisfied in check_floor / check_budget" "$D"

D="$(fixture m8)"; mutate "$D/scripts/lib/storage_budget.sh" $'    floor="$( storage_floor_bytes "$vol" )"; rc=$?\n    [ "$rc" -eq 0 ] || { _storage_diag "storage_preflight: no usable free-space floor for \'$vol\'"; return "$rc"; }' '    floor=0'
expect 1 "M8 killed: the pre-write floor check deleted from preflight" "$D"

# M-B4: the pre-flight BUDGET arm deleted — a scratch area over its budget would pass the seam that
# §12.9 calls the pre-write check, so the gate must observe the refusal disappear.
D="$(fixture m-b4)"; mutate "$D/scripts/lib/storage_budget.sh" $'    if [ -n "$scratch" ] && [ -n "$budget" ] && [ "$used" -gt "$budget" ]; then\n        _storage_diag "scratch byte budget EXCEEDED for \'$scratch\': used=$used bytes, budget=$budget bytes"\n        result="VIOLATED-BUDGET"\n    fi' '    :'
expect 1 "M-B4 killed: the pre-flight budget arm deleted (an over-budget scratch would pass preflight)" "$D"

# ------------------------------------- regressions of the assigned fixes
D="$(fixture m-b2)"; mutate "$D/scripts/lib/storage_budget.sh" $'        if [ "$src" -ne 0 ]; then\n            _storage_diag "storage_check_no_clone: find could not complete the scan of \'$root\' (find exit $src) — cannot determine whether a clone lives there"\n            return "$STORAGE_UNKNOWN"\n        fi' '        :'
if [ "$(id -u)" -eq 0 ]; then
    skip "M-B2 UNOBSERVABLE (honest, §11.4.3): euid 0 ignores permissions, so no unreadable subtree can be built"
else
    expect 1 "M-B2 killed: the clone scan folds 'could not complete' (3) into 'clean' (0)" "$D"
fi

D="$(fixture m-b3)"
mutate "$D/scripts/lib/storage_budget.sh" '    if [ "$rc" -ne 0 ] && [ -n "$raw" ]; then' '    if false; then'
mutate "$D/scripts/lib/storage_budget.sh" $'    raw="$( du -sk -- "$dir" 2>/dev/null )"; rc=$?\n    if [ "$rc" -ne 0 ]; then' $'    raw="$( du -sk -- "$dir" 2>/dev/null )"; rc=$?\n    if false; then'
expect 1 "M-B3 killed: a PARTIAL du (partial stdout accepted as a total) reads as within budget" "$D"

# B1: the gate's own env pinning is load-bearing — with the pinning stripped, an ambient consumer
# STORAGE_SCRATCH_SCAN_DEPTH=0 re-defines the clone fixture and the gate false-FAILs a clean tree.
D="$(fixture b1-ambient)"
expect_env 0 "B1 golden-FALSE: an ambient STORAGE_SCRATCH_SCAN_DEPTH=0 does NOT change the verdict" "$D" STORAGE_SCRATCH_SCAN_DEPTH 0
expect_env 0 "B1 golden-FALSE: an ambient STORAGE_SCRATCH_SCAN_DEPTH=1 does NOT change the verdict" "$D" STORAGE_SCRATCH_SCAN_DEPTH 1
G="$(gate_copy b1)"
mutate "$G" $'        env -u STORAGE_FLOOR_MIN_BYTES -u STORAGE_FLOOR_PCT -u STORAGE_SCRATCH_SCAN_DEPTH \\\n            -u STORAGE_SCRATCH_MAX_BYTES -u STORAGE_VERBOSE \\\n            bash -c ". \'$LIB\' >/dev/null 2>&1; $script" >/dev/null 2>&1' $'        env bash -c ". \'$LIB\' >/dev/null 2>&1; $script" >/dev/null 2>&1'
expect_gate 1 "M-B1 killed: with the env pinning stripped, ambient depth=0 false-FAILs the clean tree" "$G" "$D" STORAGE_SCRATCH_SCAN_DEPTH 0

# B6: the unreadable-canon path is load-bearing — with the readability guard removed and grep's exit 2
# swallowed again, an unreadable canon is misreported instead of exiting 2.
D="$(fixture b6-body)"; chmod 000 "$D/Constitution.md"
if [ "$(id -u)" -eq 0 ]; then
    skip "M-B6 UNOBSERVABLE (honest, §11.4.3): euid 0 ignores permissions, so the canon stays readable"
else
    G="$(gate_copy b6)"
    mutate "$G" $'[ -r "$CANON" ] || { printf \'cm_storage_floor_and_scratch_budget: CONFIGURATION — Constitution.md under %s exists but cannot be read\\n\' "$ROOT" >&2; exit 2; }' ':'
    mutate "$G" 'n_block="$(grep -cE -- "$BLOCK_RE" "$CANON" 2>/dev/null)"; grep_rc=$?' 'n_block="$(grep -cE -- "$BLOCK_RE" "$CANON" 2>/dev/null || true)"; grep_rc=0'
    expect_gate 1 "M-B6 killed: with the grep-status handling removed, an unreadable canon is misreported (1, not 2)" "$G" "$D"
fi
chmod 644 "$D/Constitution.md"

# F5/F6 (review hdr_s4): the percentage-floor overflow bound is 2^63/pct for the declared percentage, not the worst case of 99. A df shim reporting a
# 1e17-byte volume (above 2^63/99, below 2^63/5) must give the exact floor 5e15 and the gate must PASS; with the library bound back at 2^63/99 the library
# refuses that volume while the gate's oracle expects a value, so the gate FAILs.
SHIM="$W/dfshim"; mkdir -p "$SHIM"
printf '#!/bin/sh\nfor a in "$@"; do case "$a" in --output=size) echo Size; echo 100000000000000000; exit 0;; esac; done\nexec /usr/bin/df "$@"\n' >"$SHIM/df"; chmod +x "$SHIM/df"
D="$(fixture f5-big)"
expect_env 0 "F5 golden-FALSE: a 1e17-byte volume with a 5% floor gives the exact floor, no false FAIL" "$D" PATH "$SHIM:$PATH"
D="$(fixture f5-mut)"
mutate "$D/scripts/lib/storage_budget.sh" '9223372036854775807 / pct ))' '9223372036854775807 / 99 ))'
expect_env 1 "M-F5 killed: with the library bound back at 2^63/99, a 1e17-byte volume false-FAILs the oracle" "$D" PATH "$SHIM:$PATH"

printf 'total: PASS=%s FAIL=%s SKIP=%s\n' "$PASS" "$FAIL" "$SKIP"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
