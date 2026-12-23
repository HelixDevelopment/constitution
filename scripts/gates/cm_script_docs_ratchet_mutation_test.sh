#!/usr/bin/env bash
# cm_script_docs_ratchet_mutation_test.sh — §1.1 paired mutation test for
# cm_script_docs_ratchet.sh (CM-SCRIPT-DOCS-RATCHET, §11.4.18).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Proves the §11.4.18 script-documentation ratchet is genuinely LOAD-BEARING
# (§1.1) in BOTH directions, and that a census which cannot run is BLIND rather
# than clean (§11.4.201(6)):
#   * adding an undocumented script raises the measured debt above the checked-in
#     ceiling and MUST FAIL the gate;
#   * adding a FULLY DOCUMENTED script MUST NOT fail it — a ratchet that punishes
#     a new, properly documented script is a §11.4.201(1) false-positive refusal,
#     and it would make the repo's own §11.4.18 discipline unprofitable;
#   * PAYING the debt (documenting a script) MUST PASS and report the count as
#     DOWN, so the gain can be locked in by lowering the ceiling;
#   * a census that cannot run — missing tree, empty tree, unreadable root, a
#     control needle the enumeration never saw — MUST report BLIND (exit 2), and
#     a missing/malformed/inconsistent baseline MUST NOT read as PASS.
#
# Every case runs in a disposable `mktemp -d` scratch project (§11.4.84); the
# real tree is never touched, and the gate is exercised through its real CLI
# (no mocking, §11.4.289).
#
# ── Sub-cases ────────────────────────────────────────────────────────────────
#   T1  golden-GOOD — live debt equals the checked-in ceiling -> PASS, rc 0.
#   T2  MUTATION — a new undocumented script lands in a ratcheted directory ->
#       FAIL rc 1 citing reason=RATCHET_EXCEEDED (the debt GREW).
#   T3  restore -> PASS again (the gate is not stuck after a failure).
#   T4  FALSE-POSITIVE GUARD — a new script that carries BOTH its in-source
#       block and its guide -> PASS (documented work is never punished).
#   T5  MUTATION — an undocumented script in a directory the baseline never
#       ratcheted -> FAIL citing dir:<new> with the implicit ceiling 0.
#   T6  PAYMENT — the pre-existing debt is documented (guide + header) -> PASS
#       and the summary reports the count DOWN from the ceiling.
#   T7  restore (debt paid back into the baseline shape) -> PASS.
#   T8  BLIND — `scripts/` absent -> rc 2, never PASS.
#   T9  BLIND — `scripts/` present but EMPTY (the instrument saw nothing) ->
#       rc 2, never PASS (§11.4.201(6)).
#   T10 BLIND — the project root itself does not exist -> rc 2.
#   T11 BLIND — the control needle exists under the root but the enumeration
#       never saw it (a non-script file passed as --needle) -> rc 2.
#   T12 FAIL — the baseline file is missing -> rc 1 (a hard FAIL, never a
#       silent "no ceiling, therefore fine").
#   T13 BLIND — the baseline holds a non-numeric ceiling -> rc 2.
#   T14 FAIL — the per-directory ceilings do not sum to TOTAL (an internally
#       inconsistent baseline can hide debt) -> rc 1.
#   T17 FALSE-POSITIVE GUARD — a Python module whose docstring carries a string
#       PREFIX (`r"""`) is DOCUMENTED: its in-source block is counted through the
#       prefix, so a prefixed module with its guide is not debt -> PASS. Reverting
#       the prefix strip makes this case FAIL (measured 2026-12-06: the tree has
#       exactly one such file, `scripts/constitution_ext/ext_yaml.py`, and it is
#       documented in 23 header lines that the census read as ZERO).
#   T18 FALSE-POSITIVE GUARD — a dot-prefixed basename under `scripts/` is
#       DISPOSABLE TEST RESIDUE (E5), not authored debt: a killed mutation test
#       cannot run its `trap ... EXIT` cleanup, and the census must not charge the
#       ratchet for a SIGKILLed test run -> PASS. Reverting the E5 fence makes
#       this case FAIL.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_script_docs_ratchet_mutation_test.sh
#
# ── Inputs ──────────────────────────────────────────────────────────────────
#   The gate under test: cm_script_docs_ratchet.sh, alongside this script.
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   One `MUTATION-TEST:` line per sub-case plus a final verdict line.
#
# ── Side-effects ────────────────────────────────────────────────────────────
#   Builds and removes one `mktemp -d` scratch project. Nothing in the
#   repository is modified.
#
# ── Dependencies ────────────────────────────────────────────────────────────
#   bash, coreutils, the gate under test. Parses clean under `bash -n`.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §1.1 (paired mutation), §11.4.18 (the mandate), §11.4.201(1) (the
#   false-positive guard case T4), §11.4.201(6) (the BLIND cases T8–T11),
#   §11.4.224(E) / §11.4.135 (brownfield ratchet adoption),
#   `docs/scripts/cm_script_docs_ratchet.md` (the guide).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 — every sub-case behaved as required (the gate is load-bearing).
#   1 — at least one sub-case behaved incorrectly (decoration or broken).
#
# Classification: universal (§11.4.17).

set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
gate="${here}/cm_script_docs_ratchet.sh"

[ -f "$gate" ] || { echo "MUTATION-TEST: BLIND — gate under test not found at $gate" >&2; exit 1; }

D="$(mktemp -d "${TMPDIR:-/tmp}/script_docs_ratchet_mut.XXXXXX")" || { echo "MUTATION-TEST: BLIND — cannot create scratch dir" >&2; exit 1; }
trap 'rm -rf "$D"' EXIT

ROOT="${D}/proj"
BASE_REL="docs/findings/script_docs_ratchet.tsv"
fails=0
case_no=0

note() { echo "MUTATION-TEST: $*"; }

# ── Scratch-project builders ────────────────────────────────────────────────
# A real §11.4.18 in-source block (>= 5 non-blank header lines).
mk_documented_script() {   # $1 = path
    cat > "$1" <<'SCRIPT_EOF'
#!/usr/bin/env bash
# documented_tool.sh — a scratch tool used only by the ratchet mutation test.
#
# Purpose : prove that a script carrying a real in-source block is counted as
#           documented by the census.
# Usage   : documented_tool.sh [--flag]
# Inputs  : --flag (optional).
# Outputs : one line on stdout.
set -u
echo "documented"
SCRIPT_EOF
    chmod +x "$1"
}

mk_bare_script() {         # $1 = path — the debt this ratchet measures
    printf '#!/usr/bin/env bash\necho bare\n' > "$1"
    chmod +x "$1"
}

# A guide that clears the anti-bluff floor: an H1 and >= 15 non-blank lines.
mk_guide() {               # $1 = path
    {
        echo "# scratch / $(basename "$1" .md)"
        echo
        echo "## Overview"
        echo
        echo "A scratch guide whose only job is to clear the guide floor the gate applies:"
        echo "one H1 heading and at least fifteen non-blank lines of real content."
        echo "It is written by the mutation test, never shipped."
        echo
        echo "## Prerequisites"
        echo
        echo "Bash only."
        echo
        echo "## Usage examples"
        echo
        echo '```bash'
        echo "bash scripts/scratch/documented_tool.sh"
        echo '```'
        echo
        echo "## Edge cases"
        echo
        echo "None: this file exists inside a disposable mktemp tree."
        echo
        echo "## Last verified"
        echo
        echo "By cm_script_docs_ratchet_mutation_test.sh, on every run."
    } > "$1"
}

mk_baseline() {            # golden-good ceilings for the scratch population
    cat > "${ROOT}/${BASE_REL}" <<'BASE_EOF'
# scratch baseline for the ratchet mutation test
TOTAL	1
missing_insource	1
missing_guide	1
missing_both	1
dir:alpha	0
dir:beta	1
dir:gates	0
BASE_EOF
}

build_golden_good() {
    rm -rf "${ROOT:?must be non-empty}"
    mkdir -p "${ROOT}/scripts/alpha" "${ROOT}/scripts/beta" "${ROOT}/scripts/gates" \
             "${ROOT}/docs/scripts" "$(dirname "${ROOT}/${BASE_REL}")"
    # one fully documented script ...
    mk_documented_script "${ROOT}/scripts/alpha/documented_tool.sh"
    mk_guide "${ROOT}/docs/scripts/documented_tool.md"
    # ... and exactly one script carrying the debt
    mk_bare_script "${ROOT}/scripts/beta/bare_tool.sh"
    # the gate itself lives under the scratch root so the DEFAULT control needle
    # (scripts/gates/cm_script_docs_ratchet.sh) resolves and is exercised on
    # every single case — documented, so it adds no debt
    cp "$gate" "${ROOT}/scripts/gates/cm_script_docs_ratchet.sh"
    mk_guide "${ROOT}/docs/scripts/cm_script_docs_ratchet.md"
    mk_baseline
}

run_gate() {
    bash "$gate" --root "$ROOT" --quiet
}

expect_rc() {              # $1=label $2=expected-rc $3=optional grep
    local label="$1" want="$2" grep_for="${3:-}"
    local out rc
    out="$(run_gate 2>&1)"; rc=$?
    if [ "$rc" -ne "$want" ]; then
        note "${label} returned rc=${rc}, expected rc=${want} — output:"
        echo "$out"
        fails=$((fails + 1))
        return
    fi
    if [ -n "$grep_for" ] && ! printf '%s\n' "$out" | grep -qF "$grep_for"; then
        note "${label} returned the right rc=${rc} but did not cite '${grep_for}' — output:"
        echo "$out"
        fails=$((fails + 1))
        return
    fi
    note "${label} behaved as required (rc=${rc}${grep_for:+, cited '${grep_for}'})"
}

next_case() { case_no=$((case_no + 1)); }

# ── T1: golden-good ─────────────────────────────────────────────────────────
build_golden_good
next_case; expect_rc "T${case_no} golden-GOOD (live debt == checked-in ceiling)" 0

# ── T2: MUTATION — new undocumented script in a ratcheted directory ─────────
next_case
mk_bare_script "${ROOT}/scripts/beta/bare_tool_two.sh"
expect_rc "T${case_no} MUTATION (undocumented script raises debt above the ceiling)" 1 "reason=RATCHET_EXCEEDED"

# ── T3: restore ─────────────────────────────────────────────────────────────
next_case
rm -f "${ROOT}/scripts/beta/bare_tool_two.sh"
expect_rc "T${case_no} restored golden-GOOD" 0

# ── T4: FALSE-POSITIVE GUARD — a new FULLY DOCUMENTED script is not debt ────
next_case
mk_documented_script "${ROOT}/scripts/alpha/another_tool.sh"
mk_guide "${ROOT}/docs/scripts/another_tool.md"
expect_rc "T${case_no} FALSE-POSITIVE GUARD (new script with block + guide is not debt)" 0

# ── T5: MUTATION — undocumented script in an UNRATCHETED directory ──────────
next_case
rm -f "${ROOT}/scripts/alpha/another_tool.sh" "${ROOT}/docs/scripts/another_tool.md"
mkdir -p "${ROOT}/scripts/gamma"
mk_bare_script "${ROOT}/scripts/gamma/gamma_tool.sh"
expect_rc "T${case_no} MUTATION (debt in an unratcheted directory, implicit ceiling 0)" 1 "class='dir:gamma'"

# ── T6: PAYMENT — document the pre-existing debt ────────────────────────────
next_case
rm -rf "${ROOT:?}/scripts/gamma"
mk_documented_script "${ROOT}/scripts/beta/bare_tool.sh"
mk_guide "${ROOT}/docs/scripts/bare_tool.md"
local_out="$(run_gate 2>&1)"; rc=$?
if [ "$rc" -eq 0 ] && printf '%s\n' "$local_out" | grep -q "DOWN from the checked-in ceiling"; then
    note "T${case_no} PAYMENT (documenting the debt PASSes and reports the count DOWN) behaved as required"
else
    note "T${case_no} PAYMENT misbehaved (rc=${rc}) — output:"
    echo "$local_out"
    fails=$((fails + 1))
fi

# ── T7: restore the golden-good shape ───────────────────────────────────────
next_case
build_golden_good
expect_rc "T${case_no} restored golden-GOOD" 0

# ── T8: BLIND — scripts/ absent ─────────────────────────────────────────────
next_case
mv "${ROOT}/scripts" "${D}/scripts.away"
expect_rc "T${case_no} BLIND (no scripts/ tree)" 2 "BLIND"
mv "${D}/scripts.away" "${ROOT}/scripts"

# ── T9: BLIND — scripts/ present but EMPTY (instrument saw nothing) ─────────
next_case
mv "${ROOT}/scripts" "${D}/scripts.away"
mkdir -p "${ROOT}/scripts"
expect_rc "T${case_no} BLIND (empty scripts/ tree must not read as clean)" 2 "enumerated ZERO"
rmdir "${ROOT}/scripts"
mv "${D}/scripts.away" "${ROOT}/scripts"

# ── T10: BLIND — the project root itself does not exist ─────────────────────
next_case
saved_root="$ROOT"
ROOT="${D}/does-not-exist"
expect_rc "T${case_no} BLIND (missing project root)" 2 "project root not found"
ROOT="$saved_root"

# ── T11: BLIND — control needle present but never enumerated ────────────────
next_case
printf 'not a script\n' > "${ROOT}/scripts/beta/needle.txt"
out="$(bash "$gate" --root "$ROOT" --quiet --needle scripts/beta/needle.txt 2>&1)"; rc=$?
if [ "$rc" -eq 2 ] && printf '%s\n' "$out" | grep -q "control needle"; then
    note "T${case_no} BLIND (control needle present but unseen by the census) behaved as required"
else
    note "T${case_no} BLIND needle case misbehaved (rc=${rc}) — output:"
    echo "$out"
    fails=$((fails + 1))
fi
rm -f "${ROOT}/scripts/beta/needle.txt"

# ── T12: FAIL — baseline missing ────────────────────────────────────────────
next_case
saved_base="$(cat "${ROOT}/${BASE_REL}")"
rm -f "${ROOT}/${BASE_REL}"
expect_rc "T${case_no} FAIL (missing baseline is a hard FAIL, never a silent pass)" 1 "RATCHET_BASELINE_MISSING"

# ── T13: BLIND — baseline holds a non-numeric ceiling ───────────────────────
next_case
printf 'TOTAL\tlots\n' > "${ROOT}/${BASE_REL}"
expect_rc "T${case_no} BLIND (non-numeric baseline ceiling)" 2 "not a non-negative integer"

# ── T14: FAIL — per-directory ceilings disagree with TOTAL ──────────────────
next_case
printf '%s\n' "$saved_base" | sed 's/^dir:beta\t1$/dir:beta\t1/; s/^TOTAL\t1$/TOTAL\t9/' > "${ROOT}/${BASE_REL}"
printf 'dir:alpha\t1\n' >> "${ROOT}/${BASE_REL}"
expect_rc "T${case_no} FAIL (dir: ceilings do not sum to TOTAL)" 1 "BASELINE_DIR_SUM_MISMATCH"

# ── T15: --list-missing names the debt IDENTICALLY to the count ─────────────
# The census reports COUNTS. A count cannot be acted on, and an operator who
# rebuilds the enumeration by hand diverges from this one on exactly the shapes
# that matter (§11.4.274/§11.4.273). This case pins the audit trail: the listing
# must name the same debt the tally counts, with the right KIND, and must be
# actionable as `<path><TAB><kind>`.
next_case
build_golden_good
out="$(bash "$gate" --root "$ROOT" --list-missing --quiet 2>&1)"; rc=$?
list_total="$(printf '%s\n' "$out" | grep -cE $'\tmissing_(insource|guide|both)$')"
census_total="$(bash "$gate" --root "$ROOT" --quiet 2>&1 | sed -n 's/^.*SUMMARY current=\([0-9][0-9]*\) .*/\1/p')"
if [ "$rc" -eq 0 ] \
   && printf '%s\n' "$out" | grep -qxF $'scripts/beta/bare_tool.sh\tmissing_both' \
   && [ "$list_total" = "$census_total" ] \
   && [ "$list_total" -eq 1 ]; then
    note "T${case_no} --list-missing names the counted debt (1 row, scripts/beta/bare_tool.sh missing_both) behaved as required"
else
    note "T${case_no} --list-missing misbehaved (rc=${rc}, list_total=${list_total:-?}, census_total=${census_total:-?}) — output:"
    echo "$out"
    fails=$((fails + 1))
fi

# ── T16: --list-missing on a CLEAN tree prints no rows (never a phantom) ────
next_case
mk_documented_script "${ROOT}/scripts/beta/bare_tool.sh"
mk_guide "${ROOT}/docs/scripts/bare_tool.md"
out="$(bash "$gate" --root "$ROOT" --list-missing --quiet 2>&1)"; rc=$?
if [ "$rc" -eq 0 ] && [ "$(printf '%s\n' "$out" | grep -cE $'\tmissing_(insource|guide|both)$')" -eq 0 ]; then
    note "T${case_no} --list-missing emits zero rows on a fully-documented tree behaved as required"
else
    note "T${case_no} --list-missing emitted rows on a clean tree or misbehaved (rc=${rc}) — output:"
    echo "$out"
    fails=$((fails + 1))
fi

# ── T17: FALSE-POSITIVE GUARD — a PREFIXED Python module docstring counts ──
# `r"""` / `u'''` / `rb"""` are ordinary module docstrings. A census that reads
# only a bare `"""` opener scores a fully documented module as ZERO header lines
# and charges the ratchet for it (§11.4.201(1) false-positive refusal). This case
# holds a prefixed docstring module WITH its guide and demands PASS.
next_case
cat > "${ROOT}/scripts/alpha/prefixed_doc.py" <<'PY_EOF'
r"""prefixed_doc.py -- a scratch module whose docstring carries the raw prefix.

Purpose  : prove the header-block instrument sees through a string prefix.
Usage    : never executed; it is a census input only.
Inputs   : none.
Outputs  : none.
Side-effects: none.
"""
PY_EOF
mk_guide "${ROOT}/docs/scripts/prefixed_doc.md"
expect_rc "T${case_no} FALSE-POSITIVE GUARD (r-prefixed docstring is a documented header block)" 0
rm -f "${ROOT}/scripts/alpha/prefixed_doc.py" "${ROOT}/docs/scripts/prefixed_doc.md"

# ── T18: FALSE-POSITIVE GUARD — dot-prefixed test residue is not debt ──────
# A mutation test snapshots the script under test to a pid-suffixed dot-file and
# deletes it from `trap ... EXIT`; a SIGKILLed run cannot, and the orphan is a
# runtime artefact of a tool, never an authored script (E5).
next_case
# Rebuild the golden-good shape first: T16 left the bare tool documented, so the
# ceilings held one unit of headroom and a counted residue would still fit under
# them — the case could not discriminate. Golden-good has ZERO headroom (debt ==
# ceiling), so a residue that IS counted pushes the debt to 2 and FAILs.
build_golden_good
mk_bare_script "${ROOT}/scripts/beta/.mut_residue_$$.sh"
expect_rc "T${case_no} FALSE-POSITIVE GUARD (dot-prefixed residue excluded by the E5 fence)" 0
rm -f "${ROOT}/scripts/beta/.mut_residue_$$.sh"

# ── T19: header block after the CON-653 git-env scrub line is still a header ─
# ~235 scripts carry a generated one-line `for _ge_v in GIT_DIR ...; done` guard between the
# shebang and the documentation block. It is code, but it must not end the header search: a
# detector that stops at it reads every such documented script as undocumented (false-positive
# debt, §11.4.201(1)). Golden-good has ZERO headroom, so a miscounted script FAILs the gate.
next_case
build_golden_good
{
    echo '#!/usr/bin/env bash'
    echo 'for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic'
    sed 1d "${ROOT}/scripts/alpha/documented_tool.sh"
} > "${ROOT}/scripts/alpha/scrubbed_doc.sh"
chmod +x "${ROOT}/scripts/alpha/scrubbed_doc.sh"
mk_guide "${ROOT}/docs/scripts/scrubbed_doc.md"
expect_rc "T${case_no} FALSE-POSITIVE GUARD (documented script with the git-env scrub line is documented)" 0

# ── T20: NEGATIVE control of T19 — only the scrub line is skipped, never an ordinary first code line ──
# A detector that skipped ANY first code line (not just the generated scrub guard) would pass T19 too, and would read
# a script whose documentation block sits after real code as documented. Such a script is headerless: debt grows -> FAIL.
next_case
build_golden_good
{
    echo '#!/usr/bin/env bash'
    echo 'echo "ordinary code before the comment block"'
    sed 1d "${ROOT}/scripts/alpha/documented_tool.sh"
} > "${ROOT}/scripts/alpha/code_first.sh"
chmod +x "${ROOT}/scripts/alpha/code_first.sh"
mk_guide "${ROOT}/docs/scripts/code_first.md"
expect_rc "T${case_no} (a script whose first line after the shebang is ordinary code is NOT documented: debt grows)" 1

# ── Verdict ─────────────────────────────────────────────────────────────────
if [ "$fails" -ne 0 ]; then
    echo "MUTATION-TEST: FAIL — ${fails} of ${case_no} sub-case(s) misbehaved; the ratchet is decoration or broken (§1.1)"
    exit 1
fi
echo "MUTATION-TEST: PASS — all ${case_no} sub-cases behaved as required: growth FAILs, documentation never fails, payment PASSes, and every blind/inconsistent census is BLIND rather than clean (§1.1, §11.4.201(1)/(6))"
exit 0
