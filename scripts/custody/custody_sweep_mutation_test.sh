#!/usr/bin/env bash
# custody_sweep_mutation_test.sh — §1.1 paired-mutation meta-test for
# CM-STATUS-CUSTODY-SWEEP (§11.4.146(D3) Seam B).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.146(D3)(5) is explicit about what the FIRST artifact of this seam must
# be: "the executable sweep + its golden-bad meta-fixture (a temporary SSoT
# overlay holding a terminal item with NO custody chain; the meta-test RUNS the
# sweep against it and requires FAIL — grep-only meta-assertions forbidden per
# §11.4.201 / §11.4.107(10) — and ALSO asserts the sweep is WIRED: de-wiring
# its invocation from the pre-build runner flips the meta-test RED, because
# 'installed' is a verified runtime state per §11.4.205(3)".
#
# This file is that meta-test. It BUILDS disposable SSoT + custody stores and
# RUNS the real sweep against them; it never greps the sweep's source, and it
# never mutates the repository's own tree.
#
# Fixtures (every one asserts an exact exit code AND the `VERDICT:` line, so a
# SKIP can never be read as a PASS and a BLIND can never be read as either):
#
#   GOLDEN-BAD            a done item with NO custody chain, not ratcheted
#                         -> FAIL          (the §11.4.146(D3)(5) fixture verbatim)
#   GOLDEN-GOOD           a complete chain on runtime-class evidence, GREEN on a
#                         DIFFERENT fingerprint from RED -> PASS
#   NEG-CTRL-TASK-SOURCE  a `Task` (source floor) closed on source-class evidence
#                         -> PASS          (§11.4.226(1) false-refusal guard:
#                                           source-on-source stays legal)
#   NEG-CTRL-RATCHETED    an unguarded item listed in the snapshot
#                         -> PASS + a `RATCHETED` info line, and `complete=0`
#                                           (accepted debt is not a pass claim)
#   RATCHET-GROWTH        an unguarded item NOT in the snapshot -> FAIL
#   EXITED-RE-ENTRY       an item in the permanent-exit ledger, unguarded
#                         -> FAIL          (§11.4.135(5) permanence)
#   RATCHET-WIDENED       a snapshot row that is not in the committed HEAD blob
#                         -> FAIL          (§11.4.135(5) anti-widening)
#   L3-NOT-EXECUTABLE     guard_path absent, and guard_path present-but-not-+x
#                         -> FAIL          (two fixtures, one per shape)
#   L4-NO-PAIR            GREEN on the SAME fingerprint as RED, and RED with
#                         exit 0 -> FAIL    (§11.4.115(F)(2) cross-validation)
#   L4-BAD-GREEN-ITER     GREEN iterations below the declared floor -> FAIL
#   L5-BELOW-FLOOR        a `Bug` (runtime floor) closed on artifact/source
#                         evidence -> FAIL  (§11.4.226(1) class floor)
#   L5-EVIDENCE-MISSING   the chain is complete but the evidence file is gone
#                         -> FAIL          (§11.4.226(2) unreadable evidence)
#   BLIND-EMPTY-SSOT      zero items -> exit 2 (never "nothing to guard")
#   BLIND-NO-CUSTODY-DB   custody store absent -> exit 2
#   BLIND-NO-RATCHET      declared snapshot absent, not an adoption run -> exit 2
#   BLIND-BAD-CONFIG      a required key missing / an out-of-set floor -> exit 2
#   SKIP-NO-CONFIG        no --config and no CUSTODY_CONFIG -> exit 3
#   WRITE-BASELINE-GROW   `--write-baseline` with new unguarded items -> FAIL
#                         (the ratchet may only shrink)
#   WRITE-BASELINE-SHRINK `--write-baseline` when every ratcheted item is now
#                         guarded -> PASS and the file shrinks to 0 rows
#   WIRING                the sweep is a declared row of config/
#                         constitution_rules_sweep.tsv, with this file as its
#                         paired test; and the predicate is PROVEN able to say
#                         "unwired" by removing the row from a COPY
#   REAL-TREE             the sweep PASSes against this repository's own config
#                         (a gate that is red on its own tree is not shippable)
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   bash scripts/custody/custody_sweep_mutation_test.sh
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates and removes a mktemp fixture tree (trap-cleaned). Creates a
#   throwaway git repository inside it for the RATCHET-WIDENED case. Never
#   writes to the real repository tree, never touches the network.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, python3, sqlite3, git, awk. Parses clean under `bash -n` (§11.4.67).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 — every fixture produced its exact required exit code and verdict line.
#   1 — a discriminator did not behave as required (the §1.1 FAIL).
#   2 — environment error (sweep or schema missing, no sqlite3/python3/git).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   `docs/scripts/custody_sweep_mutation_test.md` (§11.4.18 guide), §1.1,
#   §11.4.146(D3), §11.4.115(F), §11.4.226, §11.4.135(5), §11.4.201(1),
#   §11.4.107(10), §11.4.205(3), §11.4.3.
#
# Classification: universal (§11.4.17).

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
SWEEP="${ROOT}/scripts/custody/custody_sweep.py"
SCHEMA="${ROOT}/scripts/custody/custody_schema.sql"
RULES_TSV="${ROOT}/config/constitution_rules_sweep.tsv"
CHECK_ID="CON-STATUS-CUSTODY-SWEEP"
SWEEP_REL="scripts/gates/cm_status_custody_sweep.sh"
PAIR_REL="scripts/custody/custody_sweep_mutation_test.sh"

for tool in python3 sqlite3 git awk; do
    command -v "$tool" >/dev/null 2>&1 || {
        echo "META: environment error: '$tool' not available" >&2; exit 2; }
done
[ -f "$SWEEP" ] || { echo "META: environment error: sweep missing: $SWEEP" >&2; exit 2; }
[ -f "$SCHEMA" ] || { echo "META: environment error: schema missing: $SCHEMA" >&2; exit 2; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/custody_meta.XXXXXX")"
# shellcheck disable=SC2329  # invoked indirectly via `trap cleanup EXIT`
cleanup() { rm -rf "${TMP:?must be non-empty}"; }
trap cleanup EXIT

rc=0
note() { echo "$@"; }
pass_n=0
fail_n=0

TAB=$'\t'

# ── fixture builders ────────────────────────────────────────────────────────

# new_case <name> -> echoes the fixture dir (SSoT + custody store + evidence/)
new_case() {
    local d="$TMP/$1"
    mkdir -p "$d/evidence"
    sqlite3 "$d/ssot.db" \
        "CREATE TABLE items(atm_id TEXT PRIMARY KEY, type TEXT NOT NULL, status TEXT NOT NULL);" \
        || return 1
    sqlite3 "$d/custody.db" < "$SCHEMA" || return 1
    printf '%s' "$d"
}

add_item() { # <dir> <id> <type> <status>
    sqlite3 "$1/ssot.db" "INSERT INTO items(atm_id,type,status) VALUES('$2','$3','$4');"
}

add_guard() { # <dir> <guard_id> <item_id> <guard_path_rel>
    sqlite3 "$1/custody.db" \
        "INSERT INTO guard_registry(guard_id,item_id,guard_path,feature_class)
         VALUES('$2','$3','$4','runtime');"
}

# add_verdict <dir> <guard_id> <item_id> <polarity> <exit> <fingerprint> <class> <evidence_rel> <iterations>
add_verdict() {
    sqlite3 "$1/custody.db" \
        "INSERT INTO verdicts(guard_id,item_id,polarity,exit_code,artifact_fingerprint,
                              evidence_class,evidence_path,iterations)
         VALUES('$2','$3','$4',$5,'$6','$7','$8',$9);" 2>/dev/null
}

mk_guard_file() { # <dir> <relpath> [executable=1]
    local p="$1/$2"
    mkdir -p "$(dirname "$p")"
    printf '#!/usr/bin/env bash\nexit 0\n' > "$p"
    if [ "${3:-1}" -eq 1 ]; then chmod +x "$p"; else chmod -x "$p"; fi
}

mk_evidence() { # <dir> <relpath>
    mkdir -p "$(dirname "$1/$2")"
    printf 'captured evidence\n' > "$1/$2"
}

# write_conf <dir> [extra config lines...]
write_conf() {
    local d="$1"; shift
    cat > "$d/custody.conf" <<'CONF'
ssot_db = ssot.db
custody_db = custody.db
ratchet = ratchet.tsv
ratchet_exited = ratchet_exited.tsv
done_ready_statuses = Fixed (→ Fixed.md),Completed (→ Fixed.md),Implemented (→ Fixed.md),Ready for testing,In testing
evidence_floor.Bug = runtime
evidence_floor.Task = source
default_evidence_floor = runtime
green_iterations_floor = 3
CONF
    local extra
    for extra in "$@"; do printf '%s\n' "$extra" >> "$d/custody.conf"; done
}

mk_ratchet() { # <dir> <id>...
    local d="$1"; shift
    { echo "# fixture ratchet"; echo "# rows: $#"
      local id; for id in "$@"; do printf '%s%sbootstrapped for fixture\n' "$id" "$TAB"; done
    } > "$d/ratchet.tsv"
}

mk_exited() { # <dir> <id>...
    local d="$1"; shift
    { echo "# fixture permanent-exit ledger"
      local id; for id in "$@"; do printf '%s%s2026-01-01 lost custody\n' "$id" "$TAB"; done
    } > "$d/ratchet_exited.tsv"
}

# A complete, valid chain for one item: executable guard, RED(exit 1, fp A) +
# GREEN(exit 0, fp B != A, 3 iterations, class <class>), both evidence present.
mk_complete_chain() { # <dir> <item_id> <class> [type]
    local d="$1" id="$2" cls="$3"
    mk_guard_file "$d" "guards/${id}.sh" 1
    add_guard "$d" "G-${id}" "$id" "guards/${id}.sh"
    mk_evidence "$d" "evidence/${id}.red.txt"
    mk_evidence "$d" "evidence/${id}.green.txt"
    add_verdict "$d" "G-${id}" "$id" RED 1 "fp-pre-fix-A" "$cls" "evidence/${id}.red.txt" 1
    add_verdict "$d" "G-${id}" "$id" GREEN 0 "fp-post-fix-B" "$cls" "evidence/${id}.green.txt" 3
}

# ── assertions ──────────────────────────────────────────────────────────────

# expect <want_rc> <want_verdict> <desc> <cmd...>
expect() {
    local want="$1" wv="$2" desc="$3"; shift 3
    local got=0 out
    out="$("$@" 2>&1)" || got=$?
    if [ "$got" -eq "$want" ] && grep -qx "VERDICT: ${wv}" <<<"$out"; then
        note "✅ META OK:   ${desc} — exit ${got}, VERDICT ${wv}"
        pass_n=$((pass_n + 1))
    else
        note "❌ META FAIL: ${desc} — exit ${got} (required ${want})"
        note "              verdict lines seen: $(grep -E '^VERDICT: ' <<<"$out" | tr '\n' ' ')"
        note "              first findings: $(grep -E '^CUSTODY-(FINDING|BLIND|ERROR)' <<<"$out" | head -3 | tr '\n' ' ')"
        fail_n=$((fail_n + 1)); rc=1
    fi
}

# expect_line <want_rc> <substring> <desc> <cmd...> — exact exit code AND a
# required machine line (used where the verdict alone cannot discriminate).
expect_line() {
    local want="$1" sub="$2" desc="$3"; shift 3
    local got=0 out
    out="$("$@" 2>&1)" || got=$?
    if [ "$got" -eq "$want" ] && grep -qF -- "$sub" <<<"$out"; then
        note "✅ META OK:   ${desc} — exit ${got}, saw '${sub}'"
        pass_n=$((pass_n + 1))
    else
        note "❌ META FAIL: ${desc} — exit ${got} (required ${want}); missing '${sub}'"
        note "              first lines: $(head -3 <<<"$out" | tr '\n' ' ')"
        fail_n=$((fail_n + 1)); rc=1
    fi
}

sweep_of() { # <dir> [sweep args...]  — runs the sweep rooted at the fixture
    local d="$1"; shift
    python3 "$SWEEP" --config "$d/custody.conf" --root "$d" "$@"
}

echo "======================================================================"
echo "§1.1 paired-mutation meta-test for CM-STATUS-CUSTODY-SWEEP"
echo "§11.4.146(D3) Seam B — full-table status-custody sweep"
echo "fixtures under: $TMP"
echo "======================================================================"

# ── 1. GOLDEN-BAD — the §11.4.146(D3)(5) fixture, verbatim ─────────────────
d="$(new_case golden_bad)" || exit 2
add_item "$d" FIX-001 Bug "Fixed (→ Fixed.md)"
write_conf "$d"; mk_ratchet "$d"          # snapshot deliberately EMPTY
expect 1 FAIL "GOLDEN-BAD (done item, no custody chain, not ratcheted -> FAIL)" \
    sweep_of "$d"
expect_line 1 "CUSTODY-FINDING[L2-NO-GUARD]: FIX-001" \
    "GOLDEN-BAD names the exact missing link (L2 no guard registry row)" sweep_of "$d"

# ── 2. GOLDEN-GOOD — a complete chain passes ───────────────────────────────
d="$(new_case golden_good)" || exit 2
add_item "$d" FIX-002 Bug "Fixed (→ Fixed.md)"
mk_complete_chain "$d" FIX-002 runtime
write_conf "$d"; mk_ratchet "$d"
expect 0 PASS "GOLDEN-GOOD (complete runtime-class chain -> PASS)" sweep_of "$d"
expect_line 0 "CUSTODY: done=1 complete=1 incomplete=0 ratchet=0 new=0" \
    "GOLDEN-GOOD reports the chain as complete, not merely un-failed" sweep_of "$d"

# ── 3. NEG-CTRL — a Task on source evidence is LEGAL ───────────────────────
d="$(new_case negctrl_task)" || exit 2
add_item "$d" FIX-003 Task "Completed (→ Fixed.md)"
mk_complete_chain "$d" FIX-003 source
write_conf "$d"; mk_ratchet "$d"
expect 0 PASS "NEG-CTRL-TASK-SOURCE (Task closed on source-class evidence -> PASS; §11.4.226(1) false-refusal guard)" \
    sweep_of "$d"

# ── 4. NEG-CTRL — a ratcheted item is accepted, NOT claimed guarded ────────
d="$(new_case negctrl_ratchet)" || exit 2
add_item "$d" FIX-004 Bug "Fixed (→ Fixed.md)"
write_conf "$d"; mk_ratchet "$d" FIX-004
expect 0 PASS "NEG-CTRL-RATCHETED (unguarded item in the snapshot -> PASS, accepted debt)" \
    sweep_of "$d"
expect_line 0 "CUSTODY-INFO[RATCHETED]: FIX-004" \
    "NEG-CTRL-RATCHETED reports it as RATCHETED (never silently counted as guarded)" \
    sweep_of "$d"
expect_line 0 "CUSTODY: done=1 complete=0 incomplete=1 ratchet=1 new=0" \
    "NEG-CTRL-RATCHETED still reports complete=0 — a ratchet entry is not a pass claim" \
    sweep_of "$d"

# ── 5. RATCHET-GROWTH — a new unguarded item may not join the backlog ──────
d="$(new_case ratchet_growth)" || exit 2
add_item "$d" FIX-005 Bug "Fixed (→ Fixed.md)"
add_item "$d" FIX-005b Bug "Fixed (→ Fixed.md)"
mk_complete_chain "$d" FIX-005b runtime      # FIX-005b is fine; FIX-005 is not
write_conf "$d"; mk_ratchet "$d" OTHER-ID    # snapshot does not contain FIX-005
expect 1 FAIL "RATCHET-GROWTH (unguarded item absent from the snapshot -> FAIL)" \
    sweep_of "$d"
# The POLICY line must be emitted, not merely implied by the link findings —
# a ratchet that silently accepts new unguarded items must be detectable
# (this assertion killed the mutant that empties the computed growth set;
# measured: it SURVIVED before this line existed).
expect_line 1 "CUSTODY-FINDING[RATCHET-GROWTH]: FIX-005" \
    "RATCHET-GROWTH emits the policy finding for the unratcheted item" sweep_of "$d"
expect_line 1 "CUSTODY: done=2 complete=1 incomplete=1 ratchet=0 new=1" \
    "RATCHET-GROWTH counts exactly one NEW unguarded item" sweep_of "$d"

# ── 6. EXITED-RE-ENTRY — permanence ───────────────────────────────────────
d="$(new_case exited_reentry)" || exit 2
add_item "$d" FIX-006 Bug "Fixed (→ Fixed.md)"
write_conf "$d"; mk_ratchet "$d" FIX-006; mk_exited "$d" FIX-006
expect 1 FAIL "EXITED-RE-ENTRY (item in the permanent-exit ledger, unguarded -> FAIL even though it is also ratcheted)" \
    sweep_of "$d"
expect_line 1 "CUSTODY-FINDING[EXITED-RE-ENTRY]: FIX-006" \
    "EXITED-RE-ENTRY names the permanence violation" sweep_of "$d"

# ── 7. RATCHET-WIDENED — an uncommitted snapshot growth ───────────────────
d="$(new_case ratchet_widened)" || exit 2
add_item "$d" FIX-007 Bug "Fixed (→ Fixed.md)"
write_conf "$d"; mk_ratchet "$d" FIX-007
(
    cd "$d" || exit 1
    git init -q .
    git -c user.email=meta@example.invalid -c user.name=meta add ratchet.tsv >/dev/null 2>&1
    git -c user.email=meta@example.invalid -c user.name=meta commit -qm fixture >/dev/null 2>&1
) || { echo "META: environment error: git fixture failed" >&2; exit 2; }
# now WIDEN without committing
{ cat "$d/ratchet.tsv"; printf 'FIX-007b%sbootstrapped\n' "$TAB"; } > "$d/ratchet.tsv"
expect 1 FAIL "RATCHET-WIDENED (snapshot row not in the committed HEAD blob -> FAIL; §11.4.135(5) anti-widening)" \
    sweep_of "$d"
expect_line 1 "CUSTODY-FINDING[RATCHET-WIDENED-UNCOMMITTED]: FIX-007b" \
    "RATCHET-WIDENED names the uncommitted growth" sweep_of "$d"

# ── 8. L3 — the guard must exist and be executable (two shapes) ───────────
d="$(new_case l3_missing)" || exit 2
add_item "$d" FIX-008 Bug "Fixed (→ Fixed.md)"
add_guard "$d" G-FIX-008 FIX-008 "guards/absent.sh"
write_conf "$d"; mk_ratchet "$d"
expect 1 FAIL "L3-GUARD-PATH-ABSENT (registry row points at a non-existent guard -> FAIL)" \
    sweep_of "$d"

d="$(new_case l3_not_exec)" || exit 2
add_item "$d" FIX-008b Bug "Fixed (→ Fixed.md)"
mk_guard_file "$d" "guards/FIX-008b.sh" 0        # present but NOT executable
add_guard "$d" G-FIX-008b FIX-008b "guards/FIX-008b.sh"
write_conf "$d"; mk_ratchet "$d"
expect 1 FAIL "L3-GUARD-NOT-EXECUTABLE (guard present but chmod -x -> FAIL)" sweep_of "$d"

# ── 9. L4 — pair cross-validation (§11.4.115(F)(2)) ──────────────────────
d="$(new_case l4_same_fp)" || exit 2
add_item "$d" FIX-009 Bug "Fixed (→ Fixed.md)"
mk_guard_file "$d" "guards/FIX-009.sh" 1
add_guard "$d" G-FIX-009 FIX-009 "guards/FIX-009.sh"
mk_evidence "$d" "evidence/FIX-009.red.txt"; mk_evidence "$d" "evidence/FIX-009.green.txt"
add_verdict "$d" G-FIX-009 FIX-009 RED   1 "SAME-FP" runtime "evidence/FIX-009.red.txt" 1
add_verdict "$d" G-FIX-009 FIX-009 GREEN 0 "SAME-FP" runtime "evidence/FIX-009.green.txt" 3
write_conf "$d"; mk_ratchet "$d"
expect 1 FAIL "L4-SAME-FINGERPRINT (GREEN on the SAME fingerprint as RED -> FAIL: the fix was never deployed)" \
    sweep_of "$d"

d="$(new_case l4_red_exit0)" || exit 2
add_item "$d" FIX-009b Bug "Fixed (→ Fixed.md)"
mk_guard_file "$d" "guards/FIX-009b.sh" 1
add_guard "$d" G-FIX-009b FIX-009b "guards/FIX-009b.sh"
mk_evidence "$d" "evidence/FIX-009b.red.txt"; mk_evidence "$d" "evidence/FIX-009b.green.txt"
# RED with exit 0 — a "reproduction" that never failed is blind (§11.4.1).
add_verdict "$d" G-FIX-009b FIX-009b RED 0 "fp-A" runtime "evidence/FIX-009b.red.txt" 1
add_verdict "$d" G-FIX-009b FIX-009b GREEN 0 "fp-B" runtime "evidence/FIX-009b.green.txt" 3
write_conf "$d"; mk_ratchet "$d"
expect 1 FAIL "L4-RED-EXIT-ZERO (a RED that exited 0 never reproduced anything -> FAIL)" sweep_of "$d"

d="$(new_case l4_bad_iter)" || exit 2
add_item "$d" FIX-009c Bug "Fixed (→ Fixed.md)"
mk_complete_chain "$d" FIX-009c runtime
# overwrite the GREEN with a single-iteration one
sqlite3 "$d/custody.db" "UPDATE verdicts SET iterations=1 WHERE polarity='GREEN';"
write_conf "$d"; mk_ratchet "$d"
expect 1 FAIL "L4-GREEN-ITERATIONS-BELOW-FLOOR (GREEN iterations 1 < declared floor 3 -> FAIL; §11.4.50)" \
    sweep_of "$d"

# ── 10. L5 — evidence-class floor (§11.4.226(1)) ─────────────────────────
d="$(new_case l5_floor)" || exit 2
add_item "$d" FIX-010 Bug "Fixed (→ Fixed.md)"      # Bug -> runtime floor
mk_complete_chain "$d" FIX-010 source               # source-class evidence only
write_conf "$d"; mk_ratchet "$d"
expect 1 FAIL "L5-CLASS-BELOW-FLOOR (a Bug closed on source-class evidence -> FAIL; §11.4.226(1))" \
    sweep_of "$d"
expect_line 1 "CUSTODY-FINDING[L5-EVIDENCE-CLASS-BELOW-FLOOR]: FIX-010" \
    "L5 names the class/floor mismatch" sweep_of "$d"

# the SAME chain on a Task (source floor) is the negative control already run
# above; this is its mirror: a runtime-class chain on a Task also passes.
d="$(new_case l5_floor_pos)" || exit 2
add_item "$d" FIX-010b Task "Completed (→ Fixed.md)"
mk_complete_chain "$d" FIX-010b runtime
write_conf "$d"; mk_ratchet "$d"
expect 0 PASS "NEG-CTRL-FLOOR-EXCEEDED (a Task closed on runtime-class evidence exceeds its floor -> PASS)" \
    sweep_of "$d"

# ── 11. L5 — evidence files must exist (§11.4.226(2)) ────────────────────
d="$(new_case l5_evidence_gone)" || exit 2
add_item "$d" FIX-011 Bug "Fixed (→ Fixed.md)"
mk_complete_chain "$d" FIX-011 runtime
rm -f "$d/evidence/FIX-011.green.txt"               # the cited evidence vanishes
write_conf "$d"; mk_ratchet "$d"
expect 1 FAIL "L5-EVIDENCE-FILE-MISSING (chain complete but the cited GREEN evidence is gone -> FAIL)" \
    sweep_of "$d"
expect_line 1 "CUSTODY-FINDING[L5-EVIDENCE-FILE-MISSING]: FIX-011" \
    "L5 names the missing evidence file" sweep_of "$d"

# ── 12. BLIND paths — an unseeable instrument is never a pass ────────────
d="$(new_case blind_empty)" || exit 2
# deliberately ZERO items
write_conf "$d"; mk_ratchet "$d"
expect 2 BLIND "BLIND-EMPTY-SSOT (zero items -> exit 2, never 'nothing to guard')" \
    sweep_of "$d"

d="$(new_case blind_no_custody)" || exit 2
add_item "$d" FIX-012 Bug "Fixed (→ Fixed.md)"
rm -f "$d/custody.db"
write_conf "$d"; mk_ratchet "$d"
expect 2 BLIND "BLIND-NO-CUSTODY-DB (custody store absent -> exit 2)" sweep_of "$d"

d="$(new_case blind_no_ratchet)" || exit 2
add_item "$d" FIX-012b Bug "Fixed (→ Fixed.md)"
write_conf "$d"                                     # NO ratchet file created
expect 2 BLIND "BLIND-NO-RATCHET (declared snapshot absent on a non-adoption run -> exit 2)" \
    sweep_of "$d"

d="$(new_case blind_bad_config)" || exit 2
add_item "$d" FIX-012c Bug "Fixed (→ Fixed.md)"
write_conf "$d" "evidence_floor.Bug = bogus-class"; mk_ratchet "$d"
expect 2 BLIND "BLIND-BAD-FLOOR (an out-of-set evidence floor -> exit 2, not a silent default)" \
    sweep_of "$d"

d="$(new_case blind_missing_key)" || exit 2
add_item "$d" FIX-012d Bug "Fixed (→ Fixed.md)"
printf 'ssot_db = ssot.db\ncustody_db = custody.db\n' > "$d/custody.conf"
mk_ratchet "$d"
expect 2 BLIND "BLIND-MISSING-KEY (config missing ratchet/done_ready_statuses -> exit 2)" \
    sweep_of "$d"

# ── 13. SKIP — not adopted is not a pass ─────────────────────────────────
d="$(new_case skip_no_config)" || exit 2
add_item "$d" FIX-013 Bug "Fixed (→ Fixed.md)"
expect 3 SKIP "SKIP-NO-CONFIG (no --config and no CUSTODY_CONFIG -> exit 3, the house SKIP code)" \
    env -u CUSTODY_CONFIG python3 "$SWEEP" --root "$d"

# ── 14. The ratchet may only SHRINK ─────────────────────────────────────
d="$(new_case wb_grow)" || exit 2
add_item "$d" FIX-014 Bug "Fixed (→ Fixed.md)"
write_conf "$d"; mk_ratchet "$d"           # empty snapshot
expect 1 FAIL "WRITE-BASELINE-GROW (--write-baseline with a new unguarded item -> FAIL: a ratchet may only shrink)" \
    sweep_of "$d" --write-baseline

d="$(new_case wb_shrink)" || exit 2
add_item "$d" FIX-015 Bug "Fixed (→ Fixed.md)"
mk_complete_chain "$d" FIX-015 runtime
write_conf "$d"; mk_ratchet "$d" FIX-015   # snapshot claims it as accepted debt,
                                           # but it is now fully guarded
expect 0 PASS "WRITE-BASELINE-SHRINK (--write-baseline when the ratcheted item is now guarded -> PASS)" \
    sweep_of "$d" --write-baseline
rows_after="$(grep -cvE '^#|^$' "$d/ratchet.tsv" || true)"
if [ "${rows_after:-x}" = "0" ]; then
    note "✅ META OK:   WRITE-BASELINE-SHRINK actually shrank the snapshot to 0 rows"
    pass_n=$((pass_n + 1))
else
    note "❌ META FAIL: WRITE-BASELINE-SHRINK left ${rows_after:-?} rows, expected 0"
    fail_n=$((fail_n + 1)); rc=1
fi

# ── 15. WIRING (§11.4.146(D3)(5), §11.4.205(3)) ─────────────────────────
# The predicate must be able to say BOTH "wired" and "unwired" — a checker
# that can only ever return true is the grep-only meta-assertion the anchor
# forbids.
wiring_ok() { # <tsv> -> 0 if the custody row is present AND well-formed
    awk -F'\t' -v id="$CHECK_ID" -v sw="$SWEEP_REL" -v pt="$PAIR_REL" '
        /^#/ { next }
        $1 == id {
            found = 1
            if ($3 != "gate")            bad = 1
            if ($4 != sw)                bad = 1
            if ($5 != pt)                bad = 1
        }
        END { exit ((found && !bad) ? 0 : 1) }
    ' "$1"
}

if [ ! -f "$RULES_TSV" ]; then
    note "❌ META FAIL: WIRING — the rules sweep data pack is absent: $RULES_TSV"
    fail_n=$((fail_n + 1)); rc=1
else
    if wiring_ok "$RULES_TSV"; then
        note "✅ META OK:   WIRING — ${CHECK_ID} is a declared row of the §11.4.32 sweep set"
        pass_n=$((pass_n + 1))
    else
        note "❌ META FAIL: WIRING — ${CHECK_ID} is NOT declared in $RULES_TSV (the sweep is not wired for any build)"
        fail_n=$((fail_n + 1)); rc=1
    fi

    # de-wire a COPY and require the predicate to say "unwired"
    dewired="$TMP/dewired_rules.tsv"
    awk -F'\t' -v id="$CHECK_ID" '$1 != id' "$RULES_TSV" > "$dewired"
    if wiring_ok "$dewired"; then
        note "❌ META FAIL: WIRING-DEWIRE — the predicate still reports 'wired' after the row was removed; it is not a real check"
        fail_n=$((fail_n + 1)); rc=1
    else
        note "✅ META OK:   WIRING-DEWIRE — removing the row flips the predicate to 'unwired' (the check discriminates)"
        pass_n=$((pass_n + 1))
    fi
fi

# ── 16. REAL-TREE — the gate must be green on its own repository ─────────
if [ -f "${ROOT}/config/custody.conf" ]; then
    expect 0 PASS "REAL-TREE (the sweep PASSes against this repository's own config/custody.conf)" \
        python3 "$SWEEP" --config "${ROOT}/config/custody.conf" --root "$ROOT"
    expect_line 0 "CUSTODY: done=" \
        "REAL-TREE emits its machine-readable CUSTODY counts" \
        python3 "$SWEEP" --config "${ROOT}/config/custody.conf" --root "$ROOT"
fi

echo "======================================================================"
echo "META RESULT: pass=${pass_n} fail=${fail_n}"
if [ "$rc" -eq 0 ]; then
    echo "META: ALL DISCRIMINATORS BEHAVED (§1.1 pair satisfied)"
else
    echo "META: DISCRIMINATOR FAILURES — the gate is not proven genuine"
fi
echo "======================================================================"
exit "$rc"
