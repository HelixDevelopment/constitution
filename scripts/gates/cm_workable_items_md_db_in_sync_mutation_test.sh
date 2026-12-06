#!/usr/bin/env bash
# cm_workable_items_md_db_in_sync_mutation_test.sh — §1.1 paired mutation test for
# CM-WORKABLE-ITEMS-MD-DB-IN-SYNC (§11.4.93 / §11.4.95).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §1.1 forbids a gate that cannot fail. Each case below changes the CONDITION the
# gate asserts — a real SQLite store whose rendered documents do or do not carry an
# item — inside a disposable scratch root, and requires the gate to answer for that
# condition. Nothing here edits a record the gate reads (D43): the store and the
# documents are built from scratch per case, so a passing case cannot be the result
# of a rewritten ledger.
#
# ── Cases (both polarities) ─────────────────────────────────────────────────
#   G1 golden-good       store + fully rendered documents                     => 0
#   G2 open-missing      one NON-TERMINAL item withheld from Issues.md       => 1, named
#   G3 closed-missing    one TERMINAL item withheld from Fixed.md            => 1, named
#   G4 ratchet disclosed the same debt declared in the baseline              => 0
#   G5 ratchet new-debt  baseline declares one id, the tree drifts elsewhere => 1, named
#   G6 false-null guard  an EMPTY store                                      => 2 BLIND
#   G7 no documents      neither tracker exists                              => 3 SKIP
#   G8 missing store     --db names a store that is not there                => 2
#   G9 malformed baseline a baseline row with no <class>TAB<id>              => 2
#   L1 LIVE              the real repository                                 => 0 or 2/3, never a silent PASS
#   M1 gate mutant       the join neutered; G2 must stop failing             => mutant killed
#   M2 gate mutant       every item reported as debt; needle polarity (b)    => mutant killed
#
# ── Usage / Side-effects ────────────────────────────────────────────────────
#   cm_workable_items_md_db_in_sync_mutation_test.sh [--quiet]
#   One mktemp -d holds every scratch root, removed on every exit path; the
#   repository is READ only. bash, sqlite3, mktemp, python3 (gate-mutant patching).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §1.1, §11.4.93, §11.4.95, §11.4.135 (ratchet), §11.4.201(1)(6), §11.4.18 (guide:
#   docs/scripts/cm_workable_items_md_db_in_sync_mutation_test.md).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 every case behaved as required · 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
GATE_SRC="$HERE/cm_workable_items_md_db_in_sync.sh"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1
[ -f "$GATE_SRC" ] || { echo "mutation test: gate missing at $GATE_SRC" >&2; exit 1; }
command -v sqlite3 >/dev/null 2>&1 || { echo "mutation test: sqlite3 absent, the SSoT cannot be built — this test is INCONCLUSIVE, not PASS" >&2; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cmwidb_mut.XXXXXX")" || exit 1
trap 'rm -rf -- "${WORK:?}"' EXIT

PASSN=0; FAILN=0
ok()  { PASSN=$((PASSN + 1)); [ "$QUIET" -eq 1 ] || echo "  ✅ $1"; }
bad() { FAILN=$((FAILN + 1)); echo "  ❌ $1"; }

# make_root <dir> — a scratch project with a real SQLite SSoT and both documents.
make_root() {
    local d="$1"
    mkdir -p "$d/docs/findings"
    sqlite3 "$d/docs/workable_items.db" \
        "create table items (atm_id text primary key, status text);
         insert into items values
           ('TB-001','Queued'),
           ('TB-002','In progress'),
           ('TB-003','Fixed (→ Fixed.md)');"
    printf '# Issues\n\n## TB-001 — one\n\n**Status:** Queued\n\n## TB-002 — two\n\n**Status:** In progress\n' > "$d/docs/Issues.md"
    printf '# Fixed\n\n## TB-003 — three\n\n**Status:** Fixed\n' > "$d/docs/Fixed.md"
    printf '# md_db_sync_ratchet.tsv\n# none declared\n' > "$d/docs/findings/md_db_sync_ratchet.tsv"
}

run_gate() { # <args...> — writes output to $WORK/out.txt, prints the exit code
    local rc=0
    "$GATE_SRC" "$@" --quiet >"$WORK/out.txt" 2>&1 || rc=$?
    echo "$rc"
}

# ── G1 golden-good ─────────────────────────────────────────────────────────
R="$WORK/g1"; make_root "$R"
rc="$(run_gate --root "$R")"
[ "$rc" = 0 ] && ok "G1 golden-good: a store whose every item is rendered => exit 0" \
    || bad "G1 golden-good: a consistent tree exited ${rc}, expected 0 — false-positive refusal (§11.4.201(1))"

# ── G2 the condition: one open item withheld ───────────────────────────────
R="$WORK/g2"; make_root "$R"
printf '# Issues\n\n## TB-001 — one\n\n**Status:** Queued\n' > "$R/docs/Issues.md"
rc="$(run_gate --root "$R")"
[ "$rc" = 1 ] && ok "G2 mutation: TB-002 withheld from Issues.md => exit 1" \
    || bad "G2 mutation: a missing open item exited ${rc}, expected 1 — the gate is decoration"
grep -q "OPEN-MISSING.*TB-002" "$WORK/out.txt" && ok "G2 names the withheld identity (OPEN-MISSING TB-002)" || bad "G2 did not name TB-002"

# ── G3 the condition: one terminal item withheld ───────────────────────────
R="$WORK/g3"; make_root "$R"
printf '# Fixed\n\nnothing here yet\n' > "$R/docs/Fixed.md"
rc="$(run_gate --root "$R")"
[ "$rc" = 1 ] && ok "G3 mutation: TB-003 withheld from Fixed.md => exit 1" \
    || bad "G3 mutation: a missing terminal item exited ${rc}, expected 1"
grep -q "CLOSED-MISSING.*TB-003" "$WORK/out.txt" && ok "G3 names the withheld identity (CLOSED-MISSING TB-003)" || bad "G3 did not name TB-003"

# ── G4 ratchet: disclosed debt does NOT fail ───────────────────────────────
R="$WORK/g4"; make_root "$R"
printf '# Issues\n\n## TB-001 — one\n' > "$R/docs/Issues.md"
printf 'OPEN-MISSING\tTB-002\n' >> "$R/docs/findings/md_db_sync_ratchet.tsv"
rc="$(run_gate --root "$R")"
[ "$rc" = 0 ] && ok "G4 ratchet: debt the baseline already declares => exit 0 (disclosed, not a FAIL)" \
    || bad "G4 ratchet: disclosed debt exited ${rc}, expected 0 — the ratchet would be permanently red"
grep -q "DISCLOSED" "$WORK/out.txt" && ok "G4 still DISCLOSES the debt (never silent)" || bad "G4 hid the disclosed debt"

# ── G5 ratchet: NEW debt beyond the baseline fails ─────────────────────────
R="$WORK/g5"; make_root "$R"
printf '# Issues\n\n## TB-001 — one\n' > "$R/docs/Issues.md"
printf '# Fixed\n\nnothing here yet\n' > "$R/docs/Fixed.md"
printf 'OPEN-MISSING\tTB-002\n' >> "$R/docs/findings/md_db_sync_ratchet.tsv"
rc="$(run_gate --root "$R")"
[ "$rc" = 1 ] && ok "G5 ratchet: a NEW identity (TB-003) beyond the baseline => exit 1 (the disease cannot grow)" \
    || bad "G5 ratchet: new debt exited ${rc}, expected 1"
grep -q "NEW-DEBT.*TB-003" "$WORK/out.txt" && ok "G5 names the NEW identity (NEW-DEBT TB-003)" || bad "G5 did not name the new identity"

# ── G6 false-null: an EMPTY store is BLIND, never clean ────────────────────
R="$WORK/g6"; mkdir -p "$R/docs/findings"
sqlite3 "$R/docs/workable_items.db" "create table items (atm_id text primary key, status text);"
printf '# Issues\n' > "$R/docs/Issues.md"; printf '# Fixed\n' > "$R/docs/Fixed.md"
rc="$(run_gate --root "$R")"
[ "$rc" = 2 ] && ok "G6 false-null: an empty SSoT => exit 2 BLIND, never a vacuous PASS" \
    || bad "G6 false-null: an empty store exited ${rc}, expected 2"

# ── G7 no documents at all => SKIP ─────────────────────────────────────────
R="$WORK/g7"; mkdir -p "$R/docs/findings"
sqlite3 "$R/docs/workable_items.db" "create table items (atm_id text primary key, status text); insert into items values ('TB-001','Queued');"
rc="$(run_gate --root "$R")"
[ "$rc" = 3 ] && ok "G7 no-documents: a tree with no tracker => exit 3 SKIP, never PASS" \
    || bad "G7 no-documents: expected exit 3, got ${rc}"

# ── G8 an explicitly named store that is not there ─────────────────────────
R="$WORK/g8"; make_root "$R"
rc="$(run_gate --root "$R" --db "$R/docs/nope.db")"
[ "$rc" = 2 ] && ok "G8 missing store: an absent --db => exit 2 (unmeasurable, not a pass)" \
    || bad "G8 missing store: expected exit 2, got ${rc}"

# ── G9 a malformed baseline must not silently accept debt ──────────────────
R="$WORK/g9"; make_root "$R"
printf '# Issues\n\n## TB-001 — one\n' > "$R/docs/Issues.md"
printf 'this-row-has-no-tab\n' >> "$R/docs/findings/md_db_sync_ratchet.tsv"
rc="$(run_gate --root "$R")"
[ "$rc" = 2 ] && ok "G9 malformed baseline: a row with no <class>TAB<id> => exit 2, never a silent accept" \
    || bad "G9 malformed baseline: expected exit 2, got ${rc}"

# ── L1 the real repository ─────────────────────────────────────────────────
rc=0
"$GATE_SRC" --root "$REPO" --quiet >"$WORK/live.txt" 2>&1 || rc=$?
case "$rc" in
    0) ok "L1 live: the real repository PASSes (all drift disclosed by the checked-in baseline)" ;;
    2) ok "L1 live: the real repository is BLIND here (an honest non-verdict, not a PASS)" ;;
    3) ok "L1 live: the real repository SKIPs (no tracker documents) — an honest SKIP" ;;
    *) bad "L1 live: the real repository exited ${rc}, expected 0, 2 or 3" ;;
esac

# ── M1 mutant: neuter the join → G2 must stop failing ──────────────────────
MUT="$WORK/mut_join.sh"
python3 - "$GATE_SRC" "$MUT" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
s = open(src).read()
before = s
s = s.replace('$COMM -23 "$workdir/open.ids"   "$workdir/iss.ids"', 'true')
assert s != before, "mutant M1 did not apply: the join line moved"
open(dst, "w").write(s)
PY
chmod +x "$MUT"
R="$WORK/g2"
rc="$(run_gate --root "$R")"; rc_m1="$( "$MUT" --root "$R" --quiet >"$WORK/m1.txt" 2>&1; echo $? )"
if [ "$rc_m1" = 1 ]; then
    bad "M1 gate mutant SURVIVED: with the open-side join neutered the gate still exited 1 — G2 is not load-bearing"
else
    ok "M1 gate mutant killed: neutering the open-side join changes the verdict (exit ${rc_m1}), so G2 detects it"
fi

# ── M2 mutant: report every item as debt → needle polarity (b) must kill it ─
MUT2="$WORK/mut_all.sh"
python3 - "$GATE_SRC" "$MUT2" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
s = open(src).read()
before = s
s = s.replace('$COMM -23 "$workdir/open.ids"   "$workdir/iss.ids"',
              'cat "$workdir/open.ids"')
assert s != before, "mutant M2 did not apply: the join line moved"
open(dst, "w").write(s)
PY
chmod +x "$MUT2"
R="$WORK/g1"
rc_m2="$( "$MUT2" --root "$R" --quiet >"$WORK/m2.txt" 2>&1; echo $? )"
# An always-reporting join is caught by whichever needle polarity sees it first: with the
# open-side join replaced by `cat`, even a RENDERED item is reported, so polarity (a)'s
# "unrelated identities reported" check fires before (b) can. MEASURED 2026-12-08: the
# first version of this assertion demanded (b) specifically and reported a KILLED mutant
# as surviving — an assertion bug, not a gate bug. Either guard firing is a kill.
if [ "$rc_m2" = 2 ] && grep -qE "control needle FAILED polarity \((a|b)\)" "$WORK/m2.txt"; then
    ok "M2 gate mutant killed: an always-reporting join trips the needle guard ($(grep -oE 'polarity \((a|b)\)' "$WORK/m2.txt" | head -1)) and exits 2"
else
    bad "M2 gate mutant SURVIVED: an always-reporting join answered exit ${rc_m2} with no needle guard firing"
fi

echo
if [ "$FAILN" -eq 0 ]; then
    echo "  $PASSN/$PASSN cases GREEN — the gate is pair-mutation-proven (§1.1)"
    exit 0
fi
echo "  $PASSN passed, $FAILN FAILED — the gate is NOT pair-mutation-proven"
exit 1
