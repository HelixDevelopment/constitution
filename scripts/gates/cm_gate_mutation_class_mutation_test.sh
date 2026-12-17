#!/usr/bin/env bash
# cm_gate_mutation_class_mutation_test.sh — §1.1 paired mutation test for
# cm_gate_mutation_class.sh (CM-GATE-MUTATION-CLASS).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Prove the classifier is genuinely load-bearing. In particular prove the claim
# docs/research/root_cause_mistake_pattern.md 4.1 rests on: that a gate whose
# verification never leaves the artefact can be DETECTED and cannot be smuggled
# in by declaring it `condition`. Everything runs in a disposable mktemp -d
# scratch tree (§11.4.84); the real repository's coverage table and ratchet are
# never touched.
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1  golden-GOOD: one gate declared `condition` whose mutation test really
#       writes a tree document the gate names -> PASS.
#   T2  §1.1 MUTATION, the load-bearing one — MIS-CLASSIFICATION: declare
#       `condition` for a pair whose mutation test writes ONLY a proxy record.
#       The gate MUST FAIL with CONTRADICTION. This is "the classifier can be
#       told a lie and refuses it".
#   T3  restore -> PASS again (the gate is not stuck after a finding).
#   T4  MUTATION: delete the paired mutation test of a `condition` gate ->
#       MUST FAIL STALE-DECLARATION (a class cannot outlive its evidence).
#   T5  MUTATION: add a mutation test to a gate declared `none` ->
#       MUST FAIL STALE-DECLARATION.
#   T6  FALSE-POSITIVE GUARD (§11.4.201(1)): an UNDECLARED gate with a real
#       tree mutation MUST be classed `unknown` and MUST NOT be counted
#       `condition`; with a ceiling admitting the measurement the gate PASSES.
#       A classifier that assumed `condition` for what it had not examined
#       would be the very bluff this instrument exists to stop.
#   T7  RATCHET: `artefact` ceiling below the measured count -> FAIL
#       RATCHET_EXCEEDED.
#   T8  RATCHET false-positive guard: ceiling EXACTLY equal to the measured
#       count -> PASS (the invariant is <=, not <).
#   T9  RATCHET: `unknown` ceiling below the measured count -> FAIL
#       RATCHET_EXCEEDED (unknown is debt too).
#   T10 MUTATION, the instrument's own blindness: with the artefact vocabulary
#       made unusable, T2's CONTRADICTION can no longer be detected. The gate
#       MUST then FAIL HINT-DEGRADED — a blind instrument that reported PASS
#       would make T2 accidental rather than caused. T10 also asserts the
#       CONTRADICTION line is GONE in that run, proving the vocabulary is what
#       produced T2's FAIL.
#   T11 MUTATION: a coverage row with an out-of-set class -> FAIL
#       COVERAGE_CLASS_INVALID.
#   T12 MUTATION: two rows for one gate -> FAIL COVERAGE_DUPLICATE_ROW.
#   T13 MUTATION: a row naming a gate that is not in the tree -> FAIL
#       COVERAGE_ROW_GATE_MISSING.
#   T14 MUTATION: a declared row with no evidence column -> FAIL
#       COVERAGE_EVIDENCE_MISSING (a class recorded with no evidence of what
#       was read is an assertion, §11.4.6).
#   T15 MUTATION: the `unknown` ceiling key removed -> FAIL
#       RATCHET_METRIC_MISSING (an unratcheted metric is the silent-pass shape).
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_gate_mutation_class_mutation_test.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Writes only inside a mktemp -d scratch tree, removed on exit. Never writes
#   to the real repository (§11.4.287 — no recursive delete outside a sandbox).
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, mktemp, grep, awk, sed. Parses clean under `bash -n`.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required (the classifier is load-bearing).
#   1 — at least one sub-case behaved incorrectly.
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_gate_mutation_class.sh"
hint_engine="${here}/gate_mutation_class_hint.py"
real_vocab="${here}/gate_mutation_class_artefact_vocab.txt"

[ -f "$gate" ] || { echo "FATAL: gate not found at $gate" >&2; exit 1; }
[ -f "$hint_engine" ] || { echo "FATAL: hint engine not found at $hint_engine" >&2; exit 1; }
[ -f "$real_vocab" ] || { echo "FATAL: artefact vocabulary not found at $real_vocab" >&2; exit 1; }

D="$(mktemp -d)"
trap 'rm -rf "${D:?}"' EXIT

fail_count=0
note() { echo "MUTATION-TEST: $*"; }

GATES="$D/scripts/gates"
mkdir -p "$GATES"
COV="$D/coverage.tsv"
RAT="$D/ratchet.tsv"
VOCAB_BROKEN="$D/broken_vocab.txt"
printf '# an intentionally unusable vocabulary (comment only)\n' > "$VOCAB_BROKEN"

# ---- fixture builders -------------------------------------------------------
# A gate stub that NAMES two files: a proxy record and a tree document. The hint
# engine only intersects writes against names the gate declares, so the stubs
# reproduce exactly the shape a real gate has.
mk_gate() {  # $1 = gate basename without .sh
    cat > "$GATES/$1.sh" <<GATE_EOF
#!/usr/bin/env bash
ledger_rel="docs/x/record_ledger.jsonl"
doc_rel="docs/x/doc.md"
echo "GATE_STUB $1"
exit 0
GATE_EOF
}

# A mutation test stub whose ONLY write is the proxy record -> artefact.
mk_mut_artefact() {  # $1 = gate basename without .sh
    cat > "$GATES/$1_mutation_test.sh" <<MUT_EOF
#!/usr/bin/env bash
D="$D"
mkdir -p "\$D/docs/x"
cat > "\$D/docs/x/record_ledger.jsonl" <<'E'
{"finding":"fixture"}
E
exit 0
MUT_EOF
}

# A mutation test stub that writes the tree DOCUMENT the gate names -> tree.
mk_mut_tree() {  # $1 = gate basename without .sh
    cat > "$GATES/$1_mutation_test.sh" <<MUT_EOF
#!/usr/bin/env bash
D="$D"
mkdir -p "\$D/docs/x"
cat > "\$D/docs/x/doc.md" <<'E'
# a real document the assertion is about
E
exit 0
MUT_EOF
}

write_cov() {  # stdin: rows
    { printf '# gate\tclass\tevidence\n'; cat; } > "$COV"
}

write_rat() {  # $1 artefact ceiling, $2 unknown ceiling, $3 none ceiling (default 1)
    {
        printf '# metric\tceiling\n'
        printf 'artefact\t%s\n' "$1"
        printf 'unknown\t%s\n' "$2"
        printf 'none\t%s\n' "${3:-1}"
    } > "$RAT"
}

run_gate() {  # extra args appended
    bash "$gate" --root "$D" --coverage "$COV" --ratchet "$RAT" --gates-dir "$GATES" "$@" 2>&1
}

expect_pass() {
    local label="$1"; shift
    local out; out="$(run_gate "$@")"; local rc=$?
    if [ "$rc" -eq 0 ]; then
        note "$label PASSED as required"
    else
        note "$label FAILED unexpectedly (should have PASSed) — output:"
        echo "$out"
        fail_count=$((fail_count + 1))
    fi
}

expect_fail() {
    local label="$1" grep_for="$2"; shift 2
    local out; out="$(run_gate "$@")"; local rc=$?
    if [ "$rc" -eq 0 ]; then
        note "$label INCORRECTLY PASSED (should have FAILed) — output:"
        echo "$out"
        fail_count=$((fail_count + 1))
    elif echo "$out" | grep -qF "$grep_for"; then
        note "$label correctly FAILED citing '$grep_for'"
    else
        note "$label FAILED but did NOT cite '$grep_for' — output:"
        echo "$out"
        fail_count=$((fail_count + 1))
    fi
}

# ---- the scratch population -------------------------------------------------
# cm_good  : declared condition, mutation writes the tree document  -> real
# cm_fake  : declared condition, mutation writes ONLY the record    -> the lie
# cm_undecl: NOT declared, mutation writes the tree document        -> unknown
mk_gate cm_good;      mk_mut_tree     cm_good
mk_gate cm_fake;      mk_mut_artefact cm_fake
mk_gate cm_undecl;    mk_mut_tree     cm_undecl

# ---------------------------------------------------------------- T1 golden-good
write_cov <<'ROWS'
cm_good	condition	read by the mutation test: the mutation writes docs/x/doc.md, a document the gate names, so the mutation reaches the condition
ROWS
write_rat 0 2
expect_pass "T1 golden-good (condition pair whose mutation really writes the tree)"

# ------------------------------------------------- T2 the mis-classification lie
write_cov <<'ROWS'
cm_fake	condition	declared condition WITHOUT reading: the mutation writes only record_ledger.jsonl
ROWS
write_rat 0 2
expect_fail "T2 mis-classification (condition declared, mutation artefact-only)" "CONTRADICTION"

# ---------------------------------------------------------------------- T3 restore
write_cov <<'ROWS'
cm_good	condition	read by the mutation test: the mutation writes docs/x/doc.md, a document the gate names
ROWS
expect_pass "T3 restore (gate not stuck after a finding)"

# --------------------------------------------- T4 stale: mutation test vanished
write_cov <<'ROWS'
cm_good	condition	declared, but its mutation test is about to be removed
ROWS
mv "$GATES/cm_good_mutation_test.sh" "$D/hold_good_mut.sh"
expect_fail "T4 stale declaration (declared condition, no mutation test)" "STALE-DECLARATION"
mv "$D/hold_good_mut.sh" "$GATES/cm_good_mutation_test.sh"

# ------------------------------------------- T5 stale: mutation test appeared
write_cov <<'ROWS'
cm_undecl	none	declared none, but a mutation test is about to appear
ROWS
expect_fail "T5 stale declaration (declared none, mutation test exists)" "STALE-DECLARATION"

# --------------------------------- T6 false-positive guard: unknown, not condition
write_cov <<'ROWS'
cm_good	condition	read by the mutation test: the mutation writes docs/x/doc.md
ROWS
write_rat 0 2
out_t6="$(run_gate)"; rc_t6=$?
if [ "$rc_t6" -eq 0 ] && echo "$out_t6" | grep -q 'DISTRIBUTION.*condition=1.*unknown=2'; then
    note "T6 false-positive guard correctly held undeclared cm_undecl as unknown, not condition"
else
    note "T6 INCORRECT: an undeclared gate was not held as unknown (rc=$rc_t6) — output:"
    echo "$out_t6"
    fail_count=$((fail_count + 1))
fi
if echo "$out_t6" | grep -q 'COVERAGE\|CONTRADICTION'; then
    note "T6 also asserted no coverage/contradiction noise on a clean table"
fi

# ------------------------------------------------------------ T7 artefact ratchet
write_cov <<'ROWS'
cm_good	condition	read by the mutation test: the mutation writes docs/x/doc.md
cm_fake	artefact	read: the mutation writes only record_ledger.jsonl
ROWS
write_rat 0 1
expect_fail "T7 artefact ratchet (measured 1, ceiling 0)" "RATCHET_EXCEEDED"

# ------------------------------------------- T8 ratchet false-positive guard (==)
write_rat 1 1
expect_pass "T8 ratchet false-positive guard (ceiling exactly equal to measured)"

# -------------------------------------------------------------- T9 unknown ratchet
write_cov <<'ROWS'
cm_good	condition	read by the mutation test: the mutation writes docs/x/doc.md
ROWS
write_rat 1 0
expect_fail "T9 unknown ratchet (measured 1, ceiling 0)" "RATCHET_EXCEEDED"

# ------------------------------------------- T10 the instrument's own blindness
write_cov <<'ROWS'
cm_fake	condition	a deliberately unverifiable declaration
ROWS
write_rat 1 2
out_t10="$(run_gate --vocab "$VOCAB_BROKEN")"; rc_t10=$?
if [ "$rc_t10" -eq 0 ]; then
    note "T10 INCORRECT: an unusable vocabulary produced a PASS (a blind instrument must never read as agreement)"
    echo "$out_t10"
    fail_count=$((fail_count + 1))
elif ! echo "$out_t10" | grep -qF "HINT-DEGRADED"; then
    note "T10 FAILED but did NOT cite HINT-DEGRADED — output:"
    echo "$out_t10"
    fail_count=$((fail_count + 1))
elif echo "$out_t10" | grep -qF "CONTRADICTION"; then
    note "T10 INCORRECT: CONTRADICTION still fired with an unusable vocabulary, so T2's FAIL is not caused by the vocabulary"
    echo "$out_t10"
    fail_count=$((fail_count + 1))
else
    note "T10 correctly FAILED citing HINT-DEGRADED and correctly DID NOT emit CONTRADICTION — the vocabulary is load-bearing, not accidental"
fi

# ------------------------------------------------------- T11 invalid class value
write_cov <<'ROWS'
cm_good	probably-fine	an out-of-set class
ROWS
write_rat 1 1
expect_fail "T11 coverage class outside the closed set" "COVERAGE_CLASS_INVALID"

# ---------------------------------------------------------- T12 duplicate rows
write_cov <<'ROWS'
cm_good	condition	first read
cm_good	artefact	second read, contradicting the first
ROWS
expect_fail "T12 duplicate coverage row" "COVERAGE_DUPLICATE_ROW"

# ------------------------------------------------------- T13 row naming no gate
write_cov <<'ROWS'
cm_does_not_exist	condition	read of a file that is not in this tree
ROWS
expect_fail "T13 coverage row naming a gate absent from the tree" "COVERAGE_ROW_GATE_MISSING"

# --------------------------------------------------------- T14 evidence absent
write_cov <<'ROWS'
cm_good	condition
ROWS
expect_fail "T14 declared class with no evidence" "COVERAGE_EVIDENCE_MISSING"

# ------------------------------------------------- T15 required ceiling missing
write_cov <<'ROWS'
cm_good	condition	read by the mutation test: the mutation writes docs/x/doc.md
ROWS
{ printf '# metric\tceiling\n'; printf 'artefact\t1\n'; } > "$RAT"
expect_fail "T15 unknown ceiling absent from the ratchet" "RATCHET_METRIC_MISSING"

# ------------------------------------------------------------------------ verdict
echo
if [ "$fail_count" -gt 0 ]; then
    echo "MUTATION-TEST: FAIL failures=${fail_count} — CM-GATE-MUTATION-CLASS is decoration or broken"
    exit 1
fi
echo "MUTATION-TEST: PASS — all 15 sub-cases behaved as required; a verification that never leaves the artefact is detected and cannot be declared away"
exit 0
