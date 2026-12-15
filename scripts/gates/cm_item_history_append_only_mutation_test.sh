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
#   GM12  first-parent fallback removed                -> H14
#   GM13  absent database reported as PASS             -> H11
#   GM14  --base ignored                               -> H15 H18
#   GM15  database removed at HEAD is only a note      -> H22
#   GM16  working-tree database removal not failed     -> H20
#   GM17  comparator error mapped to PASS              -> H23
#   GM18  SQLite-header check on the base blob removed -> EQUIVALENT,
#         recorded: the comparator's own "file is not a database" error makes
#         H13 BLIND anyway (asserted: no case changes under GM18).
#   GM19  base not consulted before the SKIP decision
#         (the defect the first run of this test found) -> H22
#   GM20  trunk tip not consulted when there is no
#         merge-base (SKIP instead of BLIND)            -> H25
#   GM21  SKIP never taken when there is no merge-base
#         (BLIND on a project with no database)         -> H24
#   GM22  missing merge-base not reported (BLIND)       -> H25 H26
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_item_history_append_only_mutation_test.sh
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   The gate next to this script, and the real tracked docs/workable_items.db
#   of the repository two levels up (read with `git cat-file`, for H17/H17b;
#   when it is not there, H17/H17b are reported SKIPPED by name, never passed).
#   No environment variable affects the result.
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

TMP="$(mktemp -d "${TMPDIR:-/tmp}/cm_item_history_mut.XXXXXX")" || exit 2
trap 'rm -rf -- "${TMP:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }
envfail() { echo "BLIND: $1" >&2; exit 2; }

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
    return sqlite3.connect(p)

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
newrepo() { # newrepo <dir> [wal] : main holds the base database
    mkdir -p "$1/docs" || envfail "mkdir $1"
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
        git -C "$REPO" cat-file blob "HEAD:./$DB" > "$F/$c/$DB" || envfail "cannot read the real database"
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

# ── cases: id expected-rc dir [extra args] ─────────────────────────────────
CASES=(
    "H1 0 H1" "H2 1 H2" "H3 1 H3" "H4 1 H4" "H5 0 H5" "H6 1 H6" "H7 1 H7" "H8 0 H8"
    "H9 1 H9" "H10 1 H10" "H11 3 H11" "H12 2 H12" "H13 2 H13" "H14 1 H14"
    "H15 1 H15 --base $H15_BASE" "H16 0 H16" "H18 2 H1 --base nosuchrev"
    "H20 1 H20" "H21 1 H21" "H22 1 H22" "H23 2 H23" "H24 3 H24" "H25 2 H25" "H26 2 H26"
)
[ "$REAL_OK" -eq 1 ] && CASES+=("H17 1 H17" "H17b 0 H17b")

declare -A RC
run_all() { # run_all <gate> <tag> : fill RC[<tag>:<case>]
    local gate="$1" tag="$2" spec id want dir rest
    for spec in "${CASES[@]}"; do
        read -r id want dir rest <<< "$spec"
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

# ── 2. mutants ─────────────────────────────────────────────────────────────
# mutant <name> <needle-off 0|1> <old> <new> : write a one-place copy, refuse unless <old> occurs exactly once
mutant() {
    local name="$1" noff="$2" dir="$TMP/mut/$1"
    mkdir -p "$dir" || envfail "mkdir $dir"
    MUT_OLD="$3" MUT_NEW="$4" MUT_NOFF="$noff" python3 -I - "$GATE" "$dir/gate.sh" <<'PY' || envfail "mutant $name: the replacement text does not occur exactly once"
import os, sys
s = open(sys.argv[1]).read()
for old, new in ((os.environ["MUT_OLD"], os.environ["MUT_NEW"]),
                 (("needle_rc=$?", "needle_rc=0") if os.environ["MUT_NOFF"] == "1" else ("", ""))):
    if not old:
        continue
    if s.count(old) != 1:
        sys.exit(3)
    s = s.replace(old, new, 1)
open(sys.argv[2], "w").write(s)
PY
    echo "$dir/gate.sh"
}

# changed_ids <tag> : print every case id whose exit code differs from the real gate's
changed_ids() {
    local spec id want dir rest
    for spec in "${CASES[@]}"; do
        read -r id want dir rest <<< "$spec"
        [ "${RC[$1:$id]}" = "${RC[real:$id]}" ] || printf '%s(%s->%s) ' "$id" "${RC[real:$id]}" "${RC[$1:$id]}"
    done
}

check_mutant() { # check_mutant <name> <needle-off> <old> <new> <killer cases...>|EQUIVALENT
    local name="$1" noff="$2" old="$3" new="$4" g diffs k hit w
    shift 4
    g="$(mutant "$name" "$noff" "$old" "$new")" || exit 2
    run_all "$g" "$name"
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
check_mutant GM5N 1 '(reason == prefix or reason.startswith(prefix + " reason="))' 'reason.startswith("evidence-corrected history_id=%d " % rid)' H6
check_mutant GM6N 1 'if g(trow_r, "event_type") not in CLOSURE:' 'if False:' H7
check_mutant GM7N 1 'if diffs == ["evidence_path"] and sanctioned(rid, pr, tr):' 'if False:' H5
check_mutant GM8N 1 'common = [c for c in pc if c in ti]' 'common = [c for c in tc]' H16
check_mutant GM9 0 'if [ "$WORKTREE" -eq 1 ] && [ "$HEAD_HAS" -eq 1 ]; then' 'if false; then' H3 H20 H21
check_mutant GM10 0 'if [ ! -e "${WT_DB}-wal" ] && cmp -s' 'if cmp -s' H21
check_mutant GM11 0 'if [ "$MB" != "$HEAD_SHA" ]; then' 'if false; then' H2
check_mutant GM12 0 'if [ -z "$BASE_SHA" ] && P1=' 'if false && P1=' H14
check_mutant GM13 0 'skip "no ${DB_REL} at HEAD or in the working tree' 'echo PASS; exit 0; skip "no ${DB_REL} at HEAD or in the working tree' H11
check_mutant GM14 0 'if [ -n "$BASE_REV" ]; then' 'if false; then' H15 H18
check_mutant GM15 0 'fail "C2 base ${BASE_SHA:0:12} -> HEAD: ${DB_REL} is tracked' 'note "C2 base ${BASE_SHA:0:12} -> HEAD: ${DB_REL} is tracked' H22
check_mutant GM16 0 'fail "C2 HEAD -> working tree: ${DB_REL} is tracked at HEAD and missing' 'note "C2 HEAD -> working tree: ${DB_REL} is tracked at HEAD and missing' H20
check_mutant GM17 0 'blind "the comparator could not read the databases for $3"' 'pass "comparator error ignored for $3"' H23
check_mutant GM18 0 '|| blind "${DB_REL} at $1 is not an SQLite database' '|| true "${DB_REL} at $1 is not an SQLite database' EQUIVALENT
check_mutant GM19 0 '[ ! -e "$WT_DB" ] && [ "$BASE_HAS" -eq 0 ]; then' '[ ! -e "$WT_DB" ]; then' H22
check_mutant GM20 0 'if [ -z "$BASE_ERR" ] || ! has_blob "$TRUNK_SHA"; then' 'if true; then' H25
check_mutant GM21 0 'if [ -z "$BASE_ERR" ] || ! has_blob "$TRUNK_SHA"; then' 'if false; then' H24
check_mutant GM22 0 '[ -z "$BASE_ERR" ] || blind "$BASE_ERR"' 'true' H25 H26

echo "SUMMARY pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
echo "MUTATION PAIR VALID"
exit 0
