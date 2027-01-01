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
#
# ── The `closure_kind` axis (evidence-only closures) ──────────────────────
#   EVK-GOLDEN-GOOD       a `Task` with a complete evidence-only closure ->
#                         PASS, `complete=0 evidence_only=1`, and an
#                         `EVIDENCE-ONLY` info line (it is NEVER counted as
#                         `complete` — that is the whole reporting rule)
#   EVK-DODGE-BUG         a `Bug` presenting a PERFECT evidence-only closure
#                         -> FAIL `EVK-KIND-REFUSED`  (structural: §11.4.16
#                         defines a Bug as executable behaviour)
#   EVK-DODGE-FEATURE     a `Feature` presenting a perfect one -> FAIL likewise
#   EVK-DODGE-GUARDED     a `Task` that HOLDS a guard_registry row presenting a
#                         perfect one -> FAIL `EVK-KIND-REFUSED` (a registered
#                         executable guard IS proof of an executable subject)
#   EVK-EVIDENCE-MISSING  evidence artifact absent -> FAIL
#   EVK-EVIDENCE-CHANGED  evidence file replaced after recording -> FAIL
#   EVK-SUBJECT-EXEC      the commit really touched and declared `scripts/x.sh`
#                         -> FAIL (executable-class subject)
#   EVK-SUBJECT-HIDDEN    the commit touched `scripts/x.sh` but the record
#                         declares only the prose path -> FAIL (the re-read
#                         catches the hidden path — the dodge this closes)
#   EVK-COMMIT-ABSENT     `commit_ref` does not resolve -> FAIL
#   EVK-COMMIT-NO-ID      the commit does not name the item id -> FAIL
#   EVK-SCHEMA-CHECK      an out-of-set `closure_kind`, a short justification
#                         and a non-hex digest are REFUSED BY THE SCHEMA
#                         (§11.4.241 rung 1: unrepresentable, not merely checked)
#   EVK-NO-REASON-SET     an evidence-only closure with the closed reason set
#                         undeclared -> exit 2 (fails closed, never guesses)
#   EVK-MUTANT-BUG        the SAME Bug fixture against a copy of the engine with
#   EVK-MUTANT-GUARDED    the derivation DISABLED -> PASS, proving the refusal
#                         (not some incidental link) is what killed the dodge
#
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

for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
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
#             [precondition_provenance] [target_identity]
# The provenance columns default to a POPULATED pair because the sweep requires
# them (§11.4.115(G) / §11.4.226(2)); a fixture that wants to trip
# L4-PROVENANCE-MISSING passes `none` for either and gets a real NULL.
add_verdict() {
    local prov="${10:-observed}" tgt="${11:-fixture-target}"
    local prov_sql="'$prov'" tgt_sql="'$tgt'"
    [ "$prov" = "none" ] && prov_sql="NULL"
    [ "$tgt" = "none" ] && tgt_sql="NULL"
    sqlite3 "$1/custody.db" \
        "INSERT INTO verdicts(guard_id,item_id,polarity,exit_code,artifact_fingerprint,
                              evidence_class,evidence_path,iterations,
                              precondition_provenance,target_identity)
         VALUES('$2','$3','$4',$5,'$6','$7','$8',$9,$prov_sql,$tgt_sql);" 2>/dev/null
}

# mk_pair_evidence <dir> <rel> <item_id> <guard_id> <polarity> <exit> <fingerprint>
# A capture shaped like the recorder's output: the header that BINDS the artifact
# to the row citing it, then a body well above the degeneracy floor. A fixture
# that wants to trip L5-EVIDENCE-DEGENERATE or L5-EVIDENCE-UNBOUND writes its own
# file instead of calling this.
mk_pair_evidence() {
    local p="$1/$2"
    mkdir -p "$(dirname "$p")"
    {
        printf '# §11.4.115(F) verdict - harness-written, never hand-authored.\n'
        printf 'item_id:               %s\n' "$3"
        printf 'guard_id:              %s\n' "$4"
        printf 'polarity:              %s\n' "$5"
        printf 'exit_code:             %s\n' "$6"
        printf 'artifact_fingerprint:  %s\n' "$7"
        printf 'evidence_class:        runtime\n'
        printf 'precondition_provenance: observed\n'
        printf 'target_identity:       live:host=fixture artifact=%s\n' "$2"
        printf 'iterations:            3\n'
        printf 'written_by:            harness\n'
        printf 'at:                    2026-01-01T00:00:00Z\n'
        printf '## captured output\n'
        local i
        for i in 1 2 3 4 5 6; do
            printf 'PASS G%s the artifact behaved as the guard expects (exit 0, observed at run time)\n' "$i"
        done
    } > "$p"
}

mk_guard_file() { # <dir> <relpath> [executable=1]
    local p="$1/$2"
    mkdir -p "$(dirname "$p")"
    printf '#!/usr/bin/env bash\nexit 0\n' > "$p"
    if [ "${3:-1}" -eq 1 ]; then chmod +x "$p"; else chmod -x "$p"; fi
}

mk_evidence() { # <dir> <relpath> [content]
    # Default content is a REALISTIC capture (well above the degeneracy floor), so
    # a fixture that wants to trip the floor has to say so explicitly.
    mkdir -p "$(dirname "$1/$2")"
    printf '%s\n' "${3:-captured evidence: the README cell before and after the change,
with the file digest recorded by the harness at run time. The capture is padded to a
realistic size so that it clears the declared degeneracy floor (evidence_only_min_evidence_bytes
= 200) and only the ONE deliberate variation can trip a finding: before, and after,
the change; the digest; the target identity; and the exit status of the guard that ran.}" > "$1/$2"
}

# add_closure <dir> <item_id> <kind> <reason> <justification> <evidence_rel>
#             <sha256|auto> <subject_paths> <commit_ref>
# The record the sweep re-verifies. `auto` computes the real digest so each
# fixture varies exactly ONE thing against a passing baseline.
add_closure() {
    local d="$1" id="$2" kind="$3" reason="$4" just="$5" ev="$6" sha="$7" subj="$8" cref="$9"
    if [ "$sha" = "auto" ]; then
        sha="$(sha256sum "$d/$ev" | awk '{print $1}')"
    fi
    sqlite3 "$d/custody.db" \
        "INSERT OR REPLACE INTO evidence_closures(item_id,closure_kind,reason_code,
             justification,evidence_path,evidence_sha256,subject_paths,commit_ref,recorded_by)
         VALUES('$id','$kind','$reason','$just','$ev','$sha','$subj','$cref','fixture');" 2>/dev/null
}

# git_baseline <dir> — make the fixture a git repo with everything committed.
git_baseline() {
    local d="$1"
    (
        cd "$d" || exit 1
        git init -q .
        git -c user.email=meta@example.invalid -c user.name=meta add -A >/dev/null 2>&1
        git -c user.email=meta@example.invalid -c user.name=meta \
            commit -qm 'fixture baseline' >/dev/null 2>&1
    )
}

# git_touch_commit <dir> <message> <path>... — create and commit EXACTLY those
# paths (path-scoped add, so a fixture file created later cannot leak into the
# commit and silently widen its path set), echo the commit sha.
git_touch_commit() {
    local d="$1" msg="$2"; shift 2
    local p
    for p in "$@"; do
        mkdir -p "$d/$(dirname "$p")"
        printf 'fixture prose\n' > "$d/$p"
    done
    (
        cd "$d" || exit 1
        git -c user.email=meta@example.invalid -c user.name=meta add -A -- "$@" >/dev/null 2>&1
        git -c user.email=meta@example.invalid -c user.name=meta \
            commit -qm "$msg" >/dev/null 2>&1
        git rev-parse HEAD
    )
}

# evk_case <dir> <item_id> <type> — the shared baseline for a closure fixture:
# an item, the closure DATA keys, an empty snapshot, an evidence artifact, and a
# git baseline. Each fixture then varies exactly one thing.
evk_case() {
    local d="$1" id="$2" ty="$3"
    add_item "$d" "$id" "$ty" "Completed (→ Fixed.md)"
    write_conf "$d" \
        "evidence_only_reason_codes = prose-doc-only,ledger-bookkeeping,tracker-metadata,known-limit-recorded,config-data" \
        "non_executable_extensions = .md,.txt,.json" \
        "evidence_only_min_justification = 40"
    mk_ratchet "$d"
    mk_evidence "$d" "evidence/${id}.closure.md"
    git_baseline "$d"
}

EVIDENCE_ONLY_REASONS="prose-doc-only,ledger-bookkeeping,tracker-metadata,known-limit-recorded,config-data"

# set_conf <dir> <key> <value> — REPLACE a key's line (or append it when absent).
# Appending a second declaration of a key is a CONFIG ERROR by design (§11.4.201(4):
# an ambiguous config refuses), so a fixture that varies one key must replace it.
set_conf() {
    local d="$1" key="$2" val="$3" f
    f="$d/custody.conf"
    if grep -q "^${key} *= *" "$f"; then
        sed -i "s|^${key} *= *.*|${key} = ${val}|" "$f"
    else
        printf '%s = %s\n' "$key" "$val" >> "$f"
    fi
}
JUSTIFICATION="The whole content of this item was a README cell; no executable surface changed."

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

mk_ratchet() { # <dir> <id>...    local d="$1"; shift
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
# GREEN(exit 0, fp B != A, 3 iterations, class <class>), both evidence present
# and BOTH BOUND to their verdict rows (§11.4.115(F)(1)).
mk_complete_chain() { # <dir> <item_id> <class> [type]
    local d="$1" id="$2" cls="$3"
    mk_guard_file "$d" "guards/${id}.sh" 1
    add_guard "$d" "G-${id}" "$id" "guards/${id}.sh"
    mk_pair_evidence "$d" "evidence/${id}.red.txt" "$id" "G-${id}" RED 1 "fp-pre-fix-A"
    mk_pair_evidence "$d" "evidence/${id}.green.txt" "$id" "G-${id}" GREEN 0 "fp-post-fix-B"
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
expect_line 0 "CUSTODY: done=1 complete=1 evidence_only=0 incomplete=0 ratchet=0 new=0" \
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
expect_line 0 "CUSTODY: done=1 complete=0 evidence_only=0 incomplete=1 ratchet=1 new=0" \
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
expect_line 1 "CUSTODY: done=2 complete=1 evidence_only=0 incomplete=1 ratchet=0 new=1" \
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

# ── 15. The `closure_kind` axis — evidence-only closures ─────────────────
# Every fixture below varies exactly ONE thing against the passing baseline of
# EVK-GOLDEN-GOOD, so a failure names its own cause.

d="$(new_case evk_good)" || exit 2
evk_case "$d" EVKX-001 Task
sha_ref="$(git_touch_commit "$d" "EVKX-001: README cell only" docs/EVKX-001.note.md)"
add_closure "$d" EVKX-001 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-001.closure.md" auto docs/EVKX-001.note.md "$sha_ref"
expect 0 PASS "EVK-GOLDEN-GOOD (Task, commit names the item, prose-only paths, real hashed evidence -> PASS)" \
    sweep_of "$d"
expect_line 0 "CUSTODY: done=1 complete=0 evidence_only=1 incomplete=0 ratchet=0 new=0" \
    "EVK-GOLDEN-GOOD counts evidence_only SEPARATELY and leaves complete=0 (an evidence-only closure is never claimed guarded)" \
    sweep_of "$d"
expect_line 0 "CUSTODY-INFO[EVIDENCE-ONLY]: EVKX-001" \
    "EVK-GOLDEN-GOOD reports the closure as EVIDENCE-ONLY, never as complete" \
    sweep_of "$d"

# EVK-DODGE-BUG — the §1.1 mutation this whole axis exists for. The closure
# record is PERFECT in every field; only the item's Type makes it inadmissible.
d="$(new_case evk_dodge_bug)" || exit 2
evk_case "$d" EVKX-002 Bug
sha_ref="$(git_touch_commit "$d" "EVKX-002: README cell only" docs/EVKX-002.note.md)"
add_closure "$d" EVKX-002 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-002.closure.md" auto docs/EVKX-002.note.md "$sha_ref"
expect 1 FAIL "EVK-DODGE-BUG (a Bug with a PERFECT evidence-only closure -> FAIL: a Bug is executable behaviour by §11.4.16)" \
    sweep_of "$d"
expect_line 1 "CUSTODY-FINDING[EVK-KIND-REFUSED]: EVKX-002" \
    "EVK-DODGE-BUG names the refusal (the escape is closed structurally, not by policy)" \
    sweep_of "$d"

# EVK-DODGE-FEATURE — same, for the other behaviour-defined Type.
d="$(new_case evk_dodge_feature)" || exit 2
add_item "$d" EVKX-003 Feature "Implemented (→ Fixed.md)"
write_conf "$d" \
    "evidence_only_reason_codes = $EVIDENCE_ONLY_REASONS" \
    "non_executable_extensions = .md,.txt,.json"
mk_ratchet "$d"
mk_evidence "$d" "evidence/EVKX-003.closure.md"
git_baseline "$d"
sha_ref="$(git_touch_commit "$d" "EVKX-003: README cell only" docs/EVKX-003.note.md)"
add_closure "$d" EVKX-003 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-003.closure.md" auto docs/EVKX-003.note.md "$sha_ref"
expect 1 FAIL "EVK-DODGE-FEATURE (a Feature with a perfect evidence-only closure -> FAIL)" \
    sweep_of "$d"
expect_line 1 "CUSTODY-FINDING[EVK-KIND-REFUSED]: EVKX-003" \
    "EVK-DODGE-FEATURE names the refusal" sweep_of "$d"

# EVK-DODGE-GUARDED — a Task that HOLDS a guard row. The guard may be broken
# (no verdict pair) yet its mere existence proves an executable subject.
d="$(new_case evk_dodge_guarded)" || exit 2
evk_case "$d" EVKX-004 Task
add_guard "$d" G-EVKX-004 EVKX-004 "guards/EVKX-004.sh"
mk_guard_file "$d" "guards/EVKX-004.sh" 1
sha_ref="$(git_touch_commit "$d" "EVKX-004: README cell only" docs/EVKX-004.note.md)"
add_closure "$d" EVKX-004 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-004.closure.md" auto docs/EVKX-004.note.md "$sha_ref"
expect 1 FAIL "EVK-DODGE-GUARDED (a Task holding a guard_registry row cannot be evidence-only -> FAIL)" \
    sweep_of "$d"
expect_line 1 "CUSTODY-FINDING[EVK-KIND-REFUSED]: EVKX-004" \
    "EVK-DODGE-GUARDED names the refusal (a registered executable guard IS proof of an executable subject)" \
    sweep_of "$d"

# EVK-EVIDENCE-MISSING — the closure's evidence artifact is gone.
d="$(new_case evk_ev_missing)" || exit 2
evk_case "$d" EVKX-005 Task
sha_ref="$(git_touch_commit "$d" "EVKX-005: README cell only" docs/EVKX-005.note.md)"
add_closure "$d" EVKX-005 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-005.closure.md" auto docs/EVKX-005.note.md "$sha_ref"
rm -f "$d/evidence/EVKX-005.closure.md"
expect 1 FAIL "EVK-EVIDENCE-MISSING (the evidence artifact behind an evidence-only closure is absent -> FAIL)" \
    sweep_of "$d"
expect_line 1 "evidence file missing" \
    "EVK-EVIDENCE-MISSING says the artifact is absent, not merely that something is wrong" \
    sweep_of "$d"

# EVK-EVIDENCE-CHANGED — the file was replaced after the closure was recorded.
d="$(new_case evk_ev_changed)" || exit 2
evk_case "$d" EVKX-006 Task
sha_ref="$(git_touch_commit "$d" "EVKX-006: README cell only" docs/EVKX-006.note.md)"
add_closure "$d" EVKX-006 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-006.closure.md" auto docs/EVKX-006.note.md "$sha_ref"
printf 'a DIFFERENT capture\n' > "$d/evidence/EVKX-006.closure.md"
expect 1 FAIL "EVK-EVIDENCE-CHANGED (the evidence file no longer hashes to the recorded digest -> FAIL)" \
    sweep_of "$d"
expect_line 1 "evidence digest mismatch" \
    "EVK-EVIDENCE-CHANGED names the digest mismatch" sweep_of "$d"

# EVK-SUBJECT-EXEC — honestly declared executable path.
d="$(new_case evk_subject_exec)" || exit 2
evk_case "$d" EVKX-007 Task
mkdir -p "$d/scripts"
printf '#!/usr/bin/env bash\nexit 0\n' > "$d/scripts/EVKX-007.sh"
sha_ref="$(git_touch_commit "$d" "EVKX-007: doc plus a script" docs/EVKX-007.note.md scripts/EVKX-007.sh)"
add_closure "$d" EVKX-007 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-007.closure.md" auto \
    "docs/EVKX-007.note.md scripts/EVKX-007.sh" "$sha_ref"
expect 1 FAIL "EVK-SUBJECT-EXEC (a subject path with an executable-class extension -> FAIL)" \
    sweep_of "$d"
expect_line 1 "is not a non-executable surface" \
    "EVK-SUBJECT-EXEC names the executable-class path" sweep_of "$d"

# EVK-SUBJECT-HIDDEN — the dodge that matters: the commit touched a script, the
# record hides it. Caught by re-reading the commit, not by trusting the record.
d="$(new_case evk_subject_hidden)" || exit 2
evk_case "$d" EVKX-008 Task
mkdir -p "$d/scripts"
printf '#!/usr/bin/env bash\nexit 0\n' > "$d/scripts/EVKX-008.sh"
sha_ref="$(git_touch_commit "$d" "EVKX-008: doc plus a script" docs/EVKX-008.note.md scripts/EVKX-008.sh)"
add_closure "$d" EVKX-008 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-008.closure.md" auto docs/EVKX-008.note.md "$sha_ref"
expect 1 FAIL "EVK-SUBJECT-HIDDEN (declared paths omit a script the commit really touched -> FAIL)" \
    sweep_of "$d"
expect_line 1 "declared subject_paths differ from the commit's real path set" \
    "EVK-SUBJECT-HIDDEN catches the hidden executable path by re-reading the commit" \
    sweep_of "$d"

# EVK-COMMIT-ABSENT — an evidence-only closure needs a machine-readable change
# record, and an unresolvable ref is not one.
d="$(new_case evk_commit_absent)" || exit 2
evk_case "$d" EVKX-009 Task
add_closure "$d" EVKX-009 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-009.closure.md" auto docs/EVKX-009.note.md "deadbeefdeadbeef"
expect 1 FAIL "EVK-COMMIT-ABSENT (commit_ref does not resolve -> FAIL)" sweep_of "$d"
expect_line 1 "does not resolve to a commit" \
    "EVK-COMMIT-ABSENT names the unresolvable change record" sweep_of "$d"

# EVK-COMMIT-NO-ID — the commit exists and is prose-only, but it is not THIS
# item's change record (§11.4.293(A) trailer discipline).
d="$(new_case evk_commit_no_id)" || exit 2
evk_case "$d" EVKX-010 Task
sha_ref="$(git_touch_commit "$d" "unrelated prose edit" docs/EVKX-010.note.md)"
add_closure "$d" EVKX-010 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-010.closure.md" auto docs/EVKX-010.note.md "$sha_ref"
expect 1 FAIL "EVK-COMMIT-NO-ID (the commit does not name the item id -> FAIL)" sweep_of "$d"
expect_line 1 "does not name the item id" \
    "EVK-COMMIT-NO-ID names the missing item-id binding" sweep_of "$d"

# ── 15b. The ADVERSARIAL round (2026-12-06): holes found by trying to abuse
# the escape hatch, each closed and each proven closed here with the abuse the
# sweep used to ACCEPT. Every fixture below varies exactly ONE thing against
# the EVK-GOLDEN-GOOD baseline.

# EVK-DODGE-MISTYPED-BUG — the derivation used to be "not a Bug and not a
# Feature", so every MISS SP ELLING of `Bug` took the cheapest closure shape. A
# consumer whose SSoT carries no Type CHECK (exactly what this suite's own
# fixture models) could therefore close a genuine bug on prose.
for mistyped_spec in "1:bug" "2: bug" "3:Bug " "4:BUG" "5:Feature "; do
    n="${mistyped_spec%%:*}"; mistyped="${mistyped_spec#*:}"
    d="$(new_case "evk_mistyped_${n}")" || exit 2
    evk_case "$d" "EVKM-${n}" "$mistyped"
    sha_ref="$(git_touch_commit "$d" "EVKM-${n}: README cell only" "docs/EVKM-${n}.note.md")"
    add_closure "$d" "EVKM-${n}" evidence-only prose-doc-only "$JUSTIFICATION" \
        "evidence/EVKM-${n}.closure.md" auto "docs/EVKM-${n}.note.md" "$sha_ref"
    expect 1 FAIL "EVK-DODGE-MISTYPED-TYPE[${n}:'${mistyped}'] (an unclassified/misspelt Type gets the CONSERVATIVE default, never the cheapest closure shape)" \
        sweep_of "$d"
    expect_line 1 "CUSTODY-FINDING[EVK-KIND-REFUSED]" \
        "EVK-DODGE-MISTYPED-TYPE[${n}:'${mistyped}'] names the refusal rather than silently accepting" \
        sweep_of "$d"
done

# EVK-DODGE-EMPTY-TYPE — the empty Type cell: the single most dangerous member
# of the same hole (a row written before its Type was classified).
d="$(new_case evk_empty_type)" || exit 2
evk_case "$d" EVKX-020 ""
sha_ref="$(git_touch_commit "$d" "EVKX-020: README cell only" docs/EVKX-020.note.md)"
add_closure "$d" EVKX-020 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-020.closure.md" auto docs/EVKX-020.note.md "$sha_ref"
expect 1 FAIL "EVK-DODGE-EMPTY-TYPE (an EMPTY Type is unclassified -> conservative default, so evidence-only is refused)" \
    sweep_of "$d"
expect_line 1 "is not in the evidence-only-eligible set" \
    "EVK-DODGE-EMPTY-TYPE says WHICH rule refused it" sweep_of "$d"

# EVK-DODGE-FLOOR-ABOVE-SOURCE — the consumer keeps a DATA lever: declaring a
# floor above `source` withdraws the evidence-only shape for that Type.
d="$(new_case evk_floor_raised)" || exit 2
evk_case "$d" EVKX-021 Task
set_conf "$d" "evidence_floor.Task" "artifact"
sha_ref="$(git_touch_commit "$d" "EVKX-021: README cell only" docs/EVKX-021.note.md)"
add_closure "$d" EVKX-021 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-021.closure.md" auto docs/EVKX-021.note.md "$sha_ref"
expect 1 FAIL "EVK-DODGE-FLOOR-ABOVE-SOURCE (a declared floor above source refuses the zero-evidence-class closure)" \
    sweep_of "$d"
expect_line 1 "evidence_floor.Task = artifact" \
    "EVK-DODGE-FLOOR-ABOVE-SOURCE cites the consumer's own declared floor" sweep_of "$d"

# EVK-EVIDENCE-DEGENERATE-EMPTY — a ZERO-BYTE artifact digest-matches itself
# forever, so before this check an empty file closed a done-claim.
d="$(new_case evk_ev_empty)" || exit 2
evk_case "$d" EVKX-022 Task
: > "$d/evidence/EVKX-022.closure.md"
sha_ref="$(git_touch_commit "$d" "EVKX-022: README cell only" docs/EVKX-022.note.md)"
add_closure "$d" EVKX-022 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-022.closure.md" auto docs/EVKX-022.note.md "$sha_ref"
expect 1 FAIL "EVK-EVIDENCE-DEGENERATE-EMPTY (a 0-byte evidence artifact -> FAIL: present is not non-degenerate)" \
    sweep_of "$d"
expect_line 1 "evidence artifact is degenerate" \
    "EVK-EVIDENCE-DEGENERATE-EMPTY names the degeneracy, not just a mismatch" sweep_of "$d"

# EVK-EVIDENCE-DEGENERATE-LABEL — the literal `n/a`: 3 bytes, digests fine, and
# it is a LABEL, which the schema header promised could not pass.
d="$(new_case evk_ev_label)" || exit 2
evk_case "$d" EVKX-023 Task
printf 'n/a' > "$d/evidence/EVKX-023.closure.md"
sha_ref="$(git_touch_commit "$d" "EVKX-023: README cell only" docs/EVKX-023.note.md)"
add_closure "$d" EVKX-023 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-023.closure.md" auto docs/EVKX-023.note.md "$sha_ref"
expect 1 FAIL "EVK-EVIDENCE-DEGENERATE-LABEL (the literal 'n/a' as the whole artifact -> FAIL: a label is not evidence)" \
    sweep_of "$d"

# EVK-EVIDENCE-DEGENERATE-BLANK — whitespace only: non-zero bytes, zero content.
d="$(new_case evk_ev_blank)" || exit 2
evk_case "$d" EVKX-024 Task
printf '                                    \n\n                              \n' > "$d/evidence/EVKX-024.closure.md"
sha_ref="$(git_touch_commit "$d" "EVKX-024: README cell only" docs/EVKX-024.note.md)"
add_closure "$d" EVKX-024 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-024.closure.md" auto docs/EVKX-024.note.md "$sha_ref"
expect_line 1 "no non-whitespace content" \
    "EVK-EVIDENCE-DEGENERATE-BLANK (whitespace-only artifact -> FAIL on content, not on size)" \
    sweep_of "$d"

# EVK-COMMIT-DANGLING — the recorded commit exists in the object store but no
# ref contains it: it was never delivered, so it is not a change record.
d="$(new_case evk_commit_dangling)" || exit 2
evk_case "$d" EVKX-025 Task
sha_ref="$(git_touch_commit "$d" "EVKX-025: README cell only" docs/EVKX-025.note.md)"
( cd "$d" && git reset -q --hard HEAD~1 )
add_closure "$d" EVKX-025 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-025.closure.md" auto docs/EVKX-025.note.md "$sha_ref"
expect 1 FAIL "EVK-COMMIT-DANGLING (a commit contained by no ref -> FAIL: it never reached the judged history)" \
    sweep_of "$d"
expect_line 1 "is contained by no ref" \
    "EVK-COMMIT-DANGLING names the reachability failure" sweep_of "$d"

# EVK-COMMIT-OTHER-BRANCH / golden-FALSE — the §11.4.201(1) false-refusal guard:
# a commit that lives ONLY on another branch IS contained by a ref (a sweep may
# legitimately run on a branch cut before the work landed) and MUST pass.
d="$(new_case evk_commit_other_branch)" || exit 2
evk_case "$d" EVKX-026 Task
sha_ref="$(git_touch_commit "$d" "EVKX-026: README cell only" docs/EVKX-026.note.md)"
( cd "$d" && git branch held-feature "$sha_ref" && git reset -q --hard HEAD~1 )
add_closure "$d" EVKX-026 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-026.closure.md" auto docs/EVKX-026.note.md "$sha_ref"
expect 0 PASS "EVK-COMMIT-OTHER-BRANCH golden-FALSE (commit held only on another branch is not a false refusal)" \
    sweep_of "$d"

# EVK-SUBJECT-CI-WORKFLOW — a workflow file's whole purpose is to run
# commands; `.yml` being in the consumer's non-executable set must not make it
# prose. Same for a build/hook file recognised by NAME.
d="$(new_case evk_subject_ci)" || exit 2
evk_case "$d" EVKX-027 Task
set_conf "$d" "non_executable_extensions" ".md,.txt,.json,.yaml,.yml"
set_conf "$d" "evidence_only_min_evidence_bytes" "40"
sha_ref="$(git_touch_commit "$d" "EVKX-027: adjust what CI runs" .github/workflows/EVKX-027.yml)"
add_closure "$d" EVKX-027 evidence-only config-data "$JUSTIFICATION" \
    "evidence/EVKX-027.closure.md" auto .github/workflows/EVKX-027.yml "$sha_ref"
expect 1 FAIL "EVK-SUBJECT-CI-WORKFLOW (a CI workflow is an execution surface whatever its extension -> FAIL)" \
    sweep_of "$d"
expect_line 1 "CI/execution surface" \
    "EVK-SUBJECT-CI-WORKFLOW names the execution-surface rule" sweep_of "$d"

d="$(new_case evk_subject_hook)" || exit 2
evk_case "$d" EVKX-028 Task
sha_ref="$(git_touch_commit "$d" "EVKX-028: rewire hooks" .pre-commit-config.yaml)"
add_closure "$d" EVKX-028 evidence-only config-data "$JUSTIFICATION" \
    "evidence/EVKX-028.closure.md" auto .pre-commit-config.yaml "$sha_ref"
expect 1 FAIL "EVK-SUBJECT-HOOK-FILE (hook wiring is an execution surface by NAME -> FAIL)" \
    sweep_of "$d"
expect_line 1 "build/execution surface by name" \
    "EVK-SUBJECT-HOOK-FILE names the by-name rule" sweep_of "$d"

# Control: a genuine DATA file with the same declared extensions still passes,
# so the execution-surface rule is not a blanket refusal of .yml/.json.
d="$(new_case evk_subject_data_yaml)" || exit 2
evk_case "$d" EVKX-029 Task
set_conf "$d" "non_executable_extensions" ".md,.txt,.json,.yaml,.yml"
sha_ref="$(git_touch_commit "$d" "EVKX-029: record a documented limit" docs/EVKX-029.data.yml)"
add_closure "$d" EVKX-029 evidence-only known-limit-recorded "$JUSTIFICATION" \
    "evidence/EVKX-029.closure.md" auto docs/EVKX-029.data.yml "$sha_ref"
expect 0 PASS "EVK-SUBJECT-DATA-YAML golden-FALSE (a genuine data .yml under docs/ is still non-executable)" \
    sweep_of "$d"

# EVK-NO-REASON-SET — a live closure with the closed set undeclared must FAIL
# CLOSED (BLIND), never run on an assumed set.
d="$(new_case evk_no_reason_set)" || exit 2
add_item "$d" EVKX-011 Task "Completed (→ Fixed.md)"
write_conf "$d" "non_executable_extensions = .md,.txt,.json"
mk_ratchet "$d"
mk_evidence "$d" "evidence/EVKX-011.closure.md"
git_baseline "$d"
sha_ref="$(git_touch_commit "$d" "EVKX-011: README cell only" docs/EVKX-011.note.md)"
add_closure "$d" EVKX-011 evidence-only prose-doc-only "$JUSTIFICATION" \
    "evidence/EVKX-011.closure.md" auto docs/EVKX-011.note.md "$sha_ref"
expect 2 BLIND "EVK-NO-REASON-SET (evidence-only closure with the closed reason set undeclared -> exit 2, fails closed)" \
    sweep_of "$d"

# EVK-SCHEMA-CHECK — §11.4.241 rung 1: the illegal states are UNREPRESENTABLE,
# so a non-conforming writer cannot even store them.
d="$(new_case evk_schema_check)" || exit 2
evk_case "$d" EVKX-012 Task
refuse_insert() { # <desc> <sql>
    local desc="$1" sql="$2" rc_i=0
    sqlite3 "$d/custody.db" "$sql" >/dev/null 2>&1 || rc_i=$?
    if [ "$rc_i" -ne 0 ]; then
        note "✅ META OK:   EVK-SCHEMA-CHECK refuses ${desc} (exit ${rc_i})"
        pass_n=$((pass_n + 1))
    else
        note "❌ META FAIL: EVK-SCHEMA-CHECK ACCEPTED ${desc} — the closed vocabulary is not a constraint"
        fail_n=$((fail_n + 1)); rc=1
    fi
}
refuse_insert "an out-of-set closure_kind" \
    "INSERT OR REPLACE INTO evidence_closures(item_id,closure_kind,reason_code,justification,evidence_path,evidence_sha256,subject_paths,commit_ref,recorded_by) VALUES('EVKX-012','stub','prose-doc-only','$JUSTIFICATION','evidence/x.md','$(printf 'a%.0s' {1..64})','d.md','abc','fixture');"
refuse_insert "a justification below the anti-label floor" \
    "INSERT OR REPLACE INTO evidence_closures(item_id,closure_kind,reason_code,justification,evidence_path,evidence_sha256,subject_paths,commit_ref,recorded_by) VALUES('EVKX-012','evidence-only','prose-doc-only','docs only','evidence/x.md','$(printf 'a%.0s' {1..64})','d.md','abc','fixture');"
refuse_insert "a non-hex evidence digest" \
    "INSERT OR REPLACE INTO evidence_closures(item_id,closure_kind,reason_code,justification,evidence_path,evidence_sha256,subject_paths,commit_ref,recorded_by) VALUES('EVKX-012','evidence-only','prose-doc-only','$JUSTIFICATION','evidence/x.md','NOT-A-SHA256-DIGEST','d.md','abc','fixture');"
refuse_insert "an empty commit_ref" \
    "INSERT OR REPLACE INTO evidence_closures(item_id,closure_kind,reason_code,justification,evidence_path,evidence_sha256,subject_paths,commit_ref,recorded_by) VALUES('EVKX-012','evidence-only','prose-doc-only','$JUSTIFICATION','evidence/x.md','$(printf 'a%.0s' {1..64})','d.md','','fixture');"

# EVK-MUTANT-BUG / EVK-MUTANT-GUARDED — the §1.1 pair proper. Copy the engine,
# disable ONLY the derivation, and re-run the SAME fixtures: if they now PASS,
# the refusal (not some incidental missing link) is what killed the dodge.
cat > "$TMP/mutant.py" <<'MUT'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("cs", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
mode = sys.argv[2]
if mode == "no-derivation":
    mod.derive_admissible_kind = lambda item, has_guard, cfg: (
        "evidence-only", "MUTANT: derivation disabled")
elif mode == "no-degeneracy":
    # the hole as it stood: a digest match was accepted as evidence
    mod.evidence_degeneracy_gap = lambda path, rel, min_bytes: None
elif mode == "no-reachability":
    # the hole as it stood: a dangling, never-delivered commit was accepted
    mod.git_commit_is_ref_reachable = lambda root, ref: True
elif mode == "no-exec-path-class":
    # the hole as it stood: a CI workflow was "prose" because `.yml` was allowed
    mod.EXECUTABLE_PATH_PREFIXES = ()
    mod.EXECUTABLE_PATH_BASENAMES = ()
elif mode == "no-evidence-binding":
    # the hole as it stood: a behaviour pair's capture was checked for EXISTENCE
    # only, so any readable file (an empty one, a README, another item's
    # capture) satisfied the link
    mod.pair_evidence_gap = lambda *a, **k: None
elif mode == "no-verdict-item-check":
    # the hole as it stood: only the registry row's item_id was joined, so a pair
    # borrowed from another item's work closed this one
    mod.read_verdict_item_ids = lambda conn: {}
elif mode == "no-provenance":
    # the hole as it stood: precondition_provenance/target_identity were read
    # into the facts and never consulted
    _orig_pair_gaps = mod.pair_gaps
    mod.pair_gaps = lambda *a, **k: [
        g for g in _orig_pair_gaps(*a, **k) if g[0] != mod.F_L4_PROVENANCE_MISSING
    ]
else:
    raise SystemExit(f"unknown mutant mode {mode!r}")
sys.exit(mod.main(sys.argv[3:]))
MUT

mutant() { # <dir> [mode]
    python3 "$TMP/mutant.py" "$SWEEP" "${2:-no-derivation}" \
        --config "$1/custody.conf" --root "$1"
}

for pair in "evk_dodge_bug:EVK-MUTANT-BUG (derivation disabled, the Bug dodge PASSES — the refusal is load-bearing)" \
            "evk_dodge_guarded:EVK-MUTANT-GUARDED (derivation disabled, the guarded-Task dodge PASSES — the refusal is load-bearing)"; do
    casedir="${pair%%:*}"; label="${pair#*:}"
    expect 0 PASS "$label" mutant "$TMP/$casedir"
done

# The three holes the adversarial round (2026-12-06) found, each proven
# LOAD-BEARING: neutralise exactly that check and the abuse PASSES again.
for pair in "evk_ev_empty:no-degeneracy:EVK-MUTANT-DEGENERATE (degeneracy check disabled, a 0-byte evidence artifact PASSES — the check is load-bearing)" \
            "evk_ev_label:no-degeneracy:EVK-MUTANT-LABEL-EVIDENCE (degeneracy check disabled, the label 'n/a' PASSES)" \
            "evk_commit_dangling:no-reachability:EVK-MUTANT-DANGLING (reachability disabled, a never-delivered commit PASSES)" \
            "evk_subject_ci:no-exec-path-class:EVK-MUTANT-CI-WORKFLOW (execution-surface classification disabled, the workflow edit PASSES as prose)"; do
    casedir="${pair%%:*}"; rest="${pair#*:}"; mode="${rest%%:*}"; label="${rest#*:}"
    expect 0 PASS "$label" mutant "$TMP/$casedir" "$mode"
done

# ── 17. The ADVERSARIAL round on the BEHAVIOUR path (2026-12-06) ───────────
# Measured finding: the custody store CANNOT tell a harness-written verdict pair
# from a hand-written one — `written_by='harness'` is a literal the schema only
# requires to BE that string, and every other field is free text. Before these
# checks, a pair satisfied the chain with ZERO harness runs by inserting two
# rows and pointing them at ANY readable file: an empty file, this repo's
# README, another item's capture, or nothing at all. Each case below is a
# forgery measured to have got through; each is now refused AND proven
# load-bearing by a mutant that neutralises exactly that check.
#
# HONEST BOUNDARY (§11.4.6), asserted rather than assumed: these checks refute
# the ZERO-EFFORT forgery, not forgery itself. A forger who fabricates two
# CONSISTENT artifacts still passes — see PAIR-FORGERY-BOUNDARY below, which
# asserts that PASS so nobody can later mistake this pair of checks for an
# authorship proof.

# 17a. An existence-only link accepted ANY readable file as evidence.
d="$(new_case pair_unbound)" || exit 2
add_item "$d" FIX-017 Bug "Fixed (→ Fixed.md)"
mk_guard_file "$d" "guards/FIX-017.sh" 1
add_guard "$d" G-FIX-017 FIX-017 "guards/FIX-017.sh"
# mk_evidence writes a REALISTIC-SIZE blob with NO harness header: the shape a
# hand-forged pair leaves behind.
mk_evidence "$d" "evidence/FIX-017.red.txt"; mk_evidence "$d" "evidence/FIX-017.green.txt"
add_verdict "$d" G-FIX-017 FIX-017 RED 1 "fp-A" runtime "evidence/FIX-017.red.txt" 1
add_verdict "$d" G-FIX-017 FIX-017 GREEN 0 "fp-B" runtime "evidence/FIX-017.green.txt" 3
write_conf "$d"; mk_ratchet "$d"
expect 1 FAIL "PAIR-EVIDENCE-UNBOUND (a capture whose header binds to no verdict row -> FAIL: arbitrary text satisfied the link before)" \
    sweep_of "$d"
expect_line 1 "CUSTODY-FINDING[L5-EVIDENCE-UNBOUND]: FIX-017" \
    "PAIR-EVIDENCE-UNBOUND names the unbound capture" sweep_of "$d"

# 17b. A 0-byte capture satisfied the link, so a path typed into the store was
# enough. (The evidence-only path had a degeneracy floor; the behaviour path did
# not — the same gate, two standards.)
d="$(new_case pair_degenerate)" || exit 2
add_item "$d" FIX-017b Bug "Fixed (→ Fixed.md)"
mk_complete_chain "$d" FIX-017b runtime
: > "$d/evidence/FIX-017b.green.txt"      # the capture is EMPTY, the row is not
write_conf "$d"; mk_ratchet "$d"
expect 1 FAIL "PAIR-EVIDENCE-DEGENERATE (the cited GREEN capture is 0 bytes -> FAIL: present is not non-degenerate)" \
    sweep_of "$d"
expect_line 1 "CUSTODY-FINDING[L5-EVIDENCE-DEGENERATE]: FIX-017b" \
    "PAIR-EVIDENCE-DEGENERATE names the empty capture" sweep_of "$d"

# 17c. Only the REGISTRY row's item id was joined, so a pair measured for one
# item closed another.
d="$(new_case pair_borrowed)" || exit 2
add_item "$d" FIX-017c Bug "Fixed (→ Fixed.md)"
mk_guard_file "$d" "guards/FIX-017c.sh" 1
add_guard "$d" G-FIX-017c FIX-017c "guards/FIX-017c.sh"
mk_pair_evidence "$d" "evidence/FIX-017c.red.txt" FIX-017c G-FIX-017c RED 1 "fp-A"
mk_pair_evidence "$d" "evidence/FIX-017c.green.txt" FIX-017c G-FIX-017c GREEN 0 "fp-B"
# the registry says FIX-017c; the two verdict rows say SOMEBODY-ELSE
add_verdict "$d" G-FIX-017c SOMEBODY-ELSE RED 1 "fp-A" runtime "evidence/FIX-017c.red.txt" 1
add_verdict "$d" G-FIX-017c SOMEBODY-ELSE GREEN 0 "fp-B" runtime "evidence/FIX-017c.green.txt" 3
write_conf "$d"; mk_ratchet "$d"
expect 1 FAIL "PAIR-VERDICT-ITEM-MISMATCH (the pair's verdict rows name another item -> FAIL: a borrowed pair closed this item before)" \
    sweep_of "$d"
expect_line 1 "CUSTODY-FINDING[L4-VERDICT-ITEM-MISMATCH]: FIX-017c" \
    "PAIR-VERDICT-ITEM-MISMATCH names the borrowed pair" sweep_of "$d"

# 17d. precondition_provenance / target_identity were collected into the facts
# and NEVER read: a pair with neither satisfied the chain.
d="$(new_case pair_no_provenance)" || exit 2
add_item "$d" FIX-017d Bug "Fixed (→ Fixed.md)"
mk_guard_file "$d" "guards/FIX-017d.sh" 1
add_guard "$d" G-FIX-017d FIX-017d "guards/FIX-017d.sh"
mk_pair_evidence "$d" "evidence/FIX-017d.red.txt" FIX-017d G-FIX-017d RED 1 "fp-A"
mk_pair_evidence "$d" "evidence/FIX-017d.green.txt" FIX-017d G-FIX-017d GREEN 0 "fp-B"
add_verdict "$d" G-FIX-017d FIX-017d RED 1 "fp-A" runtime "evidence/FIX-017d.red.txt" 1 none none
add_verdict "$d" G-FIX-017d FIX-017d GREEN 0 "fp-B" runtime "evidence/FIX-017d.green.txt" 3 none none
write_conf "$d"; mk_ratchet "$d"
expect 1 FAIL "PAIR-PROVENANCE-MISSING (the pair records no precondition provenance and no target identity -> FAIL)" \
    sweep_of "$d"
expect_line 1 "CUSTODY-FINDING[L4-PROVENANCE-MISSING]: FIX-017d" \
    "PAIR-PROVENANCE-MISSING names the missing provenance" sweep_of "$d"

# 17e. GOLDEN-FALSE (§11.4.201(1)): the binding check must NOT be a false
# refuser. A capture shaped like a REAL one — header, then a `##` section, then
# a body, with extra unrelated lines interleaved — passes untouched.
d="$(new_case pair_binding_golden_false)" || exit 2
add_item "$d" FIX-017e Bug "Fixed (→ Fixed.md)"
mk_guard_file "$d" "guards/FIX-017e.sh" 1
add_guard "$d" G-FIX-017e FIX-017e "guards/FIX-017e.sh"
mk_pair_evidence "$d" "evidence/FIX-017e.red.txt" FIX-017e G-FIX-017e RED 1 "fp-A"
mk_pair_evidence "$d" "evidence/FIX-017e.green.txt" FIX-017e G-FIX-017e GREEN 0 "fp-B"
# interleave the kind of noise a real capture carries
printf '## control needle (§11.4.201(7)(b)): the SAME guard against the current artifact\nctl_exit_code: 0\nsubject_working_tree_fingerprint: deadbeef\n## RED output\nFAIL G1 the defect reproduced (rc 1)\n' \
    >> "$d/evidence/FIX-017e.red.txt"
# the verdict rows the captures bind to (without them the case tripped
# L4-NO-VALID-VERDICT-PAIR, so it never exercised the binding check at all)
add_verdict "$d" G-FIX-017e FIX-017e RED 1 "fp-A" runtime "evidence/FIX-017e.red.txt" 1
add_verdict "$d" G-FIX-017e FIX-017e GREEN 0 "fp-B" runtime "evidence/FIX-017e.green.txt" 3
write_conf "$d"; mk_ratchet "$d"
expect 0 PASS "PAIR-BINDING-GOLDEN-FALSE (a properly bound capture with extra capture noise -> PASS; the check is not a false refuser)" \
    sweep_of "$d"

# 17f. THE HONEST BOUNDARY, ASSERTED: a forger who writes two CONSISTENT
# artifacts still passes. This case exists so the pair of checks above can never
# be read as an authorship proof — if a future change makes this FAIL, the
# honest boundary moved and the docs must move with it.
d="$(new_case pair_forgery_boundary)" || exit 2
add_item "$d" FIX-017f Bug "Fixed (→ Fixed.md)"
mk_guard_file "$d" "guards/FIX-017f.sh" 1
add_guard "$d" G-FIX-017f FIX-017f "guards/FIX-017f.sh"
# mk_pair_evidence is exactly what a competent forger writes: the header it
# fabricates is indistinguishable from the recorder's.
mk_pair_evidence "$d" "evidence/FIX-017f.red.txt" FIX-017f G-FIX-017f RED 1 "fp-A"
mk_pair_evidence "$d" "evidence/FIX-017f.green.txt" FIX-017f G-FIX-017f GREEN 0 "fp-B"
add_verdict "$d" G-FIX-017f FIX-017f RED 1 "fp-A" runtime "evidence/FIX-017f.red.txt" 1
add_verdict "$d" G-FIX-017f FIX-017f GREEN 0 "fp-B" runtime "evidence/FIX-017f.green.txt" 3
write_conf "$d"; mk_ratchet "$d"
expect 0 PASS "PAIR-FORGERY-BOUNDARY (a CONSISTENT hand-forged pair still PASSES — file-level trust is NOT an authorship proof; §11.4.6)" \
    sweep_of "$d"

# 17g. Each new check is LOAD-BEARING: neutralise exactly it and the forgery
# PASSES again. A check that cannot be switched off to make the abuse pass is a
# check nobody proved does anything.
for pair in "pair_unbound:no-evidence-binding:PAIR-MUTANT-BINDING (binding disabled, the unbound capture PASSES — the check is load-bearing)" \
            "pair_borrowed:no-verdict-item-check:PAIR-MUTANT-BORROWED (item check disabled, the borrowed pair PASSES)" \
            "pair_no_provenance:no-provenance:PAIR-MUTANT-PROVENANCE (provenance check disabled, the provenance-free pair PASSES)"; do
    casedir="${pair%%:*}"; rest="${pair#*:}"; mode="${rest%%:*}"; label="${rest#*:}"
    expect 0 PASS "$label" mutant "$TMP/$casedir" "$mode"
done

# ── 16. WIRING (§11.4.146(D3)(5), §11.4.205(3)) ─────────────────────────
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
