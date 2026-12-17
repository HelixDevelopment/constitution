#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_session_resumption_file_present_mutation_test.sh — §1.1 paired mutation test
# for CM-SESSION-RESUMPTION-FILE-PRESENT.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the gate is load-bearing (§1.1) rather than decoration: it PASSes a
# compliant resumption file, FAILs each CONDITION mutation (D43 — the mutation
# changes the property the gate asserts, never an artefact the gate merely
# reads), and does NOT reject a benign neighbour (the false-positive guard, so a
# gate that refuses everything cannot score here). All work happens in a
# disposable `mktemp -d` scratch tree; the real tree is never touched (§11.4.84).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   scripts/gates/cm_session_resumption_file_present_mutation_test.sh
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   stdout : one `ok N — …` per case, `FAIL …` per failure, final summary
#   exit   : 0 all cases behaved · 1 at least one case behaved wrongly
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, coreutils
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   gate: cm_session_resumption_file_present.sh · §1.1 · §11.4.201(1) (the
#   false-positive guard) · §11.4.115(F) (a guard that cannot fail mints nothing)
set -uo pipefail

GATE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
GATE="$GATE_DIR/cm_session_resumption_file_present.sh"
[ -x "$GATE" ] || { echo "FAIL setup — gate not executable: $GATE"; exit 1; }

pass=0; fail=0
ok()   { pass=$((pass+1)); echo "ok $pass — $1"; }
bad()  { fail=$((fail+1)); echo "FAIL — $1"; }

scratch=$(mktemp -d); trap 'rm -rf "${scratch:?}"' EXIT

# A compliant resumption file: real size, header stamp from today, so the
# freshness budget is satisfied without depending on any date literal.
mk_good() {
    local f="$1"
    mkdir -p "$(dirname "$f")"
    {
        printf '# CONTINUATION — resume point\n\n'
        printf '**Revision:** 7\n'
        printf '**Last modified:** %s\n\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
        for i in $(seq 1 12); do printf 'state line %s: measured with command X\n' "$i"; done
    } > "$f"
}

run() { # run <expected_rc> <label> <root>
    local want="$1" label="$2" root="$3" out rc
    out=$("$GATE" --root "$root" 2>&1); rc=$?
    if [ "$rc" -eq "$want" ]; then ok "$label (rc=$rc)"; else
        bad "$label — expected rc=$want, got rc=$rc"; printf '%s\n' "$out" | sed 's/^/    /'; fi
    printf '%s\n' "$out" >> "$scratch/last.out"
}

# 0. honest SKIP when the consumer declares no resumption file at all. The declaration is a guarded test seam
#    (honoured only under HELIX_TEST_MODE=1, §11.4.201(6)-(8)); the second line proves the guard is live.
HELIX_TEST_MODE=1 CM_RESUMPTION_FILE=- run 3 "SKIP when CM_RESUMPTION_FILE=- (disabled is never a PASS)" "."
CM_RESUMPTION_FILE=- run 0 "guard — an ambient CM_RESUMPTION_FILE without HELIX_TEST_MODE=1 is IGNORED (defaults used)" "."

# 1. golden-good: a compliant file PASSes.
t1="$scratch/t1"; mk_good "$t1/docs/CONTINUATION.md"
run 0 "golden-good — compliant resumption file" "$t1"

# 2. CONTROL NEEDLE: a benign neighbour file must NOT change the verdict.
#    A gate that rejects everything would FAIL here.
echo "unrelated" > "$t1/docs/NOTES.md"
run 0 "control needle — benign neighbour file does not trigger rejection" "$t1"

# 3. MUTATION — condition: presence.
t2="$scratch/t2"; mkdir -p "$t2/docs"
run 1 "mutation presence — resumption file absent" "$t2"

# 4. MUTATION — condition: the §11.4.44 revision header.
t3="$scratch/t3"; mk_good "$t3/docs/CONTINUATION.md"
sed -i '/^\*\*Revision:\*\*/d' "$t3/docs/CONTINUATION.md"
run 1 "mutation header — Revision line removed" "$t3"

# 5. MUTATION — condition: the freshness stamp (backdated well past the budget).
t4="$scratch/t4"; mk_good "$t4/docs/CONTINUATION.md"
sed -i "s|^\*\*Last modified:\*\*.*|**Last modified:** 2001-01-01T00:00:00Z|" "$t4/docs/CONTINUATION.md"
run 1 "mutation freshness — Last modified backdated past the budget" "$t4"

# 6. MUTATION — condition: the real-document floor.
t5="$scratch/t5"; mkdir -p "$t5/docs"; printf '**Revision:** 1\n**Last modified:** %s\nx\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$t5/docs/CONTINUATION.md"
HELIX_TEST_MODE=1 CM_RESUMPTION_MIN_BYTES=200 run 1 "mutation size — stub file below the real-document floor" "$t5"

# 7. MUTATION — condition: the tracked requirement (§11.4.215). Only decidable
#    inside a git work tree, so a throwaway repo is created here.
t6="$scratch/t6"; mk_good "$t6/docs/CONTINUATION.md"
( cd "$t6" && git init -q . && git -c user.email=t@t -c user.name=t add docs/CONTINUATION.md \
  && git -c user.email=t@t -c user.name=t commit -qm seed ) >/dev/null 2>&1
run 0 "golden-good — tracked file inside a git work tree" "$t6"
# now untrack it (git rm --cached) leaving the file on disk
( cd "$t6" && git rm -q --cached docs/CONTINUATION.md ) >/dev/null 2>&1
run 1 "mutation tracked — file present but not tracked" "$t6"

# 8. Restore-to-PASS: the gate re-evaluates live, it is not stuck on a verdict.
mk_good "$t3/docs/CONTINUATION.md"
run 0 "restore — header restored, gate PASSes again" "$t3"

echo "-----"
echo "mutation test: ${pass} passed, ${fail} failed"
[ "$fail" -eq 0 ] || exit 1
exit 0
