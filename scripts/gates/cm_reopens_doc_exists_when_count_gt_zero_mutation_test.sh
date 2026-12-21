#!/usr/bin/env bash
# cm_reopens_doc_exists_when_count_gt_zero_mutation_test.sh — §1.1 paired mutation
# test for CM-REOPENS-DOC-EXISTS-WHEN-COUNT-GT-ZERO (§11.4.55).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §1.1 forbids a gate that cannot fail. Each case changes the CONDITION — a real
# reopen event in a real SQLite history and the presence/size/content of the
# per-item document — inside a disposable scratch root. Nothing edits a record the
# gate merely greps (D43): the history and the documents are built from scratch per
# case, so a green case cannot come from a rewritten ledger.
#
# ── Cases (both polarities) ─────────────────────────────────────────────────
#   G1 golden-good        a reopened item WITH its document                  => 0
#   G2 missing-doc        the same item with the document deleted            => 1, named
#   G3 degenerate-doc     the document truncated below the floor             => 1, named
#   G4 wrong-item         the document never names its own id                => 1, named
#   G5 zero-reopens       history present, no reopen events                  => 0 (measured zero)
#   G6 ratchet disclosed  the debt declared in the baseline                  => 0
#   G7 ratchet new-debt   debt the baseline does not declare                 => 1, named
#   G8 false-null guard   an EMPTY history table                             => 2 BLIND
#   G9 no registry        a tree with no store at all                        => 3 SKIP
#   L1 LIVE               the real repository                                => 0 or 2/3
#   M1 gate mutant        file existence ignored; G2 must stop failing       => mutant killed
#   M2 gate mutant        every hot item reported; needle polarity (b) fires => mutant killed
#
# ── Usage / Side-effects ────────────────────────────────────────────────────
#   cm_reopens_doc_exists_when_count_gt_zero_mutation_test.sh [--quiet]
#   One mktemp -d holds every scratch root, removed on every exit path; the
#   repository is READ only. bash, sqlite3, mktemp, python3 (mutant patching).
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §1.1, §11.4.55, §11.4.135, §11.4.201(1)(6), §11.4.18 (guide:
#   docs/scripts/cm_reopens_doc_exists_when_count_gt_zero_mutation_test.md).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 every case behaved as required · 1 at least one did not.
#
# Classification: universal (§11.4.17).

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
GATE_SRC="$HERE/cm_reopens_doc_exists_when_count_gt_zero.sh"
QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1
[ -f "$GATE_SRC" ] || { echo "mutation test: gate missing at $GATE_SRC" >&2; exit 1; }
command -v sqlite3 >/dev/null 2>&1 || { echo "mutation test: sqlite3 absent — this test is INCONCLUSIVE, not PASS" >&2; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cmreo_mut.XXXXXX")" || exit 1
trap 'rm -rf -- "${WORK:?}"' EXIT

PASSN=0; FAILN=0
ok()  { PASSN=$((PASSN + 1)); [ "$QUIET" -eq 1 ] || echo "  ✅ $1"; }
bad() { FAILN=$((FAILN + 1)); echo "  ❌ $1"; }

# make_root <dir> [reopen-id...] — a scratch project whose history records the reopens.
make_root() {
    local d="$1"; shift
    mkdir -p "$d/docs/issues" "$d/docs/findings"
    sqlite3 "$d/docs/workable_items.db" \
        "create table items (atm_id text primary key, status text);
         create table item_history (id integer primary key, atm_id text, event_type text);
         insert into items values ('RB-100','Reopened');
         insert into item_history (atm_id, event_type) values ('RB-100','Opened');" >/dev/null
    local id
    for id in "$@"; do
        sqlite3 "$d/docs/workable_items.db" "insert into item_history (atm_id, event_type) values ('$id','Reopened');" >/dev/null
    done
    printf '# reopens ratchet\n# none declared\n' > "$d/docs/findings/reopens_docs_ratchet.tsv"
}
# write_doc <root> <id> [named-id]
write_doc() {
    local d="$1" id="$2" named="${3:-$2}"
    mkdir -p "$d/docs/issues/$id"
    { echo "# Reopen history — $named"; echo
      local i; for i in $(seq 1 40); do echo "cycle detail $i for $named"; done; } > "$d/docs/issues/$id/Reopens.md"
}
run_gate() { local rc=0; "$GATE_SRC" "$@" --quiet >"$WORK/out.txt" 2>&1 || rc=$?; echo "$rc"; }

# ── G1 golden-good ─────────────────────────────────────────────────────────
R="$WORK/g1"; make_root "$R" RB-100; write_doc "$R" RB-100
rc="$(run_gate --root "$R")"
[ "$rc" = 0 ] && ok "G1 golden-good: a reopened item carrying its document => exit 0" \
    || bad "G1 golden-good: a correct tree exited ${rc}, expected 0 — false-positive refusal (§11.4.201(1))"

# ── G2 the document is the condition ───────────────────────────────────────
R="$WORK/g2"; make_root "$R" RB-100
rc="$(run_gate --root "$R")"
[ "$rc" = 1 ] && ok "G2 mutation: the per-item document deleted => exit 1" \
    || bad "G2 mutation: a missing Reopens.md exited ${rc}, expected 1 — the gate is decoration"
grep -q "MISSING-DOC.*RB-100" "$WORK/out.txt" && ok "G2 names the item (MISSING-DOC RB-100)" || bad "G2 did not name RB-100"

# ── G3 a stub document is not a document ───────────────────────────────────
R="$WORK/g3"; make_root "$R" RB-100; mkdir -p "$R/docs/issues/RB-100"; printf 'RB-100\n' > "$R/docs/issues/RB-100/Reopens.md"
rc="$(run_gate --root "$R")"
[ "$rc" = 1 ] && ok "G3 mutation: a 6-byte stub document => exit 1" \
    || bad "G3 mutation: a stub exited ${rc}, expected 1"
grep -q "DEGENERATE-DOC.*RB-100" "$WORK/out.txt" && ok "G3 names the class (DEGENERATE-DOC)" || bad "G3 did not name DEGENERATE-DOC"

# ── G4 a document naming the wrong item ────────────────────────────────────
R="$WORK/g4"; make_root "$R" RB-100; write_doc "$R" RB-100 RB-999
rc="$(run_gate --root "$R")"
[ "$rc" = 1 ] && ok "G4 mutation: the document never names its own id => exit 1" \
    || bad "G4 mutation: a wrong-item document exited ${rc}, expected 1"
grep -q "WRONG-ITEM.*RB-100" "$WORK/out.txt" && ok "G4 names the class (WRONG-ITEM)" || bad "G4 did not name WRONG-ITEM"

# ── G4b-G4f the id is matched as a WHOLE id, never a substring (review r4 of vehicle/gates-main, §11.4.276(C)) ──
for pair in "G4b:RB-1000" "G4c:XRB-100" "G4d:ZRB-1009"; do
    g="${pair%%:*}"; named="${pair#*:}"
    R="$WORK/$g"; make_root "$R" RB-100; write_doc "$R" RB-100 "$named"
    rc="$(run_gate --root "$R")"
    [ "$rc" = 1 ] && grep -q "WRONG-ITEM.*RB-100" "$WORK/out.txt" \
        && ok "$g mutation: a document naming only $named never names RB-100 => exit 1, WRONG-ITEM" \
        || bad "$g mutation: a document naming only $named exited ${rc} (expected 1 with WRONG-ITEM RB-100) — id matched as a substring"
done
# an id containing an ERE metacharacter is matched literally: RB-1.0's document naming only RB-100 is WRONG-ITEM
R="$WORK/g4e"; make_root "$R" RB-1.0; write_doc "$R" RB-1.0 RB-100
rc="$(run_gate --root "$R")"
[ "$rc" = 1 ] && grep -q "WRONG-ITEM.*RB-1\.0" "$WORK/out.txt" \
    && ok "G4e mutation: RB-1.0's document naming only RB-100 => exit 1, WRONG-ITEM (metacharacter literal)" \
    || bad "G4e mutation: RB-1.0's document naming only RB-100 exited ${rc} (expected 1 with WRONG-ITEM RB-1.0)"
# negative (the §11.4.201(1) guard): the id written only between punctuation, never beside a space or a line edge,
# still names the item (a boundary narrowed to spaces and line edges would refuse it)
R="$WORK/g4f"; make_root "$R" RB-100; mkdir -p "$R/docs/issues/RB-100"
{ echo "# Reopen history"; echo; for i in $(seq 1 40); do echo "cycle detail $i"; done; printf 'see (RB-100).\n[RB-100]:'; } > "$R/docs/issues/RB-100/Reopens.md"
rc="$(run_gate --root "$R")"
[ "$rc" = 0 ] && ok "G4f negative: RB-100 written only as '(RB-100).' and '[RB-100]:' still names the item => exit 0" \
    || bad "G4f negative: a document naming '(RB-100).' and '[RB-100]:' exited ${rc}, expected 0 — false-positive refusal"

# ── G5 no reopens at all is a MEASURED zero, not a skip ────────────────────
R="$WORK/g5"; make_root "$R"
rc="$(run_gate --root "$R")"
[ "$rc" = 0 ] && ok "G5 polarity: a history with no reopen event => exit 0 (measured zero)" \
    || bad "G5 polarity: a reopen-free history exited ${rc}, expected 0"

# ── G6/G7 the ratchet ─────────────────────────────────────────────────────
R="$WORK/g6"; make_root "$R" RB-100
printf 'MISSING-DOC\tRB-100\n' >> "$R/docs/findings/reopens_docs_ratchet.tsv"
rc="$(run_gate --root "$R")"
[ "$rc" = 0 ] && ok "G6 ratchet: debt the baseline declares => exit 0 (disclosed)" \
    || bad "G6 ratchet: disclosed debt exited ${rc}, expected 0"
grep -q "DISCLOSED" "$WORK/out.txt" && ok "G6 still DISCLOSES the debt" || bad "G6 hid the disclosed debt"

R="$WORK/g7"; make_root "$R" RB-100 RB-200
printf 'MISSING-DOC\tRB-100\n' >> "$R/docs/findings/reopens_docs_ratchet.tsv"
rc="$(run_gate --root "$R")"
[ "$rc" = 1 ] && ok "G7 ratchet: a NEW identity (RB-200) beyond the baseline => exit 1" \
    || bad "G7 ratchet: new debt exited ${rc}, expected 1"
grep -q "NEW-DEBT.*RB-200" "$WORK/out.txt" && ok "G7 names the new identity (NEW-DEBT RB-200)" || bad "G7 did not name RB-200"

# ── G8 an empty history is BLIND, never clean ──────────────────────────────
R="$WORK/g8"; mkdir -p "$R/docs/issues" "$R/docs/findings"
sqlite3 "$R/docs/workable_items.db" "create table items (atm_id text primary key, status text); create table item_history (id integer primary key, atm_id text, event_type text);"
rc="$(run_gate --root "$R")"
[ "$rc" = 2 ] && ok "G8 false-null: an EMPTY history table => exit 2 BLIND, never a vacuous PASS" \
    || bad "G8 false-null: an empty history exited ${rc}, expected 2"

# ── G9 no registry at all => SKIP ──────────────────────────────────────────
R="$WORK/g9"; mkdir -p "$R/docs"
rc="$(run_gate --root "$R")"
[ "$rc" = 3 ] && ok "G9 no-registry: a tree tracking no workable items => exit 3 SKIP, never PASS" \
    || bad "G9 no-registry: expected exit 3, got ${rc}"

# ── L1 the real repository ─────────────────────────────────────────────────
rc=0
"$GATE_SRC" --root "$REPO" --quiet >"$WORK/live.txt" 2>&1 || rc=$?
case "$rc" in
    0) ok "L1 live: the real repository PASSes (reopen debt disclosed by its checked-in baseline)" ;;
    2) ok "L1 live: the real repository is BLIND here — an honest non-verdict, not a PASS" ;;
    3) ok "L1 live: the real repository SKIPs (no workable-items registry) — an honest SKIP" ;;
    *) bad "L1 live: the real repository exited ${rc}, expected 0, 2 or 3" ;;
esac

# ── M1 mutant: file existence ignored → G2 must stop failing ───────────────
MUT="$WORK/mut_missing.sh"
python3 - "$GATE_SRC" "$MUT" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
s = open(src).read()
before = s
s = s.replace('''            printf 'MISSING-DOC\\t%s\\n' "$id" >> "$out"; continue''',
              '''            : ; continue''')
assert s != before, "mutant M1 did not apply: the MISSING-DOC branch moved"
open(dst, "w").write(s)
PY
chmod +x "$MUT"
R="$WORK/g2"
rc_m1="$( "$MUT" --root "$R" --quiet >"$WORK/m1.txt" 2>&1; echo $? )"
if [ "$rc_m1" = 1 ]; then
    bad "M1 gate mutant SURVIVED: with MISSING-DOC detection removed the gate still exited 1 — G2 is not load-bearing"
else
    ok "M1 gate mutant killed: removing MISSING-DOC detection changes the verdict (exit ${rc_m1}), so G2 detects it"
fi

# ── M2 mutant: report every hot item regardless → needle must catch it ────
MUT2="$WORK/mut_all.sh"
python3 - "$GATE_SRC" "$MUT2" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
s = open(src).read()
before = s
s = s.replace('''        if [ ! -f "$doc" ]; then
            printf 'MISSING-DOC\\t%s\\n' "$id" >> "$out"; continue
        fi''',
              '''        printf 'MISSING-DOC\\t%s\\n' "$id" >> "$out"; continue''')
assert s != before, "mutant M2 did not apply: the document branch moved"
open(dst, "w").write(s)
PY
chmod +x "$MUT2"
R="$WORK/g1"
rc_m2="$( "$MUT2" --root "$R" --quiet >"$WORK/m2.txt" 2>&1; echo $? )"
if [ "$rc_m2" = 2 ] && grep -qE "control needle FAILED polarity \\((a|b)\\)" "$WORK/m2.txt"; then
    ok "M2 gate mutant killed: an always-reporting census trips the needle guard ($(grep -oE 'polarity \((a|b)\)' "$WORK/m2.txt" | head -1)) and exits 2"
else
    bad "M2 gate mutant SURVIVED: an always-reporting census answered exit ${rc_m2} with no needle guard firing"
fi

echo
if [ "$FAILN" -eq 0 ]; then
    echo "  $PASSN/$PASSN cases GREEN — the gate is pair-mutation-proven (§1.1)"
    exit 0
fi
echo "  $PASSN passed, $FAILN FAILED — the gate is NOT pair-mutation-proven"
exit 1
