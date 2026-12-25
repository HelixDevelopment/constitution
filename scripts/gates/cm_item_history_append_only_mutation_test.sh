#!/usr/bin/env bash
# cm_item_history_append_only_mutation_test.sh — paired §1.1 meta-test for
# cm_item_history_append_only.sh (CM-ITEM-HISTORY-APPEND-ONLY).
#
# ── Purpose ─────────────────────────────────────────────────────────────────
# Builds REAL git repositories holding REAL SQLite workable-items databases in a
# scratch directory (§11.4.289 — no doubles), runs the real gate on each, and
# then re-runs every case against one-place mutant copies of the gate. A mutant
# must change the verdict of the case named as its killer, in BOTH directions:
# a mutant that stops failing a real append-only violation, and a mutant that
# fails a legitimate shape (the §11.4.201(1) false-positive guard).
#
# Cases (expected exit code of the gate):
#   H1  vehicle appends two rows in two commits                         -> 0
#   H2  vehicle edits a Reopened row's on_date, then appends (edit is
#       NOT in the last commit)                                         -> 1
#   H3  edit of a row only in the working tree                         -> 1
#   H4  vehicle deletes a row                                           -> 1
#   H5  genuine correct-history-evidence pair (closure row's
#       evidence_path + the audit row the command appends)              -> 0
#   H6  the same, audit row naming the wrong old value (forged)         -> 1
#   H7  the same shape on a Reopened (non-closure) row                  -> 1
#   H8  edit then restore in two commits, correction row appended
#       (the 1310/1361 shape of review r2 F3)                           -> 0
#   H9  a row inserted into a gap below the base high-water mark        -> 1
#   H10 the table rebuilt without its `reason` column                   -> 1
#   H11 no database in the repository                                   -> 3
#   H12 a database in a directory that is not a git work tree           -> 2
#   H13 the base blob at the database path is not an SQLite file        -> 2
#   H14 on the trunk, the last commit edits a row                       -> 1
#   H15 on the trunk, the edit is two commits back, --base names the
#       commit before it                                                -> 1
#   H16 a column is added (schema migration) and a row appended         -> 0
#   H17 HR1 of review r2: row 1310 of a copy of the REAL tracked
#       database edited in place to its date-only form                  -> 1
#   H17b the same real database with one row appended                   -> 0
#   H18 --base names no commit                                          -> 2
#   H20 the database is tracked at HEAD and gone from the working tree  -> 1
#   H21 the working-tree database file is byte-identical to HEAD and the
#       edit lives only in its -wal file                                 -> 1
#   H22 vehicle removes the database from the repository                -> 1
#   H23 vehicle rebuilds item_history with a duplicated id              -> 2
#   H24 HEAD shares no history with the trunk; no database anywhere,
#       the trunk tip included                                          -> 3
#   H25 HEAD shares no history with the trunk; the trunk tip holds the
#       database, HEAD and the working tree do not                       -> 2
#   H26 HEAD shares no history with the trunk; HEAD holds the database  -> 2
#   Review round 4 (R2): one negative case per condition of a sanctioned
#   correction, each a correction pair that is genuine except in one place:
#   H27 the audit row belongs to another item                           -> 1
#   H28 the audit row is not by AI                                      -> 1
#   H29 the audit row's evidence_path is not the new value              -> 1
#   H30 the matching audit row is already in the base; none appended    -> 1
#   H31 the pair also changes another column of the row (reason)        -> 1
#   H32 the audit row is not an Updated row                             -> 1
#   H33 the audit reason runs on past the prefix without " reason="     -> 1
#   H34 the audit reason names another event                            -> 1
#   H36 the audit reason names another row id                           -> 1
#   H35a/b/c a genuine correction on an Implemented / Completed /
#       Obsolete row                                                    -> 0
#   H37 two corrections of one row in one judged range (R3 (d))         -> 0
#   H38 a correction, then a plain edit of the same row                 -> 1
#   H39 a blank appended to evidence_path, no audit row                 -> 1
#   Review round 4 (R3): base selection.
#   H40/H41 no local trunk; only refs/remotes/{origin,github}/main      -> 1
#   H41s remote name holds a slash (team/fork/main) -> 1 ; H41x an older origin/dev is no trunk -> 0
#   H42 no trunk ref anywhere; HEAD on a vehicle (BLIND, never guess)   -> 2
#   H43 a fast-forward landing of edit + append on the trunk            -> 1
#   H44 a fast-forward landing of edit + restore (net zero)             -> 0
#   H45/H46 unpushed direct trunk commits ahead of origin/main: an edit
#       (-> 1) and an edit restored in the next commit (-> 0)
#   H48 a detached HEAD at the vehicle tip                              -> 1
#   H49 trunk tips disagree (one remote still at the base)              -> 1
#   H50 the trunk reset back: its reflog tip is not a base              -> 0
#   H51 a BLOB evidence_path in the base                                -> 1
#   H52 a BLOB reason in the appended audit row                         -> 1
#   H53 the base blob is EMPTY (not an SQLite database)                 -> 2
#   Review round 4 (R3), base selection on the trunk, one case per condition
#   of the reflog branch and per fallback (the GREEN run showed H14 no longer
#   reaches the first-parent fallback: the reflog branch now answers first):
#   H54 on the trunk, no reflog (expired), last commit edits a row      -> 1
#   H55 the trunk reset back to an edit: its reflog tip is a descendant -> 1
#   H56 no local trunk; HEAD detached at origin/main, an edit last      -> 1
#   H57 the trunk reflog's previous entry IS HEAD (reflog delete)      -> 1
#   H58 HEAD detached in the middle of the trunk (local trunk ahead):
#       judged by its first parent, which only appended                 -> 0
#   H59 HEAD shares no history with the trunk (an orphan branch)       -> 2
#   H60 one trunk ref shares no history, the local trunk does: that ref
#       is left out (NOTE) and the vehicle is judged                    -> 1
#   H61 HEAD merges two unrelated histories, a trunk ref in each: the
#       merge-bases have no common ancestor                             -> 2
#   H62 --trunk origin/main (a path-like name) names one commit: a
#       remote's branch origin/main (x/origin/main) is not added        -> 0
#
# Mutants (one-place copies of the gate; a name ending in N also switches the
# control needle off, so the fixture case — not the needle — has to catch it):
#   GM0   identity                                     -> no case changes
#   GMN   needle switched off alone                    -> no case changes
#         (equivalent by design: the needle guards against a broken
#          comparator; GM1 vs GM1N below shows that it does)
#   GM1   in-place edit check off (needle on)          -> H2 becomes BLIND
#   GM1N  in-place edit check off                      -> H2 H3 H14 H15 H17
#   GM2N  deletion check off                           -> H4
#   GM3N  high-water-mark check off                    -> H9
#   GM4N  dropped-column check off                     -> H10
#   GM5N  correction: old value not checked            -> H6
#   GM6N  correction: closure event not required       -> H7
#   GM7N  correction never accepted (over-strict)      -> H5
#   GM8N  added columns compared too (over-strict)     -> H16
#   GM9   working tree never compared                  -> H3 H20 H21
#   GM10  -wal file ignored                            -> H21
#   GM11  trunk merge-base ignored (first parent only) -> H2
#   GM12  first-parent fallback removed                -> H54 H55 H56 H57 (review r4: H14
#         no longer reaches the fallback, the reflog branch answers it first)
#   GM13  absent database reported as PASS             -> H11
#   GM14  --base ignored                               -> H15 H18
#   GM15  database removed at HEAD is only a note      -> H22
#   GM16  working-tree database removal not failed     -> H20
#   GM17  comparator error mapped to PASS              -> H23
#   GM18  SQLite-header check on the base blob removed -> H53 (review r4: it was
#         recorded EQUIVALENT in rounds 1-3 because H13's non-empty non-SQLite
#         blob is BLIND anyway; an EMPTY blob opens as an empty database and the
#         mutant PASSes, so it is not equivalent).
#   GM19  base not consulted before the SKIP decision
#         (the defect the first run of this test found) -> H22
#   GM20  trunk tip not consulted when there is no
#         merge-base (SKIP instead of BLIND)            -> H25
#   GM21  SKIP never taken when there is no merge-base
#         (BLIND on a project with no database)         -> H24
#   GM22  missing merge-base not reported (BLIND)       -> H25 H26
#   Review round 4 (R2), the reviewer's mutants (AHR*) and our own (AHM*, CW*):
#   AHR1N audit row's item not compared               -> H27
#   AHR2N audit row's author not compared             -> H28
#   AHR3N the chain's end value not compared          -> H29 H38
#   AHR4N an audit row may be used twice              -> EQUIVALENT, recorded:
#         the expected reason embeds "history_id=<rid> event=", so one audit
#         row matches the steps of one row only; each row id is judged once;
#         one chain walk is a single forward pass over the appended rows.
#   AHR5N every row of T counts as appended           -> H30
#   AHR6N evidence_path need only be among the diffs  -> H31
#   AHM1N audit row's event type not compared         -> H32
#   AHM2N reason may run on past the prefix           -> H33
#   AHM3N expected event fixed to Fixed               -> H35a H35b H35c
#   AHM4N Obsolete dropped from the closure events    -> H35c
#   AHM5N expected row id fixed to 3                  -> H36 H5
#   AHM7N expected event fixed to Implemented         -> H34 H5
#   CW2N  a chain step does not advance the value     -> H5 H37
#   CW3N  a chain of zero steps accepted              -> H39
#   GM23  judge: crash without VIOL not BLIND         -> EQUIVALENT alone
#   GM24N chain values not type-checked               -> H51 (1 -> 2: crash, BLIND)
#   AHM6N audit reason not type-checked               -> H52 (1 -> 2: crash, BLIND)
#   GM2324, GM23AHM6: GM23 together with GM24N / AHM6N -> H51 / H52 (1 -> 0):
#         the crash guard is what keeps a comparator crash from passing.
#   Review round 4 (R3), base selection (all our own):
#   BM1   remote-tracking trunk refs ignored          -> H40 H41 H45 H46
#   BM2   reflog previous trunk tip ignored           -> H43 H44
#   BM3   no trunk ref is not reported (first parent) -> H42
#   BM4   first merge-base taken, not the oldest      -> H49
#   BM5   reflog tip used without the ancestry check  -> H50
#   BM6   reflog tip equal to HEAD not excluded       -> H57
#   BM7   reflog used when HEAD is not the trunk tip  -> H58
#   BM8   local trunk branch not collected            -> H2 (1 -> 2: no trunk, BLIND)
#   BM9   no shared history not reported (BLIND)      -> H59
#   BM10  vehicle judged by its first parent          -> H2 (1 -> 0)
#   BM11  BLIND when any trunk ref shares no history  -> H60 (1 -> 2)
#   BM12  no common ancestor of the merge-bases not
#         reported (falls back to the first parent)  -> H61 (2 -> 0)
#   BM13  path-like --trunk also collects remotes     -> H62 (0 -> 1)
#   BM14  empty line from for-each-ref not skipped    -> EQUIVALENT, recorded: for-each-ref
#         --format='%(refname)' prints one non-empty refname per ref, never an empty line.
#   The '|| [ -z "$OLDEST" ]' half of the octopus test has no mutant of its own: git merge-base
#   --octopus that exits 0 always prints a commit; the guard only keeps an empty value from being used.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_item_history_append_only_mutation_test.sh
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   The gate next to this script, and the real tracked docs/workable_items.db
#   of the repository two levels up (read with `git cat-file`, for H17/H17b;
#   when it is not there, H17/H17b are reported SKIPPED by name, never passed).
#   No environment variable affects the result (the engine's history_effects.json is read from the repository).
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   `PASS:` / `FAIL:` lines, then `SUMMARY pass=N fail=M` and, on success,
#   `MUTATION PAIR VALID`.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   A private `mktemp -d` holding the fixture repositories and mutant copies
#   (removed on exit); the real repository is only read. git runs with the
#   system and global configuration switched off (GIT_CONFIG_NOSYSTEM=1,
#   GIT_CONFIG_GLOBAL=/dev/null) so a host hook or signing setting cannot
#   change a fixture, and GIT_CEILING_DIRECTORIES stops repository discovery
#   at the scratch dir. bash, git, python3 (sqlite3), mktemp, cmp.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §1.1, §11.4.34, §11.4.93, §11.4.113, §11.4.201(1)/(6), §11.4.273,
#   §11.4.289, §11.4.18 (guide: docs/scripts/cm_item_history_append_only_mutation_test.md).
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 every case holds and every mutant is caught (or recorded equivalent) ·
#   1 a case or a mutation failed · 2 environment error.
#
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
GATE="$HERE/cm_item_history_append_only.sh"
for dep in git python3 mktemp cmp; do
    command -v "$dep" >/dev/null 2>&1 || { echo "BLIND: '$dep' is required" >&2; exit 2; }
done
[ -f "$GATE" ] || { echo "BLIND: gate not found at $GATE" >&2; exit 2; }
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
# the engine's table of what each item_history row says about the item's status and of the audit-row grammar (the gate
# reads it too). The gate takes it from its own location or from --effects, never from the environment (review gm_s3
# F1); mutant copies of the gate live in the scratch dir, so mutant() writes this absolute path into the copy's default.
EFFECTS_TBL="$REPO/scripts/workable-items/cmd/workable-items/history_effects.json"
[ -f "$EFFECTS_TBL" ] || { echo "BLIND: the engine table is missing: $EFFECTS_TBL" >&2; exit 2; }
unset CM_HISTORY_EFFECTS
EFFECTS_DEFAULT_LINE='EFFECTS_DEFAULT="$HERE/../workable-items/cmd/workable-items/history_effects.json"'

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_item_history_mut.XXXXXX")" || exit 2
trap 'chmod -R u+rwX -- "${TMP:?}" 2>/dev/null; rm -rf -- "${TMP:?}"' EXIT   # H74/H75/H79 take permissions away
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }
envfail() { echo "BLIND: $1" >&2; exit 2; }

# ── needle preflight (review gm_s4 F5-STALE) ────────────────────────────────
# Every mutant of this file is a text replacement in the gate (or the table). A needle that no longer occurs exactly once
# makes a mutant silently stop testing anything, and mutant() used to abort the whole run only when it was reached,
# after the fixtures were built. This pass reads the test's own mutant statements BEFORE any fixture is built, checks
# every needle (old, the second replacement, the noff marker, the default-table line, each JSON snippet) against its
# target, and lists ALL stale ones at once, named. The statement reader is the shell's own quoting rules (shlex).
preflight_needles() {
    python3 -I - "${BASH_SOURCE[0]}" "$GATE" "$EFFECTS_TBL" "$EFFECTS_DEFAULT_LINE" <<'PYPF'
import json, shlex, sys
test, gate, tbl, eff_line = sys.argv[1:5]
src = open(gate).read()
d0 = json.load(open(tbl, encoding="utf-8"))
before = json.dumps(d0, sort_keys=True)
lines = open(test).read().split("\n")
CALLS = ("check_mutant", "ct_mutant", "ct_json_mutant", "unit_mutant", "unit_equiv", "seam_mut")
bad, seen, var, x_old2, n = [], 0, {}, "", 0
i = 0
while i < len(lines):
    ln = lines[i].lstrip()
    head = ln.split(" ", 1)[0]
    is_call = head in CALLS
    is_asg = ln.startswith(("E=", "X_OLD2="))
    if not (is_call or is_asg):
        i += 1
        continue
    chunk, j = ln, i
    while True:
        try:
            words = shlex.split(chunk, posix=True)
            break
        except ValueError:
            j += 1
            if j >= len(lines):
                bad.append("%s:%d unparsable statement" % (test, i + 1)); words = []; break
            chunk += "\n" + lines[j]
    i = j + 1
    if is_asg:
        for w in words:
            k, _, v = w.partition("=")
            if k == "E":
                var["E"] = v
            elif k == "X_OLD2":
                x_old2 = v
        continue
    if not words:
        continue
    call, name = words[0], (words[1] if len(words) > 1 else "?")
    n += 1
    def sub(t):
        return var.get("E", "") if t == "$E" else t
    if call == "ct_json_mutant":
        d = json.loads(before)
        try:
            exec(words[2], {"d": d})
        except Exception as e:
            bad.append("%s: JSON snippet raises %s" % (name, type(e).__name__)); continue
        if json.dumps(d, sort_keys=True) == before:
            bad.append("%s: JSON snippet changes nothing in the shared table" % name)
        continue
    if call == "seam_mut":
        noff, old = "0", sub(words[5])
    elif call == "check_mutant":
        noff, old = words[2], sub(words[3])
    else:
        noff, old = "0", sub(words[2])
    needs = []
    if old:
        needs.append(("old", old))
    if call == "check_mutant" and x_old2:
        needs.append(("old2", x_old2))
    if noff == "1":
        needs.append(("needle_rc", "needle_rc=$?"))
    needs.append(("default-table line", eff_line))
    for kind, t in needs:
        c = src.count(t)
        if c != 1:
            bad.append("%s: %s needle occurs %d times in the gate (want 1): %r" % (name, kind, c, t[:70]))
print("MUTANTS %d" % n)
for b in bad:
    print("STALE " + b)
sys.exit(1 if bad else 0)
PYPF
}
PF_OUT="$(preflight_needles 2>&1)"; PF_RC=$?
if [ "$PF_RC" -ne 0 ]; then
    printf '%s\n' "$PF_OUT" | grep '^STALE ' | sed 's/^STALE /FAIL: needle preflight: /'
    echo "FAIL: needle preflight: $(printf '%s\n' "$PF_OUT" | grep -c '^STALE ') stale needle(s); no fixture was built" >&2
    exit 1
fi
echo "PASS: needle preflight: $(printf '%s\n' "$PF_OUT" | head -1) — every needle occurs exactly once in its target"

# mutant <name> <needle-off 0|1> <old> <new> : write a one-place copy, refuse unless <old> occurs exactly once.
# X_OLD2/X_NEW2, when set by the caller, add a second one-place replacement (a two-place mutant, GM2324).
mutant() {
    local name="$1" noff="$2" dir="$TMP/mut/$1"
    mkdir -p "$dir" || envfail "mkdir $dir"
    MUT_OLD="$3" MUT_NEW="$4" MUT_OLD2="${X_OLD2:-}" MUT_NEW2="${X_NEW2:-}" MUT_NOFF="$noff" MUT_EFF_OLD="$EFFECTS_DEFAULT_LINE" MUT_EFF_NEW="EFFECTS_DEFAULT=\"$EFFECTS_TBL\"" \
        python3 -I - "$GATE" "$dir/gate.sh" <<'PY' || envfail "mutant $name: the replacement text does not occur exactly once"
import os, sys
s = open(sys.argv[1]).read()
for old, new in ((os.environ["MUT_OLD"], os.environ["MUT_NEW"]),
                 (os.environ["MUT_OLD2"], os.environ["MUT_NEW2"]),
                 (("needle_rc=$?", "needle_rc=0") if os.environ["MUT_NOFF"] == "1" else ("", "")),
                 (os.environ["MUT_EFF_OLD"], os.environ["MUT_EFF_NEW"])):
    if not old:
        continue
    if s.count(old) != 1:
        sys.exit(3)
    s = s.replace(old, new, 1)
open(sys.argv[2], "w").write(s)
PY
    echo "$dir/gate.sh"
}

# ── fixture database tool ──────────────────────────────────────────────────
cat > "$TMP/fx.py" <<'PY'
import os, shutil, sqlite3, sys

DDL = """create table item_history (
    id integer primary key autoincrement,
    atm_id text not null,
    event_type text not null check (event_type in ('Opened','Updated','Reopened','Fixed','Implemented','Completed','Obsolete')),
    by text check (by in ('AI','User',NULL)),
    on_date text not null,
    reason text,
    evidence_path text,
    occurred_at text,
    occurred_at_source text,
    created_at text not null default (datetime('now')))"""
COLS = "id, atm_id, event_type, by, on_date, reason, evidence_path, occurred_at, occurred_at_source, created_at"
BASE = [  # id 5 is a gap: H9 fills it
    (1, "FX-1", "Opened", "AI", "2026-01-01", None, None, None, "UNKNOWN", "2026-01-01 00:00:00"),
    (2, "FX-1", "Fixed", "AI", "2026-01-02", None, "docs/qa/old.txt", None, "UNKNOWN", "2026-01-02 00:00:00"),
    (3, "FX-1", "Reopened", "AI", "2026-01-03T05:25:16Z", "captured-evidence-contradicts", "docs/qa/r.txt", None, "UNKNOWN", "2026-01-03 00:00:00"),
    (4, "FX-2", "Opened", "User", "2026-01-04", None, None, None, "UNKNOWN", "2026-01-04 00:00:00"),
    (6, "FX-2", "Updated", "AI", "2026-01-06", "note", None, None, "UNKNOWN", "2026-01-06 00:00:00"),
]

def con(p):
    # CON-PENDING-TRIAGE-B5: fixture databases are throwaway; a per-commit fsync cost 13x the whole setup on a rotating
    # disk (measured 2.1 s -> 26.8 s for the H17 step alone). synchronous=OFF changes durability only, never the bytes
    # or rows written, so every case sees the same database.
    c = sqlite3.connect(p)
    c.execute("pragma synchronous=off")
    return c

def x(p, sql, *a):
    c = con(p); c.execute(sql, a); c.commit(); c.close()

def append(p, rid, atm, ev, by, on, reason, evp):
    x(p, "insert into item_history (" + COLS + ") values (?,?,?,?,?,?,?,?,?,?)",
      rid, atm, ev, by, on, reason, evp, None, "UNKNOWN", "2026-02-01 00:00:00")

def main(a):
    op, p = a[0], a[1]
    if op == "base":
        if os.path.exists(p): os.remove(p)
        c = con(p)
        if len(a) > 2 and a[2] == "wal":
            c.execute("pragma journal_mode=wal")
        c.execute(DDL)
        c.executemany("insert into item_history (" + COLS + ") values (?,?,?,?,?,?,?,?,?,?)", BASE)
        c.commit(); c.close()
    elif op == "append":
        append(p, int(a[2]), "FX-9", "Updated", "AI", "2026-02-01", a[3] if len(a) > 3 else "appended", None)
    elif op == "set":
        x(p, "update item_history set %s=? where id=?" % a[3], a[4], int(a[2]))
    elif op == "delete":
        x(p, "delete from item_history where id=?", int(a[2]))
    elif op == "insert":
        append(p, int(a[2]), "FX-7", "Opened", "AI", "2026-01-05", None, None)
    elif op == "correct":  # correct <db> <id> <event> <old-in-audit> <new>
        rid, ev, old, new = int(a[2]), a[3], a[4], a[5]
        x(p, "update item_history set evidence_path=? where id=?", new, rid)
        c = con(p); atm = c.execute("select atm_id from item_history where id=?", (rid,)).fetchone()[0]; c.close()
        append(p, 7, atm, "Updated", "AI", "2026-02-01",
               'evidence-corrected history_id=%d event=%s old="%s" reason=fixture' % (rid, ev, old), new)
    elif op == "row":  # row <db> <id> <atm> <event> <by> <reason> <evidence> : append one row as given
        append(p, int(a[2]), a[3], a[4], a[5], "2026-02-01", a[6], a[7])
    elif op == "corrid":  # corrid <db> <audit-id> <id> <event> <old-in-audit> <new> : one correction step
        aid, rid, ev, old, new = int(a[2]), int(a[3]), a[4], a[5], a[6]
        x(p, "update item_history set evidence_path=? where id=?", new, rid)
        c = con(p); atm = c.execute("select atm_id from item_history where id=?", (rid,)).fetchone()[0]; c.close()
        append(p, aid, atm, "Updated", "AI", "2026-02-01",
               'evidence-corrected history_id=%d event=%s old="%s" reason=fixture' % (rid, ev, old), new)
    elif op == "correctq":  # correctq <db> <audit-id> <id> <event> <quoted-old> <stored-new> <audit-evidence> : the old value is given ALREADY quoted
        aid, rid, ev, qold, stored, audit_ev = int(a[2]), int(a[3]), a[4], a[5], a[6], a[7]
        x(p, "update item_history set evidence_path=? where id=?", stored, rid)
        c = con(p); atm = c.execute("select atm_id from item_history where id=?", (rid,)).fetchone()[0]; c.close()
        append(p, aid, atm, "Updated", "AI", "2026-02-01",
               'evidence-corrected history_id=%d event=%s old=%s reason=fixture' % (rid, ev, qold), audit_ev)
    elif op == "setnull":  # setnull <db> <id> <column>
        x(p, "update item_history set %s=NULL where id=?" % a[3], int(a[2]))
    elif op == "setnul":  # setnul <db> <id> <column> : put a NUL byte at the end of the stored text
        c = con(p); v = c.execute("select %s from item_history where id=?" % a[3], (int(a[2]),)).fetchone()[0]; c.close()
        x(p, "update item_history set %s=? where id=?" % a[3], v + "\x00z", int(a[2]))
    elif op == "items":  # items <db> <atm> <status> <location> : add one row to the items table (created on first use)
        x(p, "create table if not exists items (atm_id text, status text, current_location text, representation text)")
        x(p, "insert into items values (?,?,?,'section')", a[2], a[3], a[4])
    elif op == "setstatus":  # setstatus <db> <atm> <status> <location> : change the items row of an item
        x(p, "update items set status=?, current_location=? where atm_id=?", a[3], a[4], a[2])
    elif op == "setblob":  # setblob <db> <id> <column> <hex> : store a BLOB value
        x(p, "update item_history set %s=? where id=?" % a[3], bytes.fromhex(a[4]), int(a[2]))
    elif op == "dropcol":
        c = con(p)
        c.execute("alter table item_history rename to old_h")
        c.execute(DDL.replace("    reason text,\n", ""))
        keep = COLS.replace(" reason,", "")
        c.execute("insert into item_history (%s) select %s from old_h" % (keep, keep))
        c.execute("drop table old_h"); c.commit(); c.close()
    elif op == "addcol":
        x(p, "alter table item_history add column extra text")
    elif op == "dupid":
        c = con(p)
        c.execute("alter table item_history rename to old_h")
        c.execute(DDL.replace("id integer primary key autoincrement", "id integer"))
        c.execute("insert into item_history select * from old_h")
        c.execute("insert into item_history select * from old_h where id=1")
        c.execute("drop table old_h"); c.commit(); c.close()
    elif op == "hr1":  # HR1 of review r2 on a copy of the real database
        c = con(p)
        r = c.execute("select on_date from item_history where id=1310").fetchone()
        if r and "T" in r[0]:
            c.execute("update item_history set on_date=? where id=1310", (r[0].split("T")[0],))
            print("row 1310 on_date %s -> %s" % (r[0], r[0].split("T")[0]))
        else:
            m = c.execute("select max(id), on_date from item_history").fetchone()
            c.execute("update item_history set on_date=? where id=?", (m[1] + "X", m[0]))
            print("row 1310 absent or date-only; row %d on_date %s -> %sX" % (m[0], m[1], m[1]))
        c.commit(); c.close()
    elif op == "realappend":
        c = con(p)
        m = c.execute("select max(id) from item_history").fetchone()[0]
        c.close()
        append(p, m + 1, "FX-9", "Updated", "AI", "2026-02-01", "appended", None)
    elif op == "walonly":  # walonly <committed-db> <worktree-db> <id>
        work = p + ".work"
        shutil.copy(p, work)
        c = con(work)
        c.execute("pragma wal_autocheckpoint=0")
        c.execute("update item_history set on_date='2026-01-03' where id=?", (int(a[3]),))
        c.commit()
        shutil.copy(work, a[2] + ".tmp"); shutil.copy(work + "-wal", a[2] + "-wal")
        os.replace(a[2] + ".tmp", a[2])
        c.close()
    else:
        sys.exit("unknown op " + op)

main(sys.argv[1:])
PY
fx() { python3 -I "$TMP/fx.py" "$@" || envfail "fixture step failed: fx $*"; }
G() { git -C "$1" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null "${@:2}" >/dev/null 2>&1 || envfail "git ${*:2} failed in $1"; }
DB=docs/workable_items.db
LONGV="docs/qa/$(printf 'x%.0s' $(seq 1 130)).txt"
evfiles() { # evfiles <dir> : the artefacts the correction fixtures cite; the gate requires a cited path to resolve
    local n
    mkdir -p "$1/docs/qa" "$1/"$'\x1cdocs/qa' || envfail "mkdir evidence in $1"
    for n in docs/qa/wrong.txt docs/qa/old.txt docs/qa/r.txt docs/qa/new.txt docs/qa/newer.txt docs/qa/mid.txt docs/qa/final.txt \
             $'docs/qa/new.txt\x1f' $'\x1cdocs/qa/new.txt' "$LONGV"; do
        printf 'evidence\n' > "$1/$n" || envfail "evidence file in $1"
    done
}
newrepo() { # newrepo <dir> [wal] : main holds the base database
    mkdir -p "$1/docs" || envfail "mkdir $1"
    evfiles "$1"
    G "$1" init -q -b main
    fx base "$1/$DB" "${2:-}"
    G "$1" add -A; G "$1" commit -q -m base
}
commit() { G "$1" add -A; G "$1" commit -q -m "$2"; }
vehicle() { G "$1" checkout -q -b vehicle; }

F="$TMP/fx"
mkdir -p "$F" || envfail "mkdir $F"
# H12 must not find a repository above the scratch dir (a TMPDIR inside a work tree would)
export GIT_CEILING_DIRECTORIES="$F"
# H1
newrepo "$F/H1"; vehicle "$F/H1"; fx append "$F/H1/$DB" 7; commit "$F/H1" a1; fx append "$F/H1/$DB" 8; commit "$F/H1" a2
# H2
newrepo "$F/H2"; vehicle "$F/H2"; fx set "$F/H2/$DB" 3 on_date 2026-01-03; commit "$F/H2" edit; fx append "$F/H2/$DB" 7; commit "$F/H2" a1
# H3
newrepo "$F/H3"; vehicle "$F/H3"; fx append "$F/H3/$DB" 7; commit "$F/H3" a1; fx set "$F/H3/$DB" 3 on_date 2026-01-03
# H4
newrepo "$F/H4"; vehicle "$F/H4"; fx delete "$F/H4/$DB" 2; commit "$F/H4" del
# H5 / H6 / H7
newrepo "$F/H5"; vehicle "$F/H5"; fx correct "$F/H5/$DB" 2 Fixed docs/qa/old.txt docs/qa/new.txt; commit "$F/H5" corr
newrepo "$F/H6"; vehicle "$F/H6"; fx correct "$F/H6/$DB" 2 Fixed docs/qa/other.txt docs/qa/new.txt; commit "$F/H6" forged
newrepo "$F/H7"; vehicle "$F/H7"; fx correct "$F/H7/$DB" 3 Reopened docs/qa/r.txt docs/qa/new.txt; commit "$F/H7" nonclosure
# H8
newrepo "$F/H8"; vehicle "$F/H8"; fx set "$F/H8/$DB" 3 on_date 2026-01-03; commit "$F/H8" edit
fx set "$F/H8/$DB" 3 on_date 2026-01-03T05:25:16Z; fx append "$F/H8/$DB" 7 "row 3 restored"; commit "$F/H8" restore
# H9 / H10
newrepo "$F/H9"; vehicle "$F/H9"; fx insert "$F/H9/$DB" 5; commit "$F/H9" insert
newrepo "$F/H10"; vehicle "$F/H10"; fx dropcol "$F/H10/$DB"; commit "$F/H10" dropcol
# H11: no database
mkdir -p "$F/H11"; G "$F/H11" init -q -b main; printf 'x\n' > "$F/H11/README.md"; commit "$F/H11" readme
# H12: not a git work tree
mkdir -p "$F/H12/docs"; fx base "$F/H12/$DB"
# H13: base blob is not SQLite
mkdir -p "$F/H13/docs"; G "$F/H13" init -q -b main; printf 'not a database\n' > "$F/H13/$DB"; commit "$F/H13" junk
vehicle "$F/H13"; fx base "$F/H13/$DB"; commit "$F/H13" real
# H14 / H15: on the trunk
newrepo "$F/H14"; fx set "$F/H14/$DB" 3 on_date 2026-01-03; commit "$F/H14" edit
newrepo "$F/H15"; H15_BASE="$(git -C "$F/H15" rev-parse HEAD)"
fx set "$F/H15/$DB" 3 on_date 2026-01-03; commit "$F/H15" edit; fx append "$F/H15/$DB" 7; commit "$F/H15" a1
# H16
newrepo "$F/H16"; vehicle "$F/H16"; fx addcol "$F/H16/$DB"; fx append "$F/H16/$DB" 7; commit "$F/H16" addcol
# H17 / H17b: the real database
REAL_OK=0
if git -C "$REPO" cat-file -e "HEAD:./$DB" 2>/dev/null; then
    REAL_OK=1
    for c in H17 H17b; do
        mkdir -p "$F/$c/docs"; G "$F/$c" init -q -b main
        git -C "$REPO" cat-file blob "HEAD:./$DB" > "$F/$c/$DB" || envfail "cannot read the real database"   # redpin: not-a-red-builder fixture setup: copies the real database into a sandbox repo, no pre-fix artifact is built
        commit "$F/$c" real; vehicle "$F/$c"
    done
    echo "H17 fixture: $(python3 -I "$TMP/fx.py" hr1 "$F/H17/$DB")"
    commit "$F/H17" hr1
    fx realappend "$F/H17b/$DB"; commit "$F/H17b" append
fi
# H20
newrepo "$F/H20"; rm -f -- "${F:?}/H20/$DB"
# H21: edit only in the -wal file
newrepo "$F/H21" wal; fx walonly "$F/H21/$DB" "$F/H21/$DB" 3
cmp -s "$F/H21/$DB" <(git -C "$F/H21" cat-file blob "HEAD:./$DB") \
    || envfail "H21 fixture: the working-tree database file is not byte-identical to HEAD, so the -wal-only path is not exercised"
[ -s "$F/H21/$DB-wal" ] || envfail "H21 fixture: no -wal file was produced"
# H22 / H23
newrepo "$F/H22"; vehicle "$F/H22"; G "$F/H22" rm -q "$DB"; G "$F/H22" commit -q -m rm
newrepo "$F/H23"; vehicle "$F/H23"; fx dupid "$F/H23/$DB"; commit "$F/H23" dupid
# H24 / H25 / H26: HEAD on an orphan branch (no history shared with main)
mkdir -p "$F/H24"; G "$F/H24" init -q -b main; printf 'x\n' > "$F/H24/README.md"; commit "$F/H24" readme
G "$F/H24" checkout -q --orphan vehicle; printf 'y\n' > "$F/H24/OTHER.md"; commit "$F/H24" orphan
newrepo "$F/H25"; G "$F/H25" checkout -q --orphan vehicle; G "$F/H25" rm -q -f "$DB"
printf 'y\n' > "$F/H25/OTHER.md"; commit "$F/H25" orphan
newrepo "$F/H26"; G "$F/H26" checkout -q --orphan vehicle; commit "$F/H26" orphan

# ── review round 4: one case per condition of the sanctioned correction (R2), per trunk source and landing
#    shape of the base selection (R3), and per non-text value the comparator meets ──────────────────────────
R="evidence-corrected history_id=2 event=Fixed old=\"docs/qa/old.txt\""
corr_case() { # corr_case <dir> <audit atm> <audit event> <audit by> <audit reason> <audit evidence>
    newrepo "$F/$1"; vehicle "$F/$1"; fx set "$F/$1/$DB" 2 evidence_path docs/qa/new.txt
    fx row "$F/$1/$DB" 7 "$2" "$3" "$4" "$5" "$6"; commit "$F/$1" corr
}
corr_case H27 FX-2 Updated AI "$R reason=fixture" docs/qa/new.txt        # audit row of another item (AHR1)
corr_case H28 FX-1 Updated User "$R reason=fixture" docs/qa/new.txt      # audit row not by AI (AHR2)
corr_case H29 FX-1 Updated AI "$R reason=fixture" docs/qa/wrong.txt      # audit evidence is not the new value (AHR3)
corr_case H32 FX-1 Opened AI "$R reason=fixture" docs/qa/new.txt         # audit row is not an Updated row
corr_case H33 FX-1 Updated AI "${R}X" docs/qa/new.txt                    # reason runs on past the prefix (no " reason=")
corr_case H34 FX-1 Updated AI "${R/event=Fixed/event=Implemented} reason=fixture" docs/qa/new.txt  # wrong event named
corr_case H36 FX-1 Updated AI "${R/history_id=2/history_id=3} reason=fixture" docs/qa/new.txt     # another row named
# review gm_s4 GG-SEAM: the two checks no earlier case isolated.
# H120: the audit reason has the SAME LENGTH as the expected prefix but another grammar word (`odd=` for `old=`), so the text after
#   the prefix length is a valid quoted value; only the startswith(prefix) test refuses it (reviewer mutant GG13).
corr_case H120 FX-1 Updated AI "${R/old=/odd=} reason=fixture" docs/qa/new.txt
# H121: the corrected row is a `Reopened` row (not a closure event) of an item that is terminal at the audit row (a Fixed row is
#   appended first); the audit names it exactly. Only the `ev not in CLOSURE` test refuses it (reviewer mutant GG14).
newrepo "$F/H121"; vehicle "$F/H121"; fx set "$F/H121/$DB" 3 evidence_path docs/qa/new.txt
fx row "$F/H121/$DB" 7 FX-1 Fixed AI "x" docs/qa/old.txt; fx row "$F/H121/$DB" 8 FX-1 Updated AI "evidence-corrected history_id=3 event=Reopened old=\"docs/qa/r.txt\" reason=fixture" docs/qa/new.txt
commit "$F/H121" corr
# H30: the base ALREADY holds a matching audit row; the vehicle edits the row and appends none (AHR5)
newrepo "$F/H30"; fx row "$F/H30/$DB" 7 FX-1 Updated AI "$R reason=fixture" docs/qa/new.txt; commit "$F/H30" preexisting
vehicle "$F/H30"; fx set "$F/H30/$DB" 2 evidence_path docs/qa/new.txt; commit "$F/H30" edit
# H31: a genuine correction pair that ALSO changes another column of the row (AHR6)
newrepo "$F/H31"; vehicle "$F/H31"; fx correct "$F/H31/$DB" 2 Fixed docs/qa/old.txt docs/qa/new.txt
fx set "$F/H31/$DB" 2 reason tampered; commit "$F/H31" corr
# H35a..c: a genuine correction on every other closure event (Fixed is H5)
for ev in Implemented Completed Obsolete; do
    d="H35_$ev"; mkdir -p "$F/$d/docs"; evfiles "$F/$d"; G "$F/$d" init -q -b main; fx base "$F/$d/$DB"
    fx set "$F/$d/$DB" 2 event_type "$ev"; commit "$F/$d" base; vehicle "$F/$d"
    fx correct "$F/$d/$DB" 2 "$ev" docs/qa/old.txt docs/qa/new.txt; commit "$F/$d" corr
done
# H37: two corrections of one row inside one judged range (R3 (d)); H38: a correction then a plain edit
newrepo "$F/H37"; vehicle "$F/H37"; fx corrid "$F/H37/$DB" 7 2 Fixed docs/qa/old.txt docs/qa/new.txt; commit "$F/H37" c1
fx corrid "$F/H37/$DB" 8 2 Fixed docs/qa/new.txt docs/qa/newer.txt; commit "$F/H37" c2
newrepo "$F/H38"; vehicle "$F/H38"; fx corrid "$F/H38/$DB" 7 2 Fixed docs/qa/old.txt docs/qa/new.txt
fx set "$F/H38/$DB" 2 evidence_path docs/qa/other.txt; commit "$F/H38" c1
# H63..H69 (review r5 F3/F4): old= is the Go %q of the old value, decoded to BYTES by the gate; a double correction whose
# intermediate value has surrounding whitespace, a leading newline, or is long; and the negatives that keep it exact.
# The quoted forms below are what Go 1.26.8 prints (a probe program, `fmt.Printf("%q")`, run in the review-r5 evidence).
pre() { # pre <dir> <value> : main holds the base database whose row 2 carries <value>, then the vehicle branches off
    mkdir -p "$F/$1/docs"; evfiles "$F/$1"; G "$F/$1" init -q -b main; fx base "$F/$1/$DB"
    fx set "$F/$1/$DB" 2 evidence_path "$2"; commit "$F/$1" base; vehicle "$F/$1"
}
U31EF=$'docs/qa/\xe3\x87\xafx.txt'
pre H63 "$U31EF"; fx correctq "$F/H63/$DB" 7 2 Fixed '"docs/qa/\u31efx.txt"' docs/qa/new.txt docs/qa/new.txt; commit "$F/H63" c   # Go escapes U+31EF, Python prints it
NONASC=$'docs/qa/\xc3\xa9\xe6\x97\xa5\xe6\x9c\xac "q" \\b.txt'
pre H64 "$NONASC"; fx correctq "$F/H64/$DB" 7 2 Fixed '"docs/qa/é日本 \"q\" \\b.txt"' docs/qa/new.txt docs/qa/new.txt; commit "$F/H64" c
newrepo "$F/H65"; vehicle "$F/H65"   # step 1 stores a PADDED value, the audit row keeps it trimmed; step 2 quotes the padded one
fx correctq "$F/H65/$DB" 7 2 Fixed '"docs/qa/old.txt"' "  docs/qa/mid.txt  " docs/qa/mid.txt; commit "$F/H65" c1
fx correctq "$F/H65/$DB" 8 2 Fixed '"  docs/qa/mid.txt  "' docs/qa/final.txt docs/qa/final.txt; commit "$F/H65" c2
newrepo "$F/H66"; vehicle "$F/H66"   # the padding holds a leading newline: Go's firstLine of it is empty, snippet " …"
fx correctq "$F/H66/$DB" 7 2 Fixed '"docs/qa/old.txt"' $'\n docs/qa/mid.txt' docs/qa/mid.txt; commit "$F/H66" c1
fx correctq "$F/H66/$DB" 8 2 Fixed '" …"' docs/qa/final.txt docs/qa/final.txt; commit "$F/H66" c2
newrepo "$F/H67"; vehicle "$F/H67"   # a long padded intermediate: the 120-byte and the 80-byte cuts of correct_evidence.go
fx correctq "$F/H67/$DB" 7 2 Fixed '"docs/qa/old.txt"' "  $LONGV " "$LONGV"; commit "$F/H67" c1
fx correctq "$F/H67/$DB" 8 2 Fixed "\"  docs/qa/$(printf 'x%.0s' $(seq 1 70))…\"" docs/qa/final.txt docs/qa/final.txt; commit "$F/H67" c2
newrepo "$F/H68"; vehicle "$F/H68"   # step 2 names a value that is NOT the intermediate one
fx correctq "$F/H68/$DB" 7 2 Fixed '"docs/qa/old.txt"' "  docs/qa/mid.txt  " docs/qa/mid.txt; commit "$F/H68" c1
fx correctq "$F/H68/$DB" 8 2 Fixed '"docs/qa/zzz.txt"' docs/qa/final.txt docs/qa/final.txt; commit "$F/H68" c2
newrepo "$F/H69"; vehicle "$F/H69"   # the FIRST step quotes only a prefix of the row's old value: exact match is required there
fx correctq "$F/H69/$DB" 7 2 Fixed '"docs/qa/o"' docs/qa/new.txt docs/qa/new.txt; commit "$F/H69" c
# ── review round 5 of the replacement (R5-01..R5-03): the later-step old= is exactly what correct_evidence.go can write.
# FAC/FA7 are legal; FA1..FA3, FA5, FA6, FA8 are values the engine cannot print after a step that stored docs/qa/mid.txt.
step2() { # step2 <dir> <quoted-old-of-step-2> [stored-new-of-step-1] [audit-ev-1]
    newrepo "$F/$1"; vehicle "$F/$1"
    fx correctq "$F/$1/$DB" 7 2 Fixed '"docs/qa/old.txt"' "${3:-docs/qa/mid.txt}" "${4:-docs/qa/mid.txt}"; commit "$F/$1" c1
    fx correctq "$F/$1/$DB" 8 2 Fixed "$2" docs/qa/final.txt docs/qa/final.txt; commit "$F/$1" c2
}
step2 FAC '"docs/qa/mid.txt"'
step2 FA1 '"docs/qa/m"'
step2 FA2 '""'
step2 FA3 '"d…"'
step2 FA5 '"docs/qa/mid.txt…"'
step2 FA6 '" …"'
step2 FA7 '"docs/qa/mid.txt …"'
step2 FA8 '"DOCS/qa/mid.txt"'
step2 FA9 '"docs/qa/mid.txt\n"'
step2 FU1g '"　docs/qa/mid.txt"' $'\xe3\x80\x80docs/qa/mid.txt' docs/qa/mid.txt
step2 FU1h '"docs/qa/mid.txt　"' $'docs/qa/mid.txt\xe3\x80\x80' docs/qa/mid.txt
# Go's TrimSpace does not trim U+001C..U+001F; Python's str.strip does (R5-02): the audit row of step 1 keeps the byte.
# FU5/FU6: a long run of U+3000 padding is cut in the MIDDLE of a rune by the 80-byte cut (found by the Go oracle)
ID40="$(printf '\xe3\x80\x80%.0s' $(seq 1 40))"
Q26="$(printf '\\u3000%.0s' $(seq 1 26))"
step2 FU5 "\"${Q26}\\xe3\\x80…\"" "${ID40}docs/qa/mid.txt" docs/qa/mid.txt
step2 FU6 "\"${Q26}\\xe3\\x81…\"" "${ID40}docs/qa/mid.txt" docs/qa/mid.txt
step2 FU2 '"\x1cdocs/qa/mid.txt"' $'\x1cdocs/qa/mid.txt' $'\x1cdocs/qa/mid.txt'
# the final stored value is trimmed by Go's rule, not Python's (R5-02): a trailing U+001F is not trimmed, so the audit
# row must carry it
step2 FA10 '"docs/qa/mid.txt "' 'docs/qa/mid.txt ' 'docs/qa/mid.txt '   # the engine writes TrimSpace(new) to the audit row: a padded audit value is unwritable
SP130="$(printf ' %.0s' $(seq 1 130))"
step2 FA11 "\"docs/qa/mid.txt$(printf ' %.0s' $(seq 1 65))…\"" "docs/qa/mid.txt$SP130" docs/qa/mid.txt   # padding past the 120-byte cut, then the 80-byte cut
step2 FA12 "\"$(printf ' %.0s' $(seq 1 80))…\"" "${SP130}docs/qa/mid.txt" docs/qa/mid.txt
newrepo "$F/FA14"; vehicle "$F/FA14"   # a padded (unwritable) audit row sits BEFORE the real one for the same step: the real gate skips it and accepts the real chain
fx correctq "$F/FA14/$DB" 7 2 Fixed '"docs/qa/old.txt"' docs/qa/mid.txt 'docs/qa/mid.txt '
fx correctq "$F/FA14/$DB" 8 2 Fixed '"docs/qa/old.txt"' docs/qa/mid.txt docs/qa/mid.txt; commit "$F/FA14" c1
fx correctq "$F/FA14/$DB" 9 2 Fixed '"docs/qa/mid.txt"' docs/qa/final.txt docs/qa/final.txt; commit "$F/FA14" c2
newrepo "$F/FU4"; vehicle "$F/FU4"   # a stored value that starts with U+001C: Go keeps it, Python's strip would not
fx correctq "$F/FU4/$DB" 7 2 Fixed '"docs/qa/old.txt"' $'\x1cdocs/qa/new.txt' $'\x1cdocs/qa/new.txt'; commit "$F/FU4" c1
newrepo "$F/FU3"; vehicle "$F/FU3"
fx correctq "$F/FU3/$DB" 7 2 Fixed '"docs/qa/old.txt"' $'docs/qa/new.txt\x1f' docs/qa/new.txt; commit "$F/FU3" c1
# one fixture per Go %q escape (R5-03): the first step quotes the row's old value, which the gate decodes to bytes
esc() { # esc <id> <stored-bash-value> <quoted>
    pre "$1" "$2"; fx correctq "$F/$1/$DB" 7 2 Fixed "$3" docs/qa/new.txt docs/qa/new.txt; commit "$F/$1" c
}
esc EA $'docs/qa/a\ab.txt' '"docs/qa/a\ab.txt"'
esc EB $'docs/qa/a\bb.txt' '"docs/qa/a\bb.txt"'
esc EF $'docs/qa/a\fb.txt' '"docs/qa/a\fb.txt"'
esc EV $'docs/qa/a\vb.txt' '"docs/qa/a\vb.txt"'
esc ET $'docs/qa/a\tb.txt' '"docs/qa/a\tb.txt"'
esc EBS 'docs/qa/a\z.txt' '"docs/qa/a\\z.txt"'
esc EQ 'docs/qa/a"z.txt' '"docs/qa/a\"z.txt"'
esc EX1 $'docs/qa/a\x01z.txt' '"docs/qa/a\x01z.txt"'
esc EX7 $'docs/qa/a\x7fz.txt' '"docs/qa/a\x7fz.txt"'
esc EU1 $'docs/qa/a\xc2\xadz.txt' '"docs/qa/a­z.txt"'
esc EU2 $'docs/qa/\xf3\xa0\x80\x81x.txt' '"docs/qa/\U000e0001x.txt"'
EXS_V="docs/qa/$(printf 'x%.0s' $(seq 1 70))日z.txt"   # 8+70 = 78 bytes, then a 3-byte character: the 80-byte cut splits it
esc EXS "$EXS_V" "\"docs/qa/$(printf 'x%.0s' $(seq 1 70))\\xe6\\x97…\""
# negative per escape: a wrong code point or a wrong escape letter is refused (the decoder must not accept a different byte)
esc EN1 $'docs/qa/a\tb.txt' '"docs/qa/a b.txt"'
esc EN2 $'docs/qa/\xf3\xa0\x80\x81x.txt' '"docs/qa/\U000e0002x.txt"'
esc FA13 'docs/qa/old.txt' '" docs/qa/old.txt"'
esc EN3 $'docs/qa/a\ab.txt' '"docs/qa/a\bb.txt"'
# H39: a blank added to evidence_path with no audit row at all
newrepo "$F/H39"; vehicle "$F/H39"; fx set "$F/H39/$DB" 2 evidence_path "docs/qa/old.txt "; commit "$F/H39" blank
# H40/H41: no local trunk branch; only a remote-tracking trunk (origin, then a remote of another name) (R3 (a))
for c in H40:origin H41:github; do
    d="${c%%:*}"; r="${c#*:}"
    newrepo "$F/$d"; vehicle "$F/$d"; G "$F/$d" update-ref "refs/remotes/$r/main" main; G "$F/$d" branch -q -D main
    fx set "$F/$d/$DB" 3 on_date 2026-01-03; commit "$F/$d" edit; fx append "$F/$d/$DB" 7; commit "$F/$d" a1
done
# H41s / H41x (review r5 F9): a remote whose NAME holds a slash (refs/remotes/team/fork/main) is a trunk copy too; a
# remote-tracking ref of another name on the vehicle's own tip (refs/remotes/origin/dev) is NOT one.
newrepo "$F/H41s"; vehicle "$F/H41s"; G "$F/H41s" update-ref refs/remotes/team/fork/main main; G "$F/H41s" branch -q -D main
fx set "$F/H41s/$DB" 3 on_date 2026-01-03; commit "$F/H41s" edit; fx append "$F/H41s/$DB" 7; commit "$F/H41s" a1
newrepo "$F/H41x"; G "$F/H41x" update-ref refs/remotes/origin/dev HEAD   # origin/dev is the ROOT commit, older than the trunk tip
fx set "$F/H41x/$DB" 3 on_date 2026-01-03; commit "$F/H41x" trunk-edit    # the trunk itself edited row 3 after that
vehicle "$F/H41x"; fx append "$F/H41x/$DB" 7; commit "$F/H41x" a1         # the vehicle only appends: 0, unless origin/dev is taken as a trunk
# H42: no trunk ref anywhere, HEAD on a vehicle (R3 (a): BLIND, never a first-parent guess)
newrepo "$F/H42"; vehicle "$F/H42"; G "$F/H42" branch -q -D main
fx set "$F/H42/$DB" 3 on_date 2026-01-03; commit "$F/H42" edit; fx append "$F/H42/$DB" 7; commit "$F/H42" a1
# H43/H44: a fast-forward landing of several commits (R3 (b)), and one whose last commit restores (R3 (c))
newrepo "$F/H43"; vehicle "$F/H43"; fx set "$F/H43/$DB" 3 on_date 2026-01-03; commit "$F/H43" edit
fx append "$F/H43/$DB" 7; commit "$F/H43" a1; G "$F/H43" checkout -q main; G "$F/H43" merge -q --ff-only vehicle
newrepo "$F/H44"; vehicle "$F/H44"; fx set "$F/H44/$DB" 3 on_date 2026-01-03; commit "$F/H44" edit
fx set "$F/H44/$DB" 3 on_date 2026-01-03T05:25:16Z; fx append "$F/H44/$DB" 7 "row 3 restored"; commit "$F/H44" restore
G "$F/H44" checkout -q main; G "$F/H44" merge -q --ff-only vehicle
# H45/H46: unpushed commits made directly on the trunk, the remote-tracking tip behind them
newrepo "$F/H45"; G "$F/H45" update-ref refs/remotes/origin/main main
fx set "$F/H45/$DB" 3 on_date 2026-01-03; commit "$F/H45" edit; fx append "$F/H45/$DB" 7; commit "$F/H45" a1
newrepo "$F/H46"; G "$F/H46" update-ref refs/remotes/origin/main main
fx set "$F/H46/$DB" 3 on_date 2026-01-03; commit "$F/H46" edit
fx set "$F/H46/$DB" 3 on_date 2026-01-03T05:25:16Z; fx append "$F/H46/$DB" 7 "row 3 restored"; commit "$F/H46" restore
# H48: a detached HEAD at the vehicle tip
newrepo "$F/H48"; vehicle "$F/H48"; fx set "$F/H48/$DB" 3 on_date 2026-01-03; commit "$F/H48" edit
fx append "$F/H48/$DB" 7; commit "$F/H48" a1; G "$F/H48" checkout -q --detach
# H49: trunk tips that disagree: one remote still at the base, the local branch and another remote at the edit
newrepo "$F/H49"; G "$F/H49" update-ref refs/remotes/github/main main; vehicle "$F/H49"
fx set "$F/H49/$DB" 3 on_date 2026-01-03; commit "$F/H49" edit
G "$F/H49" update-ref refs/remotes/origin/main HEAD; G "$F/H49" branch -q -f main HEAD
fx append "$F/H49/$DB" 7; commit "$F/H49" a1
# H50: the trunk reset back over a commit: its reflog's previous tip is a descendant of HEAD, not a base
newrepo "$F/H50"; fx set "$F/H50/$DB" 3 on_date 2026-01-03; commit "$F/H50" edit; G "$F/H50" reset -q --hard HEAD~1
# H51/H52: non-text values (a BLOB evidence_path; a BLOB audit reason) are judged, never crash the comparator
mkdir -p "$F/H51/docs"; evfiles "$F/H51"; G "$F/H51" init -q -b main; fx base "$F/H51/$DB"; fx setblob "$F/H51/$DB" 2 evidence_path 00ff
commit "$F/H51" base; vehicle "$F/H51"; fx set "$F/H51/$DB" 2 evidence_path docs/qa/new.txt
fx row "$F/H51/$DB" 7 FX-1 Updated AI "evidence-corrected history_id=2 event=Fixed old=\"\\x00\\xff\"" docs/qa/new.txt; commit "$F/H51" corr
newrepo "$F/H52"; vehicle "$F/H52"; fx set "$F/H52/$DB" 2 evidence_path docs/qa/new.txt
fx row "$F/H52/$DB" 7 FX-1 Updated AI "placeholder" docs/qa/new.txt; fx setblob "$F/H52/$DB" 7 reason 6576696465
commit "$F/H52" corr
# H53: the base blob is EMPTY. SQLite opens an empty file as an empty database, so without the header check the
#      comparator sees no base history and passes; the header check makes it BLIND (GM18 was recorded equivalent
#      until round 4: only the non-empty non-SQLite blob of H13 had been tried)
mkdir -p "$F/H53/docs"; G "$F/H53" init -q -b main; : > "$F/H53/$DB"; commit "$F/H53" empty
vehicle "$F/H53"; fx base "$F/H53/$DB"; commit "$F/H53" real
# H54-H59: base selection when HEAD is on the trunk (review r4 R3 class: every condition of the reflog branch
#          and every fallback has its own case; the GREEN run showed H14 is answered by the reflog branch now)
newrepo "$F/H54"; fx set "$F/H54/$DB" 3 on_date 2026-01-03; commit "$F/H54" edit
G "$F/H54" reflog expire --expire=now --all
git -C "$F/H54" rev-parse --verify --quiet "refs/heads/main@{1}" >/dev/null 2>&1 && envfail "H54: the reflog of main was not emptied"
newrepo "$F/H55"; fx set "$F/H55/$DB" 3 on_date 2026-01-03; commit "$F/H55" edit
fx append "$F/H55/$DB" 7; commit "$F/H55" a1; G "$F/H55" reset -q --hard HEAD~1
newrepo "$F/H56"; fx set "$F/H56/$DB" 3 on_date 2026-01-03; commit "$F/H56" edit
G "$F/H56" update-ref refs/remotes/origin/main main; G "$F/H56" checkout -q --detach; G "$F/H56" branch -q -D main
# H57: git logs no no-op ref update (measured, git 2.53), so main@{1} == HEAD is built the way it occurs: the trunk
#      reset back and forward again, then the middle reflog entry deleted (git reflog delete keeps old values)
newrepo "$F/H57"; fx set "$F/H57/$DB" 3 on_date 2026-01-03; commit "$F/H57" edit; H57_E="$(git -C "$F/H57" rev-parse HEAD)"
G "$F/H57" reset -q --hard HEAD~1; G "$F/H57" reset -q --hard "$H57_E"; G "$F/H57" reflog delete "refs/heads/main@{1}"
[ "$(git -C "$F/H57" rev-parse "refs/heads/main@{1}" 2>/dev/null)" = "$(git -C "$F/H57" rev-parse HEAD)" ] \
    || envfail "H57: the previous reflog entry of main is not HEAD"
newrepo "$F/H58"; vehicle "$F/H58"; fx set "$F/H58/$DB" 3 on_date 2026-01-03; commit "$F/H58" edit
fx append "$F/H58/$DB" 7; commit "$F/H58" a1; fx append "$F/H58/$DB" 8; commit "$F/H58" a2
G "$F/H58" checkout -q main; G "$F/H58" merge -q --ff-only vehicle; G "$F/H58" checkout -q --detach HEAD~1
newrepo "$F/H59"; G "$F/H59" checkout -q --orphan other; commit "$F/H59" orphan
# H60: a remote trunk ref on an unrelated root next to the local trunk (the NOSHARE branch)
newrepo "$F/H60"; G "$F/H60" checkout -q --orphan lone; commit "$F/H60" lone; G "$F/H60" update-ref refs/remotes/x/main lone
G "$F/H60" checkout -q -f main; G "$F/H60" branch -q -D lone
vehicle "$F/H60"; fx set "$F/H60/$DB" 3 on_date 2026-01-03; commit "$F/H60" edit; fx append "$F/H60/$DB" 7; commit "$F/H60" a1
# H61: HEAD merges an unrelated history; main and origin/main sit one in each (the octopus-failure branch)
newrepo "$F/H61"; G "$F/H61" checkout -q --orphan other; commit "$F/H61" other; G "$F/H61" update-ref refs/remotes/origin/main other
G "$F/H61" checkout -q -f main; vehicle "$F/H61"; G "$F/H61" merge -q --allow-unrelated-histories --no-edit other
G "$F/H61" branch -q -D other
# H62: --trunk origin/main; a remote named x carries a branch named origin/main at the older base commit
newrepo "$F/H62"; H62_B0="$(git -C "$F/H62" rev-parse HEAD)"; fx set "$F/H62/$DB" 3 on_date 2026-01-03; commit "$F/H62" edit
G "$F/H62" update-ref refs/remotes/origin/main main; G "$F/H62" update-ref refs/remotes/x/origin/main "$H62_B0"
vehicle "$F/H62"; fx append "$F/H62/$DB" 7; commit "$F/H62" a1

# ── review of 91356a6a, F1: every precondition of correct_evidence.go that a gate can observe ───────────────
R2='evidence-corrected history_id=2 event=Fixed old="docs/qa/old.txt"'
pair() { # pair <dir> <new value of row 2> <audit evidence> <audit reason> : a correction pair, uncommitted
    newrepo "$F/$1"; vehicle "$F/$1"; fx set "$F/$1/$DB" 2 evidence_path "$2"
    fx row "$F/$1/$DB" 7 FX-1 Updated AI "$4" "$3"
}
N=docs/qa/new.txt
pair H80 "" "" "$R2 reason=fixture"; commit "$F/H80" c                      # erase the closure evidence
pair H81 "" "" "$R2 reason=fixture"; fx setnull "$F/H81/$DB" 2 evidence_path; commit "$F/H81" c
pair H82 "   " "" "$R2 reason=fixture"; commit "$F/H82" c
pair H83 docs/qa/nothere.txt docs/qa/nothere.txt "$R2"; commit "$F/H83" c   # requireEvidencePath: does not resolve
pair H84 docs/qa/empty.txt docs/qa/empty.txt "$R2"; : > "$F/H84/docs/qa/empty.txt"; commit "$F/H84" c
pair H85 docs/qa/emptydir docs/qa/emptydir "$R2"; commit "$F/H85" c; mkdir "$F/H85/docs/qa/emptydir"
pair H86 docs/qa docs/qa "$R2"; commit "$F/H86" c                           # a non-empty directory is accepted
pair H87 "$F/H87/$N" "$F/H87/$N" "$R2"; commit "$F/H87" c                   # an absolute path is accepted
# H88: a chain whose INTERMEDIATE value holds a NUL byte (the final value resolves, so only the per-step check sees it)
pair H88 "$N" docs/qa/mid.txt "$R2"; fx setnul "$F/H88/$DB" 7 evidence_path
fx row "$F/H88/$DB" 8 FX-1 Updated AI 'evidence-corrected history_id=2 event=Fixed old="docs/qa/mid.txt\x00z"' "$N"; commit "$F/H88" c
pair H89 "$N" "$N" "$R2 reason="; commit "$F/H89" c
pair H90 "$N" "$N" "$R2 reason=  x  "; commit "$F/H90" c
pair H91 "$N" "$N" "$R2 reason=a"; fx setnul "$F/H91/$DB" 7 reason; commit "$F/H91" c
pair H92 "$N" "$N" "$R2"; fx set "$F/H92/$DB" 7 on_date 2026-02-01T00:00:00Z; commit "$F/H92" c
pair H93 "$N" "$N" "$R2"; fx set "$F/H93/$DB" 7 occurred_at 2026-02-01T00:00:00Z; commit "$F/H93" c
pair H94 "$N" "$N" "$R2"; fx set "$F/H94/$DB" 7 occurred_at_source commit:abc; commit "$F/H94" c
pair H95 "$N" "$N" "$R2"; fx setnull "$F/H95/$DB" 7 occurred_at_source; commit "$F/H95" c
FX='Fixed (→ Fixed.md)'
itemcase() { # itemcase <dir> [<atm> <status> <location>]... : main holds the items rows, the vehicle corrects row 2
    local d="$F/$1"; shift
    newrepo "$d"
    while [ $# -ge 3 ]; do fx items "$d/$DB" "$1" "$2" "$3"; shift 3; done
    commit "$d" items; vehicle "$d"; fx correct "$d/$DB" 2 Fixed docs/qa/old.txt "$N"
}
itemcase H96 FX-1 Queued Issues; commit "$F/H96" c                          # the engine refuses a non-terminal item
itemcase H97 FX-1 "$FX" Fixed; commit "$F/H97" c
itemcase H98 FX-2 "$FX" Fixed; commit "$F/H98" c                            # the engine refuses an unknown item
# H99 (changed in round 7): P Queued, correction (audit 7), THEN Reopened (8): the item was never closed before the
# correction, so the engine refuses it (the old "a later Reopened row proves it was closed" reading is withdrawn).
itemcase H99 FX-1 Queued Issues; fx row "$F/H99/$DB" 8 FX-1 Reopened AI captured-evidence-contradicts docs/qa/r.txt; commit "$F/H99" c
# Round 7 (review r6 N1/N2): the status at the audit row's position comes from the item's EARLIER appended rows by id.
rxcase() { # rxcase <dir> <P status> <P location> : main holds the item, the vehicle follows with the rows given next
    newrepo "$F/$1"; fx items "$F/$1/$DB" FX-1 "$2" "$3"; commit "$F/$1" items; vehicle "$F/$1"
}
rxrow() { fx row "$F/$1/$DB" "$2" FX-1 "$3" AI "${4:-x}" docs/qa/r.txt; }
rxfix() { fx corrid "$F/$1/$DB" "$2" 2 Fixed docs/qa/old.txt docs/qa/new.txt; }
rxend() { [ -z "${2:-}" ] || fx setstatus "$F/$1/$DB" FX-1 "$2" "$3"; commit "$F/$1" c; }
rxcase H99b Queued Issues; rxrow H99b 7 Fixed closed; rxfix H99b 8; rxrow H99b 9 Reopened captured-evidence-contradicts; rxend H99b           # closed, corrected, reopened: engine can write it
rxcase H99c Queued Issues; rxrow H99c 7 Fixed closed; rxrow H99c 8 Reopened captured-evidence-contradicts; rxrow H99c 9 Fixed closed; rxfix H99c 10; rxend H99c "$FX" Fixed   # reopened and closed again, then corrected
rxcase RX1 "$FX" Fixed; rxrow RX1 7 Reopened captured-evidence-contradicts; rxfix RX1 8; rxend RX1 Reopened Issues      # reopened THEN corrected: engine refuses
rxcase RX1c "$FX" Fixed; rxfix RX1c 7; rxrow RX1c 8 Reopened captured-evidence-contradicts; rxend RX1c Reopened Issues # corrected THEN reopened: engine can write it
rxcase RX2 Queued Issues; rxrow RX2 7 Fixed closed; rxrow RX2 8 Reopened captured-evidence-contradicts; rxfix RX2 9; rxend RX2 Reopened Issues
rxcase RX3 Queued Issues; rxrow RX3 7 Fixed closed; rxrow RX3 8 Reopened captured-evidence-contradicts; rxfix RX3 9; rxrow RX3 10 Fixed closed; rxend RX3 "$FX" Fixed
rxcase RX4 Queued Issues; rxfix RX4 7; rxend RX4 "$FX" Fixed                                  # T terminal, P not, no earlier row: P decides
rxcase RX6 "$FX" Fixed; rxrow RX6 7 Updated "status: $FX -> Queued"; rxfix RX6 8; rxend RX6         # a status-changing Updated row reopens
rxcase RX8 "$FX" Fixed; fx row "$F/RX8/$DB" 7 FX-2 Reopened AI captured-evidence-contradicts docs/qa/r.txt; rxfix RX8 8; rxend RX8   # another item's Reopened row is not this item's
rxcase RX7 Queued Issues; rxrow RX7 7 Updated "status: Queued -> $FX"; rxfix RX7 8; rxend RX7 "$FX" Fixed       # and one can close
# Review gm_s1 G1: `move` writes `status: A -> B | why: <text>`; an older release wrote the free --why text (undecidable: BLIND);
# a status change that wrote no row at all (sync md-to-db) is BLIND when a PASS would depend on it.
rxcase MV1 "$FX" Fixed; rxrow MV1 7 Updated "status: $FX -> In progress | why: resume work"; rxfix MV1 8; rxend MV1 "In progress" Issues   # engine refuses (moved out of Fixed)
rxcase MV2 Reopened Issues; rxrow MV2 7 Updated "status: Reopened -> $FX | why: done again"; rxfix MV2 8; rxend MV2 "$FX" Fixed           # engine accepts (moved to Fixed)
rxcase MV3 "$FX" Fixed; rxrow MV3 7 Updated "resume work"; rxfix MV3 8; rxend MV3 "In progress" Issues                                   # older move: free text, BLIND
rxcase MV4 Queued Issues; rxrow MV4 7 Updated "resume work"; rxrow MV4 8 Fixed closed; rxfix MV4 9; rxend MV4 "$FX" Fixed               # a later closure decides: accepted
rxcase MV5 "$FX" Fixed; rxfix MV5 7; rxrow MV5 8 Updated "resume work"; rxend MV5 "In progress" Issues                                   # free-text row AFTER the audit row: not earlier
rxcase SY1 Queued Issues; rxrow SY1 7 Fixed closed; rxfix SY1 8; rxend SY1 Reopened Issues                                              # rows say terminal, T says not: silent change, BLIND
rxcase SY2 "$FX" Fixed; rxfix SY2 7; rxend SY2 "In progress" Issues                                                                      # the audit row's own position is decided by the base (terminal) but T disagrees with the rows: BLIND
itemcase H100 FX-1 Queued Issues FX-1 "$FX" Fixed; commit "$F/H100" c       # loadItem takes the Fixed row first
itemcase H101 FX-1 "$FX" Issues FX-1 Queued Fixed; commit "$F/H101" c
# a database outside docs/: evidence resolves against the database's own directory, not the project root
for c in H102 H103; do
    newrepo "$F/$c"; mkdir -p "$F/$c/data/docs/qa"; fx base "$F/$c/data/wi.db"; commit "$F/$c" data; vehicle "$F/$c"
    fx correct "$F/$c/data/wi.db" 2 Fixed docs/qa/old.txt "$N"
    [ "$c" = H102 ] && printf 'e\n' > "$F/$c/data/$N"
    commit "$F/$c" c
done

# ── review of 91356a6a, F2: a PARTIAL ref read is BLIND; the same repository with intact refs FAILs (H104) ───
delcase() { # delcase <dir> : row 2 deleted on local main (the tracked trunk is one commit behind), vehicle appends
    newrepo "$F/$1"; G "$F/$1" update-ref refs/remotes/origin/main main
    fx delete "$F/$1/$DB" 2; commit "$F/$1" del; vehicle "$F/$1"; fx append "$F/$1/$DB" 7; commit "$F/$1" a1
}
for c in H104 H105 H106 H107 H108 H109 H110 H111 H114; do delcase "$c"; done
printf 'zzzz\n' > "$F/H105/.git/refs/remotes/origin/main"
: > "$F/H106/.git/refs/remotes/origin/main"
chmod 000 "$F/H107/.git/refs/remotes/origin/main"
chmod 000 "$F/H108/.git/refs/remotes/origin"
printf '1111111111111111111111111111111111111111\n' > "$F/H109/.git/refs/remotes/origin/main"
G "$F/H110" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/gone   # a dangling symref is normal after a prune
printf 'zzzz\n' > "$F/H111/.git/refs/heads/main"
printf 'zzzz\n' > "$F/H114/.git/refs/heads/vehicle"                         # HEAD's own ref: never a SKIP
[ -r "$F/H107/.git/refs/remotes/origin/main" ] && envfail "H107: chmod 000 does not take read access away here (root?)"
# H112/H113: a fast-forward landing on the trunk whose reflog cannot be read in full (the H43 shape)
for c in H112 H113; do
    newrepo "$F/$c"; vehicle "$F/$c"; fx set "$F/$c/$DB" 3 on_date 2026-01-03; commit "$F/$c" edit
    fx append "$F/$c/$DB" 7; commit "$F/$c" a1; G "$F/$c" checkout -q main; G "$F/$c" merge -q --ff-only vehicle
done
chmod 000 "$F/H112/.git/logs/refs/heads/main"
printf 'garbage\n' >> "$F/H113/.git/logs/refs/heads/main"

# ── cases: id expected-rc dir [extra args] ─────────────────────────────────
CASES=(
    "H1 0 H1" "H2 1 H2" "H3 1 H3" "H4 1 H4" "H5 0 H5" "H6 1 H6" "H7 1 H7" "H8 0 H8"
    "H9 1 H9" "H10 1 H10" "H11 3 H11" "H12 2 H12" "H13 2 H13" "H14 1 H14"
    "H15 1 H15 --base $H15_BASE" "H16 0 H16" "H18 2 H1 --base nosuchrev"
    "H20 1 H20" "H21 1 H21" "H22 1 H22" "H23 2 H23" "H24 3 H24" "H25 2 H25" "H26 2 H26"
    "H27 1 H27" "H28 1 H28" "H29 1 H29" "H30 1 H30" "H31 1 H31" "H32 1 H32" "H33 1 H33" "H34 1 H34"
    "H35a 0 H35_Implemented" "H35b 0 H35_Completed" "H35c 0 H35_Obsolete" "H36 1 H36" "H37 0 H37" "H38 1 H38"
    "H39 1 H39" "H40 1 H40" "H41 1 H41" "H41s 1 H41s" "H41x 0 H41x" "H42 2 H42" "H43 1 H43" "H44 0 H44" "H45 1 H45" "H46 0 H46"
    "H48 1 H48" "H49 1 H49" "H50 0 H50" "H51 1 H51" "H52 1 H52" "H53 2 H53"
    "H54 1 H54" "H55 1 H55" "H56 1 H56" "H57 1 H57" "H58 0 H58" "H59 2 H59"
    "H60 1 H60" "H61 2 H61" "H62 0 H62 --trunk origin/main"
    "H63 0 H63" "H64 0 H64" "H65 0 H65" "H66 0 H66" "H67 0 H67" "H68 1 H68" "H69 1 H69"
    "FAC 0 FAC" "FA1 1 FA1" "FA2 1 FA2" "FA3 1 FA3" "FA5 1 FA5" "FA6 0 FA6" "FA7 0 FA7" "FA8 1 FA8" "FA9 1 FA9"
    "FA10 1 FA10" "FA11 0 FA11" "FA12 0 FA12" "FA14 0 FA14"
    "FU1g 0 FU1g" "FU1h 0 FU1h" "FU2 0 FU2" "FU3 1 FU3" "FU4 0 FU4" "FU5 0 FU5" "FU6 1 FU6"
    "EA 0 EA" "EB 0 EB" "EF 0 EF" "EV 0 EV" "ET 0 ET" "EBS 0 EBS" "EQ 0 EQ" "EX1 0 EX1" "EX7 0 EX7" "EU1 0 EU1"
    "EU2 0 EU2" "EXS 0 EXS" "FA13 1 FA13" "EN1 1 EN1" "EN2 1 EN2" "EN3 1 EN3"
    "H80 1 H80" "H81 1 H81" "H82 1 H82" "H83 1 H83" "H84 1 H84" "H85 1 H85" "H86 0 H86" "H87 0 H87" "H88 1 H88"
    "H89 1 H89" "H90 1 H90" "H91 1 H91" "H92 1 H92" "H93 1 H93" "H94 1 H94" "H95 0 H95"
    "H96 1 H96" "H97 0 H97" "H98 1 H98" "H99 1 H99" "H99b 0 H99b" "H99c 0 H99c" "RX1 1 RX1" "RX1c 0 RX1c" "RX2 1 RX2" "RX3 1 RX3" "RX4 1 RX4" "RX6 1 RX6" "RX7 0 RX7" "RX8 0 RX8" "H100 0 H100" "H101 1 H101"
    "MV1 1 MV1" "MV2 0 MV2" "MV3 2 MV3" "MV4 0 MV4" "MV5 0 MV5" "SY1 2 SY1" "SY2 2 SY2"
    "H102 0 H102 --db data/wi.db" "H103 1 H103 --db data/wi.db"
    "H104 1 H104" "H105 2 H105" "H106 2 H106" "H107 2 H107" "H108 2 H108" "H109 2 H109" "H110 1 H110" "H111 2 H111"
    "H112 2 H112" "H113 2 H113" "H114 2 H114" "H120 1 H120" "H121 1 H121"
)
[ "$REAL_OK" -eq 1 ] && CASES+=("H17 1 H17" "H17b 0 H17b")

declare -A RC
run_all() { # run_all <gate> <tag> [<case id>...] : fill RC[<tag>:<case>] (all cases, or only the ids given)
    local gate="$1" tag="$2" spec id want dir rest only=" ${*:3} "
    for spec in "${CASES[@]}"; do
        read -r id want dir rest <<< "$spec"
        [ $# -le 2 ] || case "$only" in *" $id "*) ;; *) continue ;; esac
        # shellcheck disable=SC2086
        bash "$gate" --root "$F/$dir" --quiet $rest >"$TMP/out_${tag}_${id}.txt" 2>&1
        RC["$tag:$id"]=$?
    done
}

# ── 1. the real gate on every case ─────────────────────────────────────────
run_all "$GATE" real
for spec in "${CASES[@]}"; do
    read -r id want dir rest <<< "$spec"
    got="${RC[real:$id]}"
    if [ "$got" = "$want" ]; then ok "$id expected exit $want, got $got"
    else bad "$id expected exit $want, got $got: $(tr '\n' ' ' < "$TMP/out_real_${id}.txt" | cut -c1-400)"; fi
done
[ "$REAL_OK" -eq 1 ] || echo "SKIPPED: H17 and H17b — the repository has no tracked $DB at HEAD (named, not passed)"

# R5-10: a failing `git for-each-ref` (listing remote-tracking refs) must be BLIND (exit 2), never "no remote copies".
# The shim is a test double for the git BINARY in a GATE-LOGIC test (§11.4.289(C)(2)); it fails ONLY for for-each-ref.
newrepo "$F/H70"; fx set "$F/H70/$DB" 3 on_date 2026-01-03; commit "$F/H70" trunk-edit
vehicle "$F/H70"; fx append "$F/H70/$DB" 7; commit "$F/H70" a1
mkdir -p "$TMP/shim70"
REALGIT="$(command -v git)"
printf '#!/bin/sh\ncase " $* " in *" for-each-ref "*) echo "fatal: simulated for-each-ref failure" >&2; exit 128;; esac\nexec %s "$@"\n' "$REALGIT" > "$TMP/shim70/git"
chmod +x "$TMP/shim70/git"
r510() { PATH="$TMP/shim70:$PATH" bash "$1" --root "$F/H70" --quiet > "$TMP/out_r510.txt" 2>&1; echo $?; }
got="$(r510 "$GATE")"
if [ "$got" = 2 ] && grep -q 'for-each-ref' "$TMP/out_r510.txt"; then ok "H70 failing for-each-ref is BLIND (2), names the cause"; else bad "H70 expected 2 naming for-each-ref, got $got: $(tr '\n' ' ' < "$TMP/out_r510.txt" | cut -c1-300)"; fi
# polarity: without the shim the same repo is judged normally (not 2)
PATH="$PATH" bash "$GATE" --root "$F/H70" --quiet >/dev/null 2>&1; g2=$?
if [ "$g2" != 2 ]; then ok "H70 control: same repo without the shim is not BLIND (exit $g2)"; else bad "H70 control: expected non-2 without shim"; fi
sed 's/if \[ "\$rc" -ne 0 \] || \[ -s "\$errf" \]; then/if false; then/' "$GATE" | sed "s|^EFFECTS_DEFAULT=.*|EFFECTS_DEFAULT=\"$EFFECTS_TBL\"|" > "$TMP/mut_r510.sh"
cmp -s "$GATE" "$TMP/mut_r510.sh" && bad "R510 mutant identical to gate (needle missing)"
got="$(r510 "$TMP/mut_r510.sh")"
if [ "$got" != 2 ]; then ok "R510 mutant (for-each-ref status ignored) killed by H70 (exit $got)"; else bad "R510 mutant SURVIVED"; fi

# ── the REAL engine (workable-items, built from this tree): what it writes passes; what it refuses, forged, FAILs ──
if command -v go >/dev/null 2>&1; then
    if ! ( cd "$REPO/scripts/workable-items" && GOPROXY=off go build -o "$TMP/wi" ./cmd/workable-items ) 2>"$TMP/wi.err"; then
        bad "the workable-items engine did not build: $(head -c 300 "$TMP/wi.err")"
    else
        E="$F/ENG"; mkdir -p "$E/docs/qa"; G "$E" init -q -b main
        printf 'a\n' > "$E/docs/qa/first.txt"; printf 'b\n' > "$E/docs/qa/second.txt"; : > "$E/docs/qa/empty.txt"
        wi() { ( cd "$E" && env -u WORKABLE_ITEMS_EVIDENCE_ROOT "$TMP/wi" "$@" ) >>"$TMP/wi.log" 2>&1; }
        sq() { python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); r=c.execute(sys.argv[2]).fetchone(); c.commit(); print(r[0] if r else "")' "$E/$DB" "$1"; }
        wi add Bug Low --db "$DB" --title "Engine fixture item" \
            --description "An item made by the real engine so the gate judges real rows." --prefix ENG \
            || envfail "engine add: $(tail -3 "$TMP/wi.log")"
        ID="$(sq 'select atm_id from items limit 1')"
        wi close "$ID" --db "$DB" --status fixed --evidence docs/qa/first.txt || envfail "engine close: $(tail -3 "$TMP/wi.log")"
        HID="$(sq "select id from item_history where event_type='Fixed'")"
        commit "$E" closed; vehicle "$E"
        for bad_ev in "" "   " docs/qa/nothere.txt docs/qa/empty.txt; do
            if wi correct-history-evidence --db "$DB" --atm-id "$ID" --history-id "$HID" --evidence-path "$bad_ev"; then
                bad "engine accepted --evidence-path '$bad_ev' (the gate's model of its refusals is wrong)"
            else ok "engine refuses --evidence-path '$bad_ev'"; fi
        done
        wi correct-history-evidence --db "$DB" --atm-id "$ID" --history-id "$HID" --evidence-path "  docs/qa/second.txt " --reason "  wrong file  " \
            || envfail "engine correct: $(tail -3 "$TMP/wi.log")"
        commit "$E" corrected
        out="$(bash "$GATE" --root "$E" 2>&1)"; rc=$?
        if [ "$rc" = 0 ] && grep -q 'correct-history-evidence correction' <<<"$out"; then ok "ENG1 the engine's own padded correction passes"
        else bad "ENG1 the engine's own correction: exit $rc: $(tr '\n' ' ' <<<"$out" | cut -c1-600)"; fi
        # ── ENGW (review gm_s3 F5): the audit-row grammar is ONE field of the shared table. The engine formats its audit row
        # with it and the gate parses with it, so a mutant of the field (or of the grammar the gate would otherwise hold
        # itself) changes what the gate says about the REAL engine's own correction row above.
        # the literal is DERIVED from the table's own prefix (review gm_s4 nit): its text before the first %d, plus the %d
        AUDLIT="$(python3 -I -c 'import json,sys; p=json.load(open(sys.argv[1],encoding="utf-8"))["correction_audit_prefix"]; print(p.split("%d")[0]+"%d")' "$EFFECTS_TBL")" || envfail "ENGW0 cannot read the prefix"
        [ -n "$AUDLIT" ] && [ "$AUDLIT" != "%d" ] || envfail "ENGW0 the derived grammar literal is empty"
        if [ "$(grep -cF -- "$AUDLIT" "$REPO/scripts/workable-items/cmd/workable-items/correct_evidence.go")" = 0 ] \
            && [ "$(grep -cF -- "$AUDLIT" "$GATE")" = 0 ]; then ok "ENGW0 neither the engine's writer nor the gate holds a second copy of the audit-row grammar ($AUDLIT)"
        else bad "ENGW0 a second copy of the audit-row grammar exists outside the shared table"; fi
        bash "$GATE" --root "$E" --quiet --effects "$EFFECTS_TBL" >/dev/null 2>&1; rc=$?
        if [ "$rc" = 0 ]; then ok "ENGW1 --effects with the tracked table: the engine's correction passes"; else bad "ENGW1 expected 0, got $rc"; fi
        pfx_mutant() { # pfx_mutant <name> <want exit: 1 = refused as a FAIL, 2 = prefix rejected as BLIND> <python expression over p giving the mutated correction_audit_prefix>
            local f="$TMP/pfx_$1.json"
            python3 -I - "$EFFECTS_TBL" "$f" "$3" <<'PY' || envfail "prefix mutant $1 did not apply"
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
p = d["correction_audit_prefix"]
q = eval(sys.argv[3])
if q == p:
    sys.exit(3)
d["correction_audit_prefix"] = q
json.dump(d, open(sys.argv[2], "w", encoding="utf-8"))
PY
            bash "$GATE" --root "$E" --quiet --effects "$f" >/dev/null 2>&1; rc=$?
            # the exact exit is asserted (review gm_s4 nit): any non-zero used to count, so a FAIL (1) and a BLIND (2) were one result
            if [ "$rc" = "$2" ]; then ok "$1 killed: the gate no longer accepts the engine's own correction (exit $rc, as declared)"; else bad "$1 expected exit $2, got $rc"; fi
        }
        pfx_mutant PX1 1 'p.replace("old=", "prev=")'
        pfx_mutant PX2 2 'p.replace("history_id=%d event=%s", "event=%s history_id=%d")'
        pfx_mutant PX3 2 'p.replace(" event=%s", "")'
        pfx_mutant PX4 1 'p.replace("evidence-corrected", "evidence-fixed")'
        pfx_mutant PX5 1 'p.replace(" old=", " ")'
        pfx_mutant PX6 1 'p.replace("history_id=", "id=")'
        pfx_mutant PX7 1 'p.replace("event=", "evt=")'
        pfx_mutant PX8 2 'p + "%s"'
        # ── review gm_s4 GG-SEAM: the gate's rules that only the --effects seam can show. seam_mut runs the real gate and a
        # one-place mutant of it on the same root and the same table: the real gate must give <want>, the mutant must differ.
        seam_mut() { # seam_mut <name> <root> <effects file> <want rc of the real gate> <old> <new>
            local g rr rm
            bash "$GATE" --root "$2" --quiet --effects "$3" >/dev/null 2>&1; rr=$?
            [ "$rr" = "$4" ] || { bad "$1 control: the real gate gave exit $rr on this table, expected $4"; return; }
            g="$(mutant "$1" 0 "$5" "$6")" || exit 2
            bash "$g" --root "$2" --quiet --effects "$3" >/dev/null 2>&1; rm=$?
            if [ "$rm" != "$rr" ]; then ok "$1 killed through --effects (real exit $rr, mutant exit $rm)"; else bad "$1 SURVIVED the --effects table (both exit $rr)"; fi
        }
        seam_tbl() { # seam_tbl <name> <python statements over the table dict d> : write a changed copy, refuse a no-op change
            python3 -I - "$EFFECTS_TBL" "$TMP/seam_$1.json" "$2" <<'PY' || envfail "seam table $1 did not apply"
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
before = json.dumps(d, sort_keys=True)
exec(sys.argv[3])
if json.dumps(d, sort_keys=True) == before:
    sys.exit(3)
json.dump(d, open(sys.argv[2], "w", encoding="utf-8"))
PY
        }
        seam_tbl SEAM7 'd["closure_events"] = [e for e in d["closure_events"] if e != "Fixed"]'
        seam_mut GG7 "$E" "$TMP/seam_SEAM7.json" 2 'selftest "$WORK/needle" "$EFFECTS"' 'selftest "$WORK/needle" "$EFFECTS_DEFAULT"'
        seam_tbl SEAM8 'd["empty_updated_reason"] = "x"'
        seam_mut GG8 "$E" "$TMP/seam_SEAM8.json" 2 'or empty != "none" ' ''
        seam_tbl SEAM9 'd["updated_rows"][0]["effect"] = "bogus"'
        seam_mut GG9 "$E" "$TMP/seam_SEAM9.json" 2 ' or not all(e in ("none", "set-nonterminal", "status-b") for _, e in rows)' ''
        seam_tbl SEAM11 'd["terminal_statuses"] = []'
        seam_mut GG11 "$E" "$TMP/seam_SEAM11.json" 2 'if not closure or not terminal or ' 'if '
        # the table path comes from the command line only: a missing file is BLIND, a stray environment variable is ignored
        bash "$GATE" --root "$E" --quiet --effects "$TMP/does_not_exist.json" >/dev/null 2>&1; rc=$?
        if [ "$rc" = 2 ]; then ok "ENGW2 a missing --effects file is BLIND (2)"; else bad "ENGW2 expected 2, got $rc"; fi
        CM_HISTORY_EFFECTS="$TMP/does_not_exist.json" bash "$GATE" --root "$E" --quiet >/dev/null 2>&1; rc=$?
        if [ "$rc" = 0 ]; then ok "ENGW3 a stray CM_HISTORY_EFFECTS naming a missing file is ignored"; else bad "ENGW3 expected 0, got $rc"; fi
        out="$(bash "$GATE" --root "$E" --effects "$TMP/pfx_PX1.json" 2>&1)"
        if grep -q 'caller-supplied file' <<<"$out"; then ok "ENGW4 a non-default table is announced in a NOTE line"; else bad "ENGW4 no announcement of the caller-supplied table"; fi
        sq "update item_history set evidence_path='' where id=$HID" >/dev/null
        sq "update item_history set evidence_path='' where reason like 'evidence-corrected%'" >/dev/null
        bash "$GATE" --root "$E" >/dev/null 2>&1; rc=$?
        if [ "$rc" = 1 ]; then ok "ENG2 the same pair forged to erase the evidence FAILs"; else bad "ENG2 expected 1, got $rc"; fi

        # ── ENGT (round 7, review r6 N1/N2): the closability decision against the REAL engine, over a table ──────────
        # Every sequence prefix over {C close, R reopen, M move to Issues, F move to Fixed}, then the correction K, then a suffix over
        # {none, C, R, M, F}, on two bases (item closed in P; item reopened in P). The engine decides: when it accepts K the
        # rows it wrote must pass the gate; when it refuses K the exact rows it would have written are forged and the
        # gate must FAIL. A sequence whose C/R/suffix step the engine itself refuses cannot be built and is not counted.
        mkbase() { # mkbase <dir> <closed|reopened>
            mkdir -p "$1/docs/qa"; G "$1" init -q -b main
            printf 'a\n' > "$1/docs/qa/first.txt"; printf 'b\n' > "$1/docs/qa/second.txt"; printf 'c\n' > "$1/docs/qa/r.txt"
            E="$1"
            wi add Bug Low --db "$DB" --title "Table item" --description "An item made by the real engine for the closability table." --prefix TBL || envfail "ENGT add"
            wi close TBL-001 --db "$DB" --status fixed --evidence docs/qa/first.txt || envfail "ENGT close"
            [ "$2" = closed ] || wi reopen --db "$DB" --id TBL-001 --why test-failed --who AI --when 2026-12-18 --incident docs/qa/r.txt || envfail "ENGT reopen"
            commit "$1" base
        }
        engop() { # engop <dir> <C|R> : one engine step on the item; its rc
            E="$1"
            case "$2" in
                C) wi close TBL-001 --db "$DB" --status fixed --evidence docs/qa/first.txt ;;
                R) wi reopen --db "$DB" --id TBL-001 --why test-failed --who AI --when 2026-12-18 --incident docs/qa/r.txt ;;
                M) wi move --db "$DB" --id TBL-001 --to Issues --status 'In progress' --why 'resume work' ;;
                F) wi move --db "$DB" --id TBL-001 --to Fixed --status completed --why 'done again' --evidence docs/qa/first.txt ;;
            esac
        }
        ENGT_N=0; ENGT_SKIP=0
        for base in closed reopened; do
            mkbase "$F/ENGT_$base" "$base"
            E="$F/ENGT_$base"; HIDT="$(sq "select id from item_history where event_type='Fixed' order by id limit 1")"
            # round 8 (review gm_s1 G1): M = move to Issues (non-terminal), F = move to Fixed (terminal); every prefix of
            # length <= 2 over {C,R,M,F} plus the old length-3 C/R prefixes; M/F suffixes after prefixes of length <= 2.
            for pre in "" C R M F CC CR RC RR CM CF RM RF MC MR MM MF FC FR FM FF CCC CCR CRC CRR RCC RCR RRC RRR; do
                for suf in "" C R M F; do
                    case "$suf" in M|F) [ "${#pre}" -le 2 ] || continue ;; esac
                    d="$F/ENGT_${base}_${pre:-n}_${suf:-n}"; cp -a "$F/ENGT_$base" "$d"; G "$d" checkout -q -b vehicle
                    E="$d"; built=1
                    for ((i = 0; i < ${#pre}; i++)); do engop "$d" "${pre:i:1}" >/dev/null 2>&1 || { built=0; break; }; done
                    if [ "$built" = 0 ]; then ENGT_SKIP=$((ENGT_SKIP + 1)); continue; fi
                    if wi correct-history-evidence --db "$DB" --atm-id TBL-001 --history-id "$HIDT" --evidence-path docs/qa/second.txt --reason fixture; then want=0
                    else
                        want=1   # forge exactly what correct_evidence.go would have written had it accepted
                        python3 -I - "$d/$DB" "$HIDT" <<'PY' || envfail "ENGT forge"
import sqlite3, sys
c = sqlite3.connect(sys.argv[1]); c.execute("pragma synchronous=off"); hid = int(sys.argv[2])
c.execute("update item_history set evidence_path=? where id=?", ("docs/qa/second.txt", hid))
c.execute("insert into item_history (atm_id, event_type, by, on_date, reason, evidence_path, occurred_at, occurred_at_source) values (?,?,?,date('now'),?,?,NULL,'UNKNOWN')",
          ("TBL-001", "Updated", "AI", 'evidence-corrected history_id=%d event=Fixed old="docs/qa/first.txt" reason=fixture' % hid, "docs/qa/second.txt"))
c.commit()
PY
                    fi
                    if [ -n "$suf" ] && ! engop "$d" "$suf" >/dev/null 2>&1; then ENGT_SKIP=$((ENGT_SKIP + 1)); continue; fi
                    commit "$d" seq
                    bash "$GATE" --root "$d" --quiet >/dev/null 2>&1; rc=$?
                    ENGT_N=$((ENGT_N + 1))
                    if [ "$rc" = "$want" ]; then ok "ENGT $base/${pre:--}/K/${suf:--}: engine $([ "$want" = 0 ] && echo accepts || echo refuses) K, gate exit $rc"
                    else bad "ENGT $base/${pre:--}/K/${suf:--}: engine $([ "$want" = 0 ] && echo accepts || echo refuses) K (gate must exit $want) but the gate exited $rc"; fi
                done
            done
        done
        # ENGM: the real engine's `move` row has the form the gate parses; the same row as an OLDER release wrote it (free --why
        # text) cannot be classified: the gate is BLIND (2), never a guess.
        d="$F/ENGT_legacy"; cp -a "$F/ENGT_reopened" "$d"; G "$d" checkout -q -b vehicle; E="$d"
        if engop "$d" F >/dev/null 2>&1 && wi correct-history-evidence --db "$DB" --atm-id TBL-001 --history-id "$HIDT" --evidence-path docs/qa/second.txt --reason fixture; then
            mv_reason="$(sq "select reason from item_history where reason like 'status: %' order by id desc limit 1")"
            if [ "$mv_reason" = 'status: Reopened -> Completed (→ Fixed.md) | why: done again' ]; then ok "ENGM1 the engine's move row is '$mv_reason'"
            else bad "ENGM1 the engine's move row is '$mv_reason' (the gate parses status: A -> B | why: ..)"; fi
            commit "$d" seq; bash "$GATE" --root "$d" --quiet >/dev/null 2>&1; rc=$?
            if [ "$rc" = 0 ]; then ok "ENGM2 the engine's own move + correction passes"; else bad "ENGM2 expected 0, got $rc"; fi
            sq "update item_history set reason='done again' where reason like 'status: % | why: done again'" >/dev/null
            commit "$d" legacy; bash "$GATE" --root "$d" --quiet >/dev/null 2>&1; rc=$?
            if [ "$rc" = 2 ]; then ok "ENGM3 the same move row as an older release wrote it (free --why) is BLIND"; else bad "ENGM3 expected 2, got $rc"; fi
        else bad "ENGM the engine did not build the move + correction sequence"; fi
        # ── ENVSEAM (review gm_s3 F1): a stray CM_HISTORY_EFFECTS in the environment must not change any verdict ─────
        # permissive table: Updated and Reopened count as closure events, so every engine-REFUSED correction would pass
        permissive="$TMP/permissive_effects.json"
        python3 -I - "$EFFECTS_TBL" "$permissive" <<'PY' || envfail "permissive table"
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
d["closure_events"] = d["closure_events"] + ["Updated", "Reopened"]
json.dump(d, open(sys.argv[2], "w", encoding="utf-8"))
PY
        forge_corr() { # forge_corr <dir> <history id> : the exact rows correct_evidence.go would have written had it accepted
            python3 -I - "$1/$DB" "$2" <<'PY' || envfail "ENVSEAM forge"
import sqlite3, sys
c = sqlite3.connect(sys.argv[1]); c.execute("pragma synchronous=off"); hid = int(sys.argv[2])
c.execute("update item_history set evidence_path=? where id=?", ("docs/qa/second.txt", hid))
c.execute("insert into item_history (atm_id, event_type, by, on_date, reason, evidence_path, occurred_at, occurred_at_source) values (?,?,?,date('now'),?,?,NULL,'UNKNOWN')",
          ("TBL-001", "Updated", "AI", 'evidence-corrected history_id=%d event=Fixed old="docs/qa/first.txt" reason=fixture' % hid, "docs/qa/second.txt"))
c.commit()
PY
        }
        for scen in move block; do
            d="$F/ENVSEAM_$scen"; mkbase "$d" closed; G "$d" checkout -q -b vehicle; E="$d"
            HIDS="$(sq "select id from item_history where event_type='Fixed' order by id limit 1")"
            case "$scen" in
                move) engop "$d" M >/dev/null 2>&1 || envfail "ENVSEAM move" ;;
                # block works on an OPEN item only (blockCmd: "not found in Issues" for a closed one), so the item is reopened first;
                # the correction is then refused because the item is not terminal at the audit row (review gm_s4: this scenario never ran)
                block) engop "$d" R >/dev/null 2>&1 || envfail "ENVSEAM reopen before block"
                       wi block --db "$DB" --id TBL-001 --details "needs a decision" --why y --unblock "[A] a" --who o || envfail "ENVSEAM block" ;;
            esac
            if wi correct-history-evidence --db "$DB" --atm-id TBL-001 --history-id "$HIDS" --evidence-path docs/qa/second.txt --reason fixture; then
                bad "ENVSEAM $scen: the engine ACCEPTED the correction (the scenario no longer refuses)"; continue
            fi
            forge_corr "$d" "$HIDS"; commit "$d" seq
            bash "$GATE" --root "$d" --quiet >"$TMP/env_plain.txt" 2>&1; rc0=$?
            CM_HISTORY_EFFECTS="$permissive" bash "$GATE" --root "$d" --quiet >"$TMP/env_stray.txt" 2>&1; rc1=$?
            bash "$GATE" --root "$d" --quiet --effects "$permissive" >/dev/null 2>&1; rc2=$?
            if [ "$rc0" = 1 ] && [ "$rc1" = 1 ] && cmp -s "$TMP/env_plain.txt" "$TMP/env_stray.txt"; then ok "ENVSEAM $scen: a stray CM_HISTORY_EFFECTS changes neither the exit code (1) nor a byte of the output"
            else bad "ENVSEAM $scen: plain rc=$rc0, with the stray variable rc=$rc1 (both must be 1 with identical output)"; fi
            if [ "$rc2" != 1 ]; then ok "ENVSEAM $scen control: the same permissive table through --effects DOES flip the verdict (exit $rc2), so the test could see an override"
            else bad "ENVSEAM $scen control: the permissive table through --effects did not change the verdict"; fi
        done
        # ── ENGW5 (review gm_s3 F5, reviewer mutant GM3): an engine whose writer drifts from the gate's grammar is caught ──
        # A copy of the engine with the table's correction_audit_prefix changed (the shared field the writer formats with):
        # the gate with the TRACKED table must refuse the rows that engine writes; with the SAME changed table through
        # --effects the pair agrees again, which is the proof that writer and reader share one source.
        W="$TMP/wi_gm3"; mkdir -p "$W/cmd" || envfail "mkdir $W"
        cp -a "$REPO/scripts/workable-items/go.mod" "$REPO/scripts/workable-items/go.sum" "$W/" || envfail "copy go.mod"
        cp -a "$REPO/scripts/workable-items/cmd/workable-items" "$W/cmd/" || envfail "copy engine"
        python3 -I - "$W/cmd/workable-items/history_effects.json" <<'PY' || envfail "gm3 mutate"
import json, sys
p = sys.argv[1]
d = json.load(open(p, encoding="utf-8"))
old_prefix = d["correction_audit_prefix"]
d["correction_audit_prefix"] = old_prefix.replace("old=", "previous=")
if d["correction_audit_prefix"] == old_prefix:
    sys.exit(3)   # the mutation must change the prefix (review gm_s4: a needle that no longer occurs is BLIND, not a pass)
json.dump(d, open(p, "w", encoding="utf-8"))
PY
        if ( cd "$W" && GOPROXY=off go build -o "$TMP/wi_gm3_bin" ./cmd/workable-items ) 2>"$TMP/wi_gm3.err"; then
            d="$F/ENGW5"; mkdir -p "$d/docs/qa"; G "$d" init -q -b main
            printf 'a\n' > "$d/docs/qa/first.txt"; printf 'b\n' > "$d/docs/qa/second.txt"
            wi3() { ( cd "$d" && env -u WORKABLE_ITEMS_EVIDENCE_ROOT "$TMP/wi_gm3_bin" "$@" ) >>"$TMP/wi.log" 2>&1; }
            wi3 add Bug Low --db "$DB" --title "Drift fixture" --description "An item for the writer-drift mutant of the audit grammar." --prefix TBL || envfail "gm3 add"
            wi3 close TBL-001 --db "$DB" --status fixed --evidence docs/qa/first.txt || envfail "gm3 close"
            commit "$d" closed; vehicle "$d"
            hidg="$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("select id from item_history where event_type=\"Fixed\"").fetchone()[0])' "$d/$DB")"
            wi3 correct-history-evidence --db "$DB" --atm-id TBL-001 --history-id "$hidg" --evidence-path docs/qa/second.txt --reason fixture || envfail "gm3 correct"
            commit "$d" corrected
            bash "$GATE" --root "$d" --quiet >/dev/null 2>&1; rc=$?
            if [ "$rc" = 1 ]; then ok "ENGW5 GM3: an engine writing a different audit grammar is refused by the gate holding the tracked table (exit 1)"; else bad "ENGW5 GM3 expected 1, got $rc"; fi
            bash "$GATE" --root "$d" --quiet --effects "$W/cmd/workable-items/history_effects.json" >/dev/null 2>&1; rc=$?
            if [ "$rc" = 0 ]; then ok "ENGW6 the same engine and the same table through --effects agree again (writer and reader share one source)"; else bad "ENGW6 expected 0, got $rc"; fi
            # review gm_s4 GG6: a comparator that reads the DEFAULT table instead of --effects refuses the same rows ENGW6 accepts
            seam_mut GG6 "$d" "$W/cmd/workable-items/history_effects.json" 0 'compare "$1" "$2" "$3" "$EVROOT" "$EFFECTS"' 'compare "$1" "$2" "$3" "$EVROOT" "$EFFECTS_DEFAULT"'
        else bad "ENGW5 the drifted engine copy did not build: $(head -c 300 "$TMP/wi_gm3.err")"; fi
        [ "$ENGT_N" -ge 60 ] && ok "ENGT table covered $ENGT_N realizable sequences ($ENGT_SKIP not buildable by the engine)" || bad "ENGT table covered only $ENGT_N sequences"
    fi
else
    echo "SKIPPED: the real-engine cases ENG1/ENG2 — no go toolchain on this host (named, not passed)"
fi

# ── 2. mutants ─────────────────────────────────────────────────────────────
# changed_ids <tag> : print every case id whose exit code differs from the real gate's
changed_ids() {
    local spec id want dir rest
    for spec in "${CASES[@]}"; do
        read -r id want dir rest <<< "$spec"
        [ -n "${RC[$1:$id]+x}" ] || continue   # a case this mutant was not run on
        [ "${RC[$1:$id]}" = "${RC[real:$id]}" ] || printf '%s(%s->%s) ' "$id" "${RC[real:$id]}" "${RC[$1:$id]}"
    done
}

CTRL="H1 H2 H5 H8 H16 H35a H80 H96 H97 H104 RX1c H99b"
check_mutant() { # check_mutant <name> <needle-off> <old> <new> <killer cases...>|EQUIVALENT
    local name="$1" noff="$2" old="$3" new="$4" g diffs k hit w
    shift 4
    g="$(mutant "$name" "$noff" "$old" "$new")" || exit 2
    # Round 7 (review r6 observation): a mutant runs only its named killers plus the fixed control set; an EQUIVALENT
    # mutant must change NO case, so it still runs all of them. A mutant is killed exactly when a named killer changes,
    # so the kill power is the same as running every case; the control cases only show collateral change (NOTE).
    if [ "$1" = "EQUIVALENT" ]; then run_all "$g" "$name"; else run_all "$g" "$name" "$@" $CTRL; fi
    diffs="$(changed_ids "$name")"
    if [ "$1" = "EQUIVALENT" ]; then
        if [ -z "$diffs" ]; then ok "$name equivalent as recorded: no case changes"
        else bad "$name was recorded equivalent but changed: $diffs"; fi
        return
    fi
    for k in "$@"; do
        hit=""
        for w in $diffs; do [ "${w%%(*}" = "$k" ] && hit="$w"; done
        if [ -n "$hit" ]; then
            ok "$name killed by $hit"
        elif [ "$REAL_OK" -eq 0 ] && { [ "$k" = H17 ] || [ "$k" = H17b ]; }; then
            echo "SKIPPED: $name killer $k (no real database)"
        else
            bad "$name NOT killed by $k (changed: ${diffs:-nothing})"
        fi
    done
}

E='diffs = [c for c in common if pr[pc.index(c)] != tr[ti[c]]]'
check_mutant GM0 0 "" "" EQUIVALENT
check_mutant GMN 1 "" "" EQUIVALENT
check_mutant GM1 0 "$E" 'diffs = []' H2
check_mutant GM1N 1 "$E" 'diffs = []' H2 H3 H14 H15 H17
check_mutant GM2N 1 'v.append("row id %d was deleted" % rid)' 'pass' H4
check_mutant GM3N 1 'if nid <= maxp:' 'if False:' H9
check_mutant GM4N 1 'if c not in ti:
            v.append' 'if False:
            v.append' H10
check_mutant GM5N 1 'and reason_tail_ok(tail))' 'and True)' H33 H89 H90 H91
check_mutant GM6N 1 'if ev not in CLOSURE:' 'if False:' H7
check_mutant GM7N 1 'if diffs == ["evidence_path"] and sanctioned(rid, pr, tr):' 'if False:' H5
check_mutant GM8N 1 'common = [c for c in pc if c in ti]' 'common = [c for c in tc]' H16
check_mutant GM9 0 'if [ "$WORKTREE" -eq 1 ] && [ "$HEAD_HAS" -eq 1 ]; then' 'if false; then' H3 H20 H21
check_mutant GM10 0 'if [ ! -e "${WT_DB}-wal" ] && cmp -s' 'if cmp -s' H21
check_mutant GM11 0 'elif [ "$OLDEST" != "$HEAD_SHA" ]; then' 'elif false; then' H2
check_mutant GM12 0 'if [ -z "$BASE_SHA" ] && P1=' 'if false && P1=' H54 H55 H56 H57
check_mutant GM13 0 'skip "no ${DB_REL} at HEAD or in the working tree' 'echo PASS; exit 0; skip "no ${DB_REL} at HEAD or in the working tree' H11
check_mutant GM14 0 'if [ -n "$BASE_REV" ]; then' 'if false; then' H15 H18
check_mutant GM15 0 'fail "C2 base ${BASE_SHA:0:12} -> HEAD: ${DB_REL} is tracked' 'note "C2 base ${BASE_SHA:0:12} -> HEAD: ${DB_REL} is tracked' H22
check_mutant GM16 0 'fail "C2 HEAD -> working tree: ${DB_REL} is tracked at HEAD and missing' 'note "C2 HEAD -> working tree: ${DB_REL} is tracked at HEAD and missing' H20
check_mutant GM17 0 'blind "the comparator could not read the databases for $3"' 'pass "comparator error ignored for $3"' H23
check_mutant GM18 0 '|| blind "${DB_REL} at $1 is not an SQLite database' '|| true "${DB_REL} at $1 is not an SQLite database' H53
check_mutant GM19 0 '[ ! -e "$WT_DB" ] && [ "$BASE_HAS" -eq 0 ]; then' '[ ! -e "$WT_DB" ]; then' H22
check_mutant GM20 0 'if [ -z "$BASE_ERR" ] || ! trunk_has_db; then' 'if true; then' H25
check_mutant GM21 0 'if [ -z "$BASE_ERR" ] || ! trunk_has_db; then' 'if false; then' H24
check_mutant GM22 0 '[ -z "$BASE_ERR" ] || blind "$BASE_ERR"' 'true' H25 H26

# ── review round 4 (R2): the reviewer's AHR mutants and our own, one per condition of the sanctioned correction ──
check_mutant AHR1N 1 '(g(a, "atm_id") == g(trow_r, "atm_id")
                and g(a, "event_type")' '(g(a, "event_type")' H27
check_mutant AHR2N 1 '                and g(a, "by") == "AI"
' '' H28
check_mutant AHR3N 1 'if steps and (cur or "") == go_trim(target or ""):' 'if steps:' H29 H38
# AHR4N is equivalent: an audit row's expected reason embeds "history_id=<rid> event=", so one audit row can match
# the steps of one row only; every row id is judged once (sorted(prow) has no duplicates); and one chain walk is a
# single forward pass over `added`, so it never meets the same audit row twice. `used` is a second, redundant fence.
check_mutant AHR4N 1 'if k in used:
                continue' 'if False:
                continue' EQUIVALENT
check_mutant AHR5N 1 'added = [trow[n] for n in new_ids if n > maxp]' 'added = [trow[n] for n in sorted(trow)]' H30
check_mutant AHR6N 1 'if diffs == ["evidence_path"] and sanctioned(rid, pr, tr):' 'if "evidence_path" in diffs and sanctioned(rid, pr, tr):' H31
check_mutant AHM1N 1 '                and g(a, "event_type") == "Updated"
' '' H32
check_mutant AHM2N 1 'return r != "" and go_trim(r) == r' 'return go_trim(r) == r' H89
check_mutant AHM3N 1 'CORRECTION_PREFIX % (rid, ev)  #' 'CORRECTION_PREFIX % (rid, "Fixed")  #' H35a H35b H35c
check_mutant AHM7N 1 'CORRECTION_PREFIX % (rid, ev)  #' 'CORRECTION_PREFIX % (rid, "Implemented")  #' H34 H5
check_mutant AHM4N 1 'if ev not in CLOSURE:' 'if ev not in (CLOSURE - {"Obsolete"}):' H35c
check_mutant AHM5N 1 'CORRECTION_PREFIX % (rid, ev)  #' 'CORRECTION_PREFIX % (3, ev)  #' H36 H5
check_mutant GG13 0 '        if not reason.startswith(prefix):
            return False
' '' H120
check_mutant GG14 0 '        if ev not in CLOSURE:
            return False
' '' H121
check_mutant CW2N 1 '                cur = g(a, "evidence_path")
' '' H5 H37
check_mutant CW3N 1 'if steps and (cur or "") == go_trim(target or ""):' 'if (cur or "") == go_trim(target or ""):' H39
# non-text values: each type check is load-bearing only together with the judge's crash guard (GM23): either one
# alone turns a comparator crash into BLIND or into a type-check FAIL, never into a PASS.
check_mutant GM23 0 '[ "$nv" -gt 0 ] ||' 'true ||' EQUIVALENT
check_mutant GM24N 1 'if not all(v is None or isinstance(v, str) for v in (cur, target)):' 'if False:' H51
check_mutant AHM6N 1 'if not isinstance(reason, str):' 'if False:' H52
X_OLD2='[ "$nv" -gt 0 ] ||' X_NEW2='true ||'
check_mutant GM2324 1 'if not all(v is None or isinstance(v, str) for v in (cur, target)):' 'if False:' H51
check_mutant GM23AHM6 1 'if not isinstance(reason, str):' 'if False:' H52
X_OLD2='' X_NEW2=''

# ── review of 91356a6a, F1: one mutant per engine precondition ──
check_mutant EP1 1 'if aev == "":' 'if False:' H80 H81 H82
check_mutant EP2 1 'if "\x00" in aev:' 'if False:' H88
check_mutant EP3 1 'and go_trim(r) == r and' 'and' H90
check_mutant EP4 1 ' and "\x00" not in r' '' H91
check_mutant EP5 1 'if not re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}", str(g(a, "on_date"))):' 'if False:' H92
check_mutant EP6 1 'if g(a, "occurred_at") is not None:' 'if False:' H93
check_mutant EP7 1 'if g(a, "occurred_at_source") not in (None, "UNKNOWN"):' 'if False:' H94
check_mutant EP8 1 'if not evidence_resolves(evroot, cur):' 'if False:' H83 H84 H85 H103
check_mutant EP9 1 'return bool(os.listdir(path))' 'return True' H85
check_mutant EP10 1 'and st.st_size > 0' '' H84
check_mutant EP11 1 'if not item_was_closable(added[steps[-1]]):' 'if False:' H96 H98 H101
check_mutant EP12 1 'rank = (0 if loc == "Fixed" else 1,' 'rank = (0 if loc == "Issues" else 1,' H100 H101
# round 7: the closability decision is closable_at() over the item's earlier rows (mutants derived from the table)
check_mutant EP13 1 '        elif ev in reopen:
            terminal, unknown = False, None' '        elif False:
            terminal, unknown = False, None' RX1 RX2 RX3
check_mutant EP13b 1 '        if ev in closure:
            terminal, unknown = True, None' '        if False:
            terminal, unknown = True, None' H99b H99c
check_mutant RVM1 1 'earlier = [b for b in mine if g(b, "id") < g(a, "id")]' 'earlier = [b for b in mine]' RX1c H99b
check_mutant EP13d 1 'mine = [b for b in added if g(b, "atm_id") == atm]' 'mine = [b for b in added]' RX8
check_mutant EP13e 1 '    terminal = bool(base_terminal)' '    terminal = True' H96 RX4
check_mutant EP13f 1 '    terminal = bool(base_terminal)' '    terminal = False' H97 RX1c
check_mutant EP13g 1 '        for m in (p_items, t_items):' '        for m in (t_items, p_items):' RX4
check_mutant EP13h 1 'terminal, unknown = go_trim(m.group(2)) in terminal_set, None' 'terminal, unknown = True, None' RX6 MV1
check_mutant EP13i 1 'terminal, unknown = go_trim(m.group(2)) in terminal_set, None' 'terminal, unknown = False, None' RX7 MV2
check_mutant EP13j 1 '    for ev, reason in earlier:' '    for ev, reason in reversed(earlier):' RX2 RX3
check_mutant EP13k 1 'if m is not None and atm in m:' 'if m is not None and atm in m and False:' H97
check_mutant FC1 1 '        if res and p_items is not None and atm in p_items' '        if False and p_items is not None and atm in p_items' SY1 SY2
check_mutant FC2 1 '            if end is not None and end != (isinstance(t_stat, str)' '            if False and end != (isinstance(t_stat, str)' SY1 SY2
check_mutant FC4 1 '                end = None  # a later row' '                end = True  # a later row' MV5
check_mutant FC3 1 '        if res and p_items is not None and atm in p_items' '        if p_items is not None and atm in p_items' RX4
check_mutant EP14 0 'if [ "${EVDIR##*/}" = docs ]; then' 'if false; then' H5

# F2: one mutant per sign of a partial ref read
check_mutant PR1 0 'if [ "$rc" -ne 0 ] || [ -s "$errf" ]; then' 'if [ "$rc" -ne 0 ]; then' H105 H106
check_mutant PR2 0 'def onerror(e):
    die(' 'def onerror(e):
    return
    die(' H108 H112
check_mutant PR3 0 'else REF_ERR="trunk ref ${r} does not resolve to a commit"; fi' 'else :; fi' H109
check_mutant PR4 0 'die("reflog %s line %d is not a reflog entry" % (log, n))' 'pass' H113
check_mutant PR5 0 '[ -n "$HEAD_SHA" ] || [ -z "$REF_ERR" ] || blind "$REF_ERR"' 'true' H114

# ── review round 5 (F3/F4): the old= decoder and the padded intermediate of a double correction ──────────────────
check_mutant OM1 1 '        if first:
            return b == exact' '        if False:
            return b == exact' FA13
# OM2 is masked at gate level: is_audit (OM6) already refuses any untrimmed audit value before old_possible sees it.
# The guard itself is pinned where it is reachable, by the unit mutant UOP1 (same edit) below.
check_mutant OM2 1 'if go_trim(a) != a:' 'if False:' EQUIVALENT
check_mutant OM3 1 '    fillers = ("", "\n", "\r", " " * 130)' '    fillers = ("", " " * 130)' H66 FA6 FA7
check_mutant OM4 1 '                    if snippet(w1 + a + q + f2) == b:' '                    if True:' H68 FA1 FA2 FA3 FA5 FA8 FA9
check_mutant OM5 1 '            return b == exact' '            return True' H69 FA13
check_mutant OM6 1 '        if not isinstance(aev, str) or go_trim(aev) != aev:' '        if not isinstance(aev, str):' FA14
check_mutant OM7 1 '(cur or "") == go_trim(target or "")' '(cur or "") == (target or "").strip()' FU3 FU4
check_mutant UQ1 1 '        elif e in "xuU":' '        elif e in "xU":' H63
check_mutant UQ2 1 '        if e in ESC1:
            out.append(ESC1[e]); i += 1' '        if False:
            pass' H64
check_mutant UQ3 1 '        if ch == '"'"'"'"'"':
            return bytes(out), i + 1' '        if False:
            return bytes(out), i + 1' H5

# ── review round 4 (R3): base selection ──────────────────────────────────────────────────────────────────────
check_mutant BM1 0 'done <<<"$REF_LIST" ;;' 'done < /dev/null ;;' H40 H41 H41s H45 H46
check_mutant BM1S 0 'case "$r" in refs/remotes/?*/"$TRUNK"|refs/heads/"$TRUNK") ;; *) continue ;; esac' 'case "$r" in refs/remotes/*|refs/heads/"$TRUNK") ;; *) continue ;; esac' H41x
check_mutant BM2 0 'elif LT="$(git' 'elif false && LT="$(git' H43 H44
check_mutant BM3 0 'BASE_ERR="no trunk ref' 'NOTRUNK_IGNORED="no trunk ref' H42
check_mutant BM4 0 'OLDEST="$(git -C "$ROOT" merge-base --octopus "${MBS[@]}" 2>/dev/null)"' 'OLDEST="${MBS[0]}"' H49
check_mutant BM5 0 '&& git -C "$ROOT" merge-base --is-ancestor "$R1" "$HEAD_SHA" 2>/dev/null' '&& true' H50
check_mutant BM6 0 '[ "$R1" != "$HEAD_SHA" ]' 'true' H57
check_mutant BM7 0 '[ "$LT" = "$HEAD_SHA" ]' 'true' H58
check_mutant BM8 0 'then add_trunk "$TRUNK" "$t"; fi' 'then true; fi' H2
check_mutant BM9 0 'BASE_ERR="HEAD and the trunk ref(s)' 'NOSHARE_IGNORED="HEAD and the trunk ref(s)' H59
check_mutant BM10 0 'elif [ "$OLDEST" != "$HEAD_SHA" ]; then' 'elif false; then' H2
check_mutant BM11 0 'if [ "${#MBS[@]}" -eq 0 ]; then' 'if [ "${#NOSHARE[@]}" -gt 0 ]; then' H60
check_mutant BM12 0 'BASE_ERR="the merge-bases of HEAD with' 'NOOCT_IGNORED="the merge-bases of HEAD with' H61
check_mutant BM13 0 '*/*|*:*|*^*|*~*|*@*) ;;' '__never_matches__) ;;' H62
check_mutant BM14 0 '[ -n "$r" ] || continue' 'true' EQUIVALENT


# ── 3. Go oracle (review r5 R5-01..R5-03): the comparator's string rules against the real Go code ─────────────────
# correct_evidence.go / sync.go firstLine are re-run as a small Go program (the same three statements, the same
# strings/fmt calls) on a corpus; the Python comparator must agree on TrimSpace, on the old= snippet, on the %q
# decoding and must accept (old_possible) every old the engine can write. Needs `go`; without it this section is
# SKIPPED (named, not passed).
GO_OK=0
if command -v go >/dev/null 2>&1; then
    mkdir -p "$TMP/gorc" && cat > "$TMP/gorc/oracle.go" <<'GO'
package main

import (
	"bufio"
	"encoding/hex"
	"fmt"
	"os"
	"strings"
)

func firstLine(s string) string {
	if i := strings.IndexAny(s, "\r\n"); i >= 0 {
		s = s[:i] + " …"
	}
	if len(s) > 120 {
		s = s[:120] + " …"
	}
	return s
}

func main() {
	sc := bufio.NewScanner(os.Stdin)
	sc.Buffer(make([]byte, 1<<20), 1<<20)
	for sc.Scan() {
		raw, err := hex.DecodeString(strings.TrimSpace(sc.Text()))
		if err != nil {
			fmt.Println("ERR")
			continue
		}
		u := string(raw)
		snip := firstLine(u)
		if len(snip) > 80 {
			snip = snip[:80] + "…"
		}
		fmt.Printf("%s\t%s\t%s\t%q\t%q\n", hex.EncodeToString(raw), hex.EncodeToString([]byte(strings.TrimSpace(u))),
			hex.EncodeToString([]byte(snip)), snip, u)
	}
}
GO
    cat > "$TMP/gorc/corpus.py" <<'PY'
import sys
out = []
def add(b):
    out.append(b)
for c in list(range(0, 0x3100)) + list(range(0x10000, 0x10200)) + list(range(0xE0000, 0xE0200)) + [0x10FFFF, 0xFEFF, 0x2FFFF]:
    if 0xD800 <= c <= 0xDFFF:
        continue
    ch = chr(c).encode("utf-8")
    add(b"a" + ch + b"b"); add(ch + b"docs/qa/x"); add(b"docs/qa/x" + ch); add(ch + b"docs/qa/x" + ch)
for b in range(0x80, 0x100):
    add(b"a" + bytes([b]) + b"b")
add(b"docs/qa/" + b"x" * 70 + "日z".encode()); add(b"docs/qa/" + b"x" * 69 + "日z".encode()); add(b"docs/qa/" + b"x" * 71 + "日z".encode())
add(b"x" * 79); add(b"x" * 80); add(b"x" * 81); add(b"x" * 119); add(b"x" * 120); add(b"x" * 121); add(b"x" * 200)
add(b"x" * 78 + "日".encode()); add(b"x" * 118 + "日".encode()); add(b"x" * 117 + "日".encode())
for n in (0, 1, 76, 77, 78, 79, 80, 116, 117, 118, 119, 120, 121, 130):
    for br in (b"\n", b"\r", b"\r\n"):
        add(b"x" * n + br + b"y"); add(b" " * n + br + b"docs/qa/y"); add(br + b"x" * n)
for n in (0, 1, 2, 70, 77, 78, 79, 80, 81, 119, 120, 121, 130):
    for sp in (b" ", b"\t", "　".encode(), b"\xc2\xa0", b"\x85" if False else b"\xc2\x85"):
        add(sp * n + b"docs/qa/mid.txt" + sp * n)
        add(sp * n + b"docs/qa/mid.txt")
        add(b"docs/qa/mid.txt" + sp * n)
        add(sp * n + b"\n" + b"docs/qa/mid.txt")
        add(b"docs/qa/mid.txt" + sp * n + b"\n" + b"z")
add(b""); add(b"\x1c\x1d\x1e\x1f"); add(b"\x1cdocs\x1f"); add(b"\xe2\x80\xa8docs/qa/m\xe2\x80\xa9")
for u in out:
    print(u.hex())
PY
    python3 -I "$TMP/gorc/corpus.py" > "$TMP/gorc/corpus.hex" && ( cd "$TMP/gorc" && go run oracle.go < corpus.hex > oracle.out 2> oracle.err ) \
        && [ -s "$TMP/gorc/oracle.out" ] && GO_OK=1
    [ "$GO_OK" -eq 1 ] || { echo "FAIL: the Go oracle did not run: $(head -c 300 "$TMP/gorc/oracle.err")"; FAIL=$((FAIL + 1)); }
else
    echo "SKIPPED: section 3 (Go oracle) — no go toolchain on this host (named, not passed)"
fi
cat > "$TMP/gorc/unit.py" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("cmpmod", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
bad = []
n = 0
for line in open(sys.argv[2], encoding="utf-8"):
    f = line.rstrip("\n").split("\t")
    if len(f) != 5:
        bad.append("oracle line malformed: %r" % line[:80]); continue
    u = bytes.fromhex(f[0]); trim = bytes.fromhex(f[1]); snip = bytes.fromhex(f[2]); qsnip, qraw = f[3], f[4]
    us = u.decode("utf-8", "surrogateescape"); n += 1
    tag = f[0][:40]
    if m.go_trim(us).encode("utf-8", "surrogateescape") != trim:
        bad.append("TrimSpace differs for %s" % tag)
    if m.snippet(us) != snip:
        bad.append("snippet differs for %s" % tag)
    r = m.go_unquote_at(qsnip)
    if r is None or r[0] != snip or r[1] != len(qsnip):
        bad.append("%%q decode of the snippet differs for %s" % tag)
    r = m.go_unquote_at(qraw)
    if r is None or r[0] != u or r[1] != len(qraw):
        bad.append("%%q decode of the raw value differs for %s" % tag)
    a = trim.decode("utf-8", "surrogateescape")
    if not m.old_possible(snip, a):
        bad.append("old_possible refuses an old the engine writes: %s" % tag)
    elif a and snip and m.old_possible(snip + b"x", a):
        bad.append("old_possible accepts an old with a stray byte: %s" % tag)
    if a and snip.strip(b" \t") and not snip.startswith(b" ") and m.old_possible(b"Z" + snip, a):
        bad.append("old_possible accepts an old with a foreign first byte: %s" % tag)
# hand-written refusals the Go corpus cannot express (the engine never emits them)
if m.go_unquote_at('"\\x+1"') is not None:
    bad.append("go_unquote_at accepts a malformed hex escape")
if m.old_possible(b" x", " x"):
    bad.append("old_possible accepts an untrimmed audit value")
print("oracle records: %d" % n)
for b in bad[:12]:
    print("ORACLE-DIFF " + b)
sys.exit(1 if bad else 0)
PY
extract_cmp() { # extract_cmp <gate> <out.py> : the comparator heredoc of a gate copy
    awk '/^cat > "\$WORK\/cmp.py" <<.PY.$/{f=1;next} f&&/^PY$/{exit} f' "$1" > "$2"
}
oracle_unit() { # oracle_unit <gate> : 0 when the comparator agrees with the Go oracle on the whole corpus
    extract_cmp "$1" "$TMP/gorc/cmp_$$.py" && [ -s "$TMP/gorc/cmp_$$.py" ] || return 2
    python3 -I "$TMP/gorc/unit.py" "$TMP/gorc/cmp_$$.py" "$TMP/gorc/oracle.out" > "$TMP/gorc/unit_$$.log" 2>&1
    local rc=$?; rm -f -- "${TMP:?}/gorc/cmp_$$.py"; return "$rc"
}
if [ "$GO_OK" -eq 1 ]; then
    if oracle_unit "$GATE"; then ok "Go oracle: $(head -1 "$TMP/gorc/unit_$$.log"); TrimSpace, snippet, %q decoding and old_possible agree with Go"
    else bad "Go oracle: the comparator disagrees with Go: $(head -c 600 "$TMP/gorc/unit_$$.log")"; fi
fi
# closable_at() unit table: every ordered sequence (length 0..3) of item rows x both base states, against a model of what
# each ENGINE writer does to the item's status. The model is NOT derived from the gate (review gm_s2 R3: a table copied
# from the gate had pinned the wrong rule for `update` and `block`); each row below is a fact about a real writer, and
# scripts/workable-items/cmd/workable-items/history_effects_test.go drives those writers and checks the shared table
# (history_effects.json, which the gate reads) against the terminality the engine really ends with. Needs no go.
cat > "$TMP/closable_unit.py" <<'PY'
import importlib.util, itertools, json, os, sys
spec = importlib.util.spec_from_file_location("cmpmod", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
m.EFFECTS_PATH = sys.argv[2]   # the table under test, passed explicitly (never read from the environment)
T = "Fixed (\u2192 Fixed.md)"
TI, TC, TO = "Implemented (\u2192 Fixed.md)", "Completed (\u2192 Fixed.md)", "Obsolete (\u2192 Fixed.md)"
GOWS = " \t\n\v\f\r\x85\xa0\u1680" + "".join(chr(c) for c in range(0x2000, 0x200B)) + "\u2028\u2029\u202f\u205f\u3000"
# Decision-point table, one line per engine writer that writes an item_history row:
#   add: Opened (none)   close/obsolete: closure event (terminal)   reopen: Reopened (non-terminal)
#   move, update (status changed), subtask-status: `status: A -> B [| why: ..]` sets B
#   update (status unchanged): empty reason, or the states reason `reproduction X -> Y[; investigation X -> Y]`: none
#   block: `operator-blocked` sets Operator-blocked (non-terminal)   endBlockInTx: `operator-block-ended`: none
#   states import / restore-created-at / correct-history-evidence: none      free text (an older `move`): UNDECIDABLE
EV = [("Opened", ""), ("Fixed", ""), ("Implemented", ""), ("Completed", "x"), ("Obsolete", "r"), ("Reopened", "x"),
      ("Updated", None), ("Updated", ""),
      ("Updated", "status: Queued -> " + T), ("Updated", "status: " + T + " -> Queued"),
      ("Updated", "status: Queued -> " + T + " | why: done again"), ("Updated", "status: " + T + " -> In progress | why: a -> b | why: c"),
      ("Updated", "status: " + T + " -> In progress | why: " + T),
      ("Updated", "status: Queued -> In progress | why: x -> " + T),
      ("Updated", "status: Queued -> " + TI), ("Updated", "status: Queued -> " + TC), ("Updated", "status: Queued -> " + TO),
      ("Updated", "status: Queued -> " + T + "\u3000"), ("Updated", "status: Queued -> " + T + " | why: line1\nline2"),
      ("Updated", "status: Operator-blocked -> In progress | why: reproduction UNSET -> reproduced-live"),
      ("Updated", "operator-blocked"), ("Updated", "operator-block-ended"),
      ("Updated", "reproduction UNSET -> reproduced-live"), ("Updated", "investigation UNSET -> not-started"),
      ("Updated", "reproduction UNSET -> reproduced-live; investigation UNSET -> not-started"),
      ("Updated", 'created-at-restored old="a" new="b" location=Fixed representation=section evidence-sha256=x attested-by=u:v reason=r'),
      ("Updated", "states import f.tsv: reproduction UNSET -> reproduced-live"),
      ("Updated", 'evidence-corrected history_id=2 event=Fixed old="a"'),
      ("Updated", "resume work"), ("Updated", "investigation continues"), ("Updated", "reproduction foo"),
      ("Updated", "operator-blocked-forever"), ("Updated", "operator-block-ended!"), ("Updated", "created-at-restored"),
      ("Updated", "states import"), ("Updated", "evidence-corrected history_id=x"), ("Updated", 7),
      ("Updated", 'evidence-corrected history_id=2 event=Fixed extra old="a"'),
      # review gm_s5 PFX-EMPTY: the edges of the two classes of the audit-row grammar ([0-9]+ and [^ ]+): an EMPTY id and an EMPTY event
      # (a free-text row of an older `move` can have this shape) are undecidable; a two-digit id is a valid audit row
      ("Updated", 'evidence-corrected history_id= event=Fixed old="zz"'), ("Updated", 'evidence-corrected history_id=2 event= old="zz"'),
      ("Updated", 'evidence-corrected history_id=2x event=Fixed old="a"'), ("Updated", 'evidence-corrected history_id=12 event=Fixed old="a"')]
UNK = {"resume work", "investigation continues", "reproduction foo", "operator-blocked-forever", "operator-block-ended!",
       "created-at-restored", "states import", "evidence-corrected history_id=x", 7,
       'evidence-corrected history_id=2 event=Fixed extra old="a"',
       'evidence-corrected history_id= event=Fixed old="zz"', 'evidence-corrected history_id=2 event= old="zz"',
       'evidence-corrected history_id=2x event=Fixed old="a"'}
STATE = ("reproduction ", "investigation ")
def kind(ev, reason):
    """('closure' | 'reopen' | ('set', terminal) | 'none' | 'unknown')"""
    if ev in ("Fixed", "Implemented", "Completed", "Obsolete"):
        return "closure"
    if ev == "Reopened":
        return "reopen"
    if ev != "Updated":
        return "none"
    if reason is None or reason == "":
        return "none"
    if reason in UNK:
        return "unknown"
    if reason.startswith("status: "):
        tail = reason.split(" -> ", 1)[1].split(" | why: ", 1)[0].strip(GOWS)
        return ("set", tail in (T, TI, TC, TO))
    if reason == "operator-blocked":
        return ("set", False)
    return "none"
def model(base, seq):
    for ev, reason in reversed(seq):
        k = kind(ev, reason)
        if k == "unknown":
            return "UNDECIDABLE"
        if k == "closure":
            return True
        if k == "reopen":
            return False
        if isinstance(k, tuple):
            return k[1]
    return base
def got(base, seq):
    try:
        return m.closable_at(base, list(seq))
    except ValueError:
        return "UNDECIDABLE"
# completeness: every writer grammar of the shared table has a representative row in EV (a new writer must be modelled)
tbl = json.load(open(sys.argv[2], encoding="utf-8"))
import re
# the {correction_audit_prefix} token is expanded here by an independent derivation (not the gate's own helper): the text
# before %d, the digits, the text between, the event word, the tail
_pf = tbl["correction_audit_prefix"]
_pre, _rest = _pf.split("%d", 1)
_mid, _tail = _rest.split("%s", 1)
PFX_RX = re.escape(_pre) + "[0-9]+" + re.escape(_mid) + "[^ ]+" + re.escape(_tail)
for r in tbl["updated_rows"]:
    if not any(isinstance(rs, str) and re.fullmatch(r["pattern"].replace("{correction_audit_prefix}", PFX_RX), rs, re.S) for ev, rs in EV):
        print("MODEL-INCOMPLETE: no EV row for the writer %r" % r["writer"]); sys.exit(1)
bad = n = 0
for base in (True, False):
    for k in range(4):
        for seq in itertools.product(EV, repeat=k):
            n += 1
            if got(base, seq) != model(base, seq):
                bad += 1
                if bad < 6: print("CLOSABLE-DIFF base=%s seq=%s got=%s" % (base, seq, got(base, seq)))
print("closable_at table: %d sequences, %d differ" % (n, bad))
sys.exit(1 if bad else 0)
PY
closable_unit() { # closable_unit <gate> [table] : 0 when closable_at() agrees with the model on the whole table
    extract_cmp "$1" "$TMP/closable_$$.py" && [ -s "$TMP/closable_$$.py" ] || return 2
    python3 -I "$TMP/closable_unit.py" "$TMP/closable_$$.py" "${2:-$EFFECTS_TBL}" > "$TMP/closable_$$.log" 2>&1
    local rc=$?; rm -f -- "${TMP:?}/closable_$$.py"; return "$rc"
}
if closable_unit "$GATE"; then ok "CT $(head -1 "$TMP/closable_$$.log")"; else bad "CT closable_at disagrees with the model: $(head -c 500 "$TMP/closable_$$.log")"; fi
ct_mutant() { # ct_mutant <name> <old> <new> : the closable_at table must FAIL on a one-place copy of the gate
    local g
    g="$(mutant "$1" 0 "$2" "$3")" || exit 2
    if closable_unit "$g"; then bad "$1 NOT killed by the closable_at table"; else ok "$1 killed by the closable_at table"; fi
}
ct_json_mutant() { # ct_json_mutant <name> <python statements changing the table dict d> : same, for a copy of the shared table
    local f="$TMP/jmut_$1.json"
    python3 -I - "$EFFECTS_TBL" "$f" "$2" <<'PY' || envfail "json mutant $1 did not apply"
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
before = json.dumps(d, sort_keys=True)
exec(sys.argv[3])
if json.dumps(d, sort_keys=True) == before:
    sys.exit(3)
json.dump(d, open(sys.argv[2], "w", encoding="utf-8"))
PY
    if closable_unit "$GATE" "$f"; then bad "$1 NOT killed by the closable_at table"; else ok "$1 killed by the closable_at table"; fi
}
ct_mutant CT1 '        elif ev in reopen:
            terminal, unknown = False, None' '        elif False:
            terminal, unknown = False, None'
ct_mutant CT2 '        if ev in closure:
            terminal, unknown = True, None' '        if False:
            terminal, unknown = True, None'
ct_mutant CT3 'terminal, unknown = go_trim(m.group(2)) in terminal_set, None' 'terminal, unknown = True, None'
ct_mutant CT4 '    terminal = bool(base_terminal)' '    terminal = True'
ct_mutant CT5 '    for ev, reason in earlier:' '    for ev, reason in reversed(earlier):'
ct_mutant CT6 'm = pat.fullmatch(reason)' 'm = None'
ct_mutant CT7 '        elif ev in reopen:' '        elif ev in reopen or ev == "Opened":'
ct_mutant CT8 '        if ev in closure:' '        if ev in ("Fixed",):'
ct_mutant CT9 '    if unknown:
        raise Undecidable(' '    if False:
        raise Undecidable('
ct_mutant CT11 '            else:
                unknown = unknown or ("an Updated row with the reason' '            else:
                pass; _x = ("an Updated row with the reason'
ct_mutant CT12 '            terminal, unknown = True, None
        elif ev in reopen:' '            terminal = True
        elif ev in reopen:'
ct_mutant CT13 '                unknown = unknown or "an Updated row has a non-text reason"' '                pass'
ct_mutant RC12 'go_trim(m.group(2)) in terminal_set' 'm.group(2) in terminal_set'
ct_mutant RC16 'rows = [(re.compile(r["pattern"].replace(PREFIX_TOKEN, prefix_rx), re.S), r["effect"])' 'rows = [(re.compile(r["pattern"].replace(PREFIX_TOKEN, prefix_rx)), r["effect"])'
ct_mutant RC17 'r["pattern"].replace(PREFIX_TOKEN, prefix_rx)' 'r["pattern"]'
# review gm_s5 PFX-EMPTY class: an empty id
ct_mutant P1 '"[0-9]+" + re.escape(prefix[i + 2:j])' '"[0-9]*" + re.escape(prefix[i + 2:j])'
# review gm_s5 PFX-EMPTY class: empty event
ct_mutant P2 '+ "[^ ]+" + re.escape(prefix[j + 2:])' '+ "[^ ]*" + re.escape(prefix[j + 2:])'
# review gm_s5 PFX-EMPTY class: a single-digit id only
ct_mutant P6 '"[0-9]+" + re.escape(prefix[i + 2:j])' '"[0-9]" + re.escape(prefix[i + 2:j])'
# review gm_s5 PFX-EMPTY class: a single-character event only
ct_mutant P7 '+ "[^ ]+" + re.escape(prefix[j + 2:])' '+ "[^ ]" + re.escape(prefix[j + 2:])'
# review gm_s5 PFX-EMPTY class: a non-digit id
ct_mutant P8 '"[0-9]+" + re.escape(prefix[i + 2:j])' '"[0-9a-z]+" + re.escape(prefix[i + 2:j])'
ct_mutant RC18 '+ "[^ ]+" + re.escape(prefix[j + 2:])' '+ ".+" + re.escape(prefix[j + 2:])'
ct_mutant RC20 'm = pat.fullmatch(reason)' 'm = pat.search(reason)'
ct_mutant RC21 '                elif eff == "set-nonterminal":' '                elif False:'
ct_mutant RC19 '                break
            else:' '                pass
            else:'
ct_json_mutant RC2 'd["updated_rows"] = [r for r in d["updated_rows"] if r["pattern"] != "operator-block-ended"]'
ct_json_mutant RC4 'for r in d["updated_rows"]:
    r["pattern"] = r["pattern"].replace("|investigation [A-Za-z_-]+ -> [A-Za-z_-]+", "")'
ct_json_mutant RC6 'd["updated_rows"] = [r for r in d["updated_rows"] if not r["pattern"].startswith("created-at-restored")]'
ct_json_mutant RC7 'd["updated_rows"] = [r for r in d["updated_rows"] if not r["pattern"].startswith("states import")]'
ct_json_mutant RC14 'for r in d["updated_rows"]:
    r["pattern"] = r["pattern"].replace("status: ([^>]*) -> ", "status: (.*) -> ")'
ct_json_mutant RC15 'for r in d["updated_rows"]:
    r["pattern"] = r["pattern"].replace("(.*?)(?: \\| why: .*)?", "(.*?)")'
ct_json_mutant RB1 'for r in d["updated_rows"]:
    r["effect"] = "none" if r["effect"] == "set-nonterminal" else r["effect"]'
ct_json_mutant RB2 'for r in d["updated_rows"]:
    r["effect"] = "status-b" if r["effect"] == "set-nonterminal" else r["effect"]'
ct_json_mutant JC1 'd["closure_events"] = [e for e in d["closure_events"] if e != "Obsolete"]'
ct_json_mutant JC2 'd["closure_events"] = [e for e in d["closure_events"] if e != "Implemented"]'
ct_json_mutant JC3 'd["reopen_events"] = []'
ct_json_mutant JT1 'd["terminal_statuses"] = d["terminal_statuses"][1:]'
ct_json_mutant JT2 'd["terminal_statuses"] = d["terminal_statuses"][:-1]'
ct_json_mutant JU1 'd["updated_rows"] = [r for r in d["updated_rows"] if r["effect"] != "status-b"]'
ct_json_mutant JE1 'd["empty_updated_reason"] = "unknown"'
ct_json_mutant JP1 'for r in d["updated_rows"]:
    if r["pattern"] == "operator-blocked":
        r["pattern"] = "operator-block.*"'
ct_json_mutant JP2 'for r in d["updated_rows"]:
    if r["pattern"] == "operator-block-ended":
        r["pattern"] = "operator-block-ended.*"'
ct_json_mutant JP3 'for r in d["updated_rows"]:
    if r["pattern"].startswith("{correction_audit_prefix}"):
        r["pattern"] = "evidence-corrected.*"'
ct_json_mutant JP3b 'for r in d["updated_rows"]:
    if r["pattern"].startswith("{correction_audit_prefix}"):
        r["pattern"] = "{correction_audit_prefix}"'
ct_json_mutant JP4 'for r in d["updated_rows"]:
    if r["pattern"].startswith("states import"):
        r["pattern"] = "states import.*"'
ct_json_mutant JP5 'for r in d["updated_rows"]:
    if r["pattern"].startswith("created-at-restored"):
        r["pattern"] = "created-at-restored.*"'

unit_mutant() { # unit_mutant <name> <old> <new> : the Go oracle section must FAIL on a one-place copy
    local g
    [ "$GO_OK" -eq 1 ] || { echo "SKIPPED: $1 (no go)"; return; }
    g="$(mutant "$1" 0 "$2" "$3")" || exit 2
    if oracle_unit "$g"; then bad "$1 NOT killed by the Go oracle"; else ok "$1 killed by the Go oracle"; fi
}

# A recorded equivalent: the one-place copy must STILL agree with Go (so a change that makes it observable is seen).
# UOC1/2/9: the 80-byte cut that follows erases any change at byte 119 or later. UOP2: "\n" and "\r" cut alike.
# UOP3: the "\n" filler reaches every output the 130-space filler reaches for a non-empty audit value.
unit_equiv() { # unit_equiv <name> <old> <new>
    local g
    [ "$GO_OK" -eq 1 ] || { echo "SKIPPED: $1 (no go)"; return; }
    g="$(mutant "$1" 0 "$2" "$3")" || exit 2
    if oracle_unit "$g"; then ok "$1 equivalent as recorded"; else bad "$1 was recorded equivalent but the oracle differs"; fi
}

# Go-oracle mutants: the whitespace set, the snippet cuts, every escape of the %q decoder
unit_mutant UOP9 'if len(tail) == k and tail[0] >= 0xC0:' 'if False:'
unit_mutant UOS1 '[9, 10, 11, 12, 13, 32, 0x85, 0xA0, 0x1680]' '[9, 10, 11, 12, 13, 32, 0xA0, 0x1680]'
unit_mutant UOS2 '[9, 10, 11, 12, 13, 32, 0x85, 0xA0, 0x1680]' '[9, 10, 11, 12, 13, 32, 0x85, 0x1680]'
unit_mutant UOS3 '[9, 10, 11, 12, 13, 32, 0x85, 0xA0, 0x1680]' '[9, 10, 11, 12, 13, 32, 0x85, 0xA0]'
unit_mutant UOS4 'list(range(0x2000, 0x200B))' 'list(range(0x2000, 0x200A))'
unit_mutant UOS5 '[0x2028, 0x2029, 0x202F, 0x205F, 0x3000]' '[0x2029, 0x202F, 0x205F, 0x3000]'
unit_mutant UOS6 '[0x2028, 0x2029, 0x202F, 0x205F, 0x3000]' '[0x2028, 0x2029, 0x205F, 0x3000]'
unit_mutant UOS7 '[0x2028, 0x2029, 0x202F, 0x205F, 0x3000]' '[0x2028, 0x2029, 0x202F, 0x3000]'
unit_mutant UOS8 '[0x2028, 0x2029, 0x202F, 0x205F, 0x3000]' '[0x2028, 0x2029, 0x202F, 0x205F]'
unit_mutant UOS9 '[9, 10, 11, 12, 13, 32, 0x85, 0xA0, 0x1680]' '[9, 10, 11, 12, 13, 32, 0x85, 0xA0, 0x1680, 0x1C, 0x1D, 0x1E, 0x1F]'
unit_mutant UOS10 '[9, 10, 11, 12, 13, 32, 0x85, 0xA0, 0x1680]' '[9, 10, 11, 12, 13, 0x85, 0xA0, 0x1680]'
unit_mutant UOS11 '[9, 10, 11, 12, 13, 32, 0x85, 0xA0, 0x1680]' '[9, 10, 12, 13, 32, 0x85, 0xA0, 0x1680]'
unit_equiv UOC1 'if len(b) > 120:' 'if len(b) >= 120:'
unit_equiv UOC2 'b = b[:120] + " …".encode("utf-8")' 'b = b[:119] + " …".encode("utf-8")'
unit_mutant UOC3 'if len(b) > 80:' 'if len(b) >= 80:'
unit_mutant UOC4 'b = b[:80] + "…".encode("utf-8")' 'b = b[:79] + "…".encode("utf-8")'
unit_mutant UOC5 'b = b[:min(cut)] + " …".encode("utf-8")' 'b = b[:max(cut)] + " …".encode("utf-8")'
unit_mutant UOC6 'cut = [k for k in (b.find(b"\r"), b.find(b"\n")) if k >= 0]' 'cut = [k for k in (b.find(b"\n"),) if k >= 0]'
unit_mutant UOC7 'cut = [k for k in (b.find(b"\r"), b.find(b"\n")) if k >= 0]' 'cut = [k for k in (b.find(b"\r"),) if k >= 0]'
unit_mutant UOC8 'b = b[:min(cut)] + " …".encode("utf-8")' 'b = b[:min(cut)] + "…".encode("utf-8")'
unit_equiv UOC9 'b = b[:120] + " …".encode("utf-8")' 'b = b[:120] + "…".encode("utf-8")'
unit_mutant UOE1 '"a": 7,' '"a": 6,'
unit_mutant UOE2 '"b": 8,' '"b": 9,'
unit_mutant UOE3 '"f": 12,' '"f": 11,'
unit_mutant UOE4 '"n": 10,' '"n": 11,'
unit_mutant UOE5 '"r": 13,' '"r": 12,'
unit_mutant UOE6 '"t": 9,' '"t": 32,'
unit_mutant UOE7 '"v": 11,' '"v": 12,'
unit_mutant UOE8 '"\\": 92,' '"\\": 93,'
unit_mutant UOE9 "'\"': 34}" "'\"': 35}"
unit_mutant UOE10 '{"x": 2, "u": 4, "U": 8}' '{"x": 1, "u": 4, "U": 8}'
unit_mutant UOE11 '{"x": 2, "u": 4, "U": 8}' '{"x": 2, "u": 3, "U": 8}'
unit_mutant UOE12 '{"x": 2, "u": 4, "U": 8}' '{"x": 2, "u": 4, "U": 4}'
unit_mutant UOE13 '            if e == "x":
                out.append(v)' '            if False:
                out.append(v)'
unit_mutant UOE14 'if len(h) != n or not re.fullmatch(r"[0-9a-fA-F]+", h):' 'if len(h) != n:'
unit_mutant UOP1 'if go_trim(a) != a:' 'if False:'
unit_equiv UOP2 '    fillers = ("", "\n", "\r", " " * 130)' '    fillers = ("", "\r", " " * 130)'
unit_equiv UOP3 '    fillers = ("", "\n", "\r", " " * 130)' '    fillers = ("", "\n", "\r")'
unit_mutant UOP4 '    fillers = ("", "\n", "\r", " " * 130)' '    fillers = ("",)'
unit_mutant UOP5 '            rest = bs[len(w1) + len(a):] if bs.startswith(w1 + a) else ""' '            rest = ""'
unit_mutant UOP6 '    for p in _ws_prefixes(bs):
        for f1 in fillers:' '    for p in [""]:
        for f1 in fillers:'
unit_mutant UOP7 '                    if snippet(w1 + a + q + f2) == b:' '                    if True:'
unit_mutant UOP8 '                    if snippet(w1 + a + q + f2) == b:' '                    if snippet(w1 + a + q + f2).startswith(b[:3]):'

echo "SUMMARY pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
echo "MUTATION PAIR VALID"
exit 0
