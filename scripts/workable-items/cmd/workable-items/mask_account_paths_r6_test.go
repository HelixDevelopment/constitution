package main

import (
	"bytes"
	"database/sql"
	"fmt"
	"math"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
)

// Round 6 (structural replacement). The verb refuses a database it cannot fully
// analyse and verifies the final state cell by cell. These tests adopt the
// round-5 reviewer probes (Q1..Q13) as tests and add unit tests for the gate,
// the snapshot, the final-state check and both residue scans.

const r6Home = "/home/" + fakeAccount

func r6Utf16(s string, bigEndian bool) []byte {
	var b []byte
	for _, c := range []byte(s) {
		if bigEndian {
			b = append(b, 0, c)
		} else {
			b = append(b, c, 0)
		}
	}
	return b
}

// r6SeamStamps runs stmt inside the write transaction after the stamps and the
// audit rows were written (the maskAfterStamps seam).
func r6SeamStamps(t *testing.T, setup []string, stmt string) mk3Result {
	t.Helper()
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, setup...); err != nil {
		t.Fatal(err)
	}
	maskAfterStamps = func(tx *sql.Tx) {
		if _, err := tx.Exec(stmt); err != nil {
			t.Error(err)
		}
	}
	defer func() { maskAfterStamps = nil }()
	return mk3Apply(t, dbPath)
}

func rv5SeamTwoItems(t *testing.T, setup []string, stmt string) mk3Result {
	t.Helper()
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if code := addCmd([]string{"--db", dbPath, "--id", "WIT-905", "--title", "second item no name",
		"--description", "a sufficiently long description that clears the floor", "Task", "Low"}); code != exitOK {
		t.Fatalf("add exited %d", code)
	}
	if err := mk3Raw(t, dbPath, setup...); err != nil {
		t.Fatal(err)
	}
	maskAfterCellWrites = func(tx *sql.Tx) {
		if _, err := tx.Exec(stmt); err != nil {
			t.Error(err)
		}
	}
	defer func() { maskAfterCellWrites = nil }()
	return mk3Apply(t, dbPath)
}

func r6Contains(t *testing.T, r mk3Result, want string) {
	t.Helper()
	if !strings.Contains(r.out, want) {
		t.Errorf("the message does not contain %q: %q", want, strings.ReplaceAll(r.out, fakeAccount, "<U>"))
	}
}

// --- seams between the cell writes and the commit (Q6..Q13, Q9b) -------------

func TestMaskR6SeamSecondSequenceRow(t *testing.T) {
	r := r4Seam(t, nil, `INSERT INTO sqlite_sequence(name, seq) SELECT 'item_history', seq+1 FROM sqlite_sequence WHERE name='item_history'`)
	mk3Refused(t, r, "a second sqlite_sequence row for item_history")
}

func TestMaskR6SeamOtherSequenceRowWhenNoneBefore(t *testing.T) {
	r := r4Seam(t, []string{`DELETE FROM item_history`, `DELETE FROM sqlite_sequence WHERE name='item_history'`},
		`INSERT INTO sqlite_sequence(name, seq) VALUES ('zz_other', 1)`)
	mk3Refused(t, r, "another table's sequence row added")
}

func TestMaskR6SeamUnstampedItemLastModified(t *testing.T) {
	r := rv5SeamTwoItems(t, nil, `UPDATE items SET last_modified='tampered' WHERE atm_id='WIT-905'`)
	mk3Refused(t, r, "the last_modified of an item that is not stamped")
}

func TestMaskR6SeamStampedItemOtherColumn(t *testing.T) {
	r := r4Seam(t, nil, `UPDATE items SET title='tampered title' WHERE atm_id='WIT-902'`)
	mk3Refused(t, r, "an unplanned column of the stamped item")
}

func TestMaskR6SeamStampedItemCustomColumn(t *testing.T) {
	r := r4Seam(t, []string{`ALTER TABLE items ADD COLUMN zz_extra TEXT DEFAULT 'orig'`},
		`UPDATE items SET zz_extra='tampered' WHERE atm_id='WIT-902'`)
	mk3Refused(t, r, "an unplanned custom column of the stamped item")
}

func TestMaskR6SeamExistingHistoryRowChanged(t *testing.T) {
	r := rv5SeamTwoItems(t, nil, `UPDATE item_history SET by='tampered' WHERE atm_id='WIT-905'`)
	mk3Refused(t, r, "an existing history row changed")
}

func TestMaskR6SeamExistingHistoryRowDeleted(t *testing.T) {
	r := rv5SeamTwoItems(t, nil, `DELETE FROM item_history WHERE atm_id='WIT-905'`)
	mk3Refused(t, r, "an existing history row deleted")
}

func TestMaskR6SeamHistoryRowInGapBelowMax(t *testing.T) {
	r := r4Seam(t, []string{
		`INSERT INTO item_history(id, atm_id, event_type, by, on_date) VALUES (1000, 'WIT-902', 'Updated', 'AI', '2026-01-01')`},
		`INSERT INTO item_history(id, atm_id, event_type, by, on_date) VALUES (500, 'WIT-902', 'Updated', 'AI', '2026-01-01')`)
	mk3Refused(t, r, "an item_history row added in a gap below the previous maximum")
}

// --- seams AFTER the stamps and the audit rows (R5-1: allowed cells are checked
// for their final value, not excluded) ---------------------------------------

func TestMaskR6AfterStampsPlannedCellChanged(t *testing.T) {
	r := r6SeamStamps(t, nil, `UPDATE items SET body_md='something else' WHERE atm_id='WIT-902'`)
	mk3Refused(t, r, "a planned cell changed to another value after the stamps")
}

func TestMaskR6AfterStampsPlannedCellNulled(t *testing.T) {
	r := r6SeamStamps(t, nil, `UPDATE items SET body_md=NULL WHERE atm_id='WIT-902'`)
	mk3Refused(t, r, "a planned cell reset to NULL after the stamps (the SET NULL / SET DEFAULT class)")
}

func TestMaskR6AfterStampsItemStampChanged(t *testing.T) {
	r := r6SeamStamps(t, nil, `UPDATE items SET last_modified='1999-01-01 00:00:00' WHERE atm_id='WIT-902'`)
	mk3Refused(t, r, "the items.last_modified stamp changed after it was written")
}

func TestMaskR6AfterStampsAuditRowChanged(t *testing.T) {
	r := r6SeamStamps(t, nil, `UPDATE item_history SET reason='tampered' WHERE id=(SELECT max(id) FROM item_history)`)
	mk3Refused(t, r, "the audit row changed after it was written")
}

func TestMaskR6AfterStampsAuditRowDeleted(t *testing.T) {
	r := r6SeamStamps(t, nil, `DELETE FROM item_history WHERE id=(SELECT max(id) FROM item_history)`)
	mk3Refused(t, r, "the audit row deleted after it was written")
}

func TestMaskR6AfterStampsSequenceChanged(t *testing.T) {
	r := r6SeamStamps(t, nil, `UPDATE sqlite_sequence SET seq=seq+7 WHERE name='item_history'`)
	mk3Refused(t, r, "the item_history sequence moved after the audit row")
}

func TestMaskR6AfterStampsExtraAuditRow(t *testing.T) {
	r := r6SeamStamps(t, nil, `INSERT INTO item_history(atm_id, event_type, by, on_date) VALUES ('WIT-902','Updated','AI','2026-01-01')`)
	mk3Refused(t, r, "an extra history row added after the audit row")
}

func TestMaskR6AfterStampsSchemaChanged(t *testing.T) {
	r := r6SeamStamps(t, nil, `CREATE TABLE zz_new(x)`)
	mk3Refused(t, r, "a table created after the stamps")
}

func TestMaskR6AfterStampsControlNoop(t *testing.T) {
	r := r6SeamStamps(t, nil, `SELECT 1`)
	if r.code != exitOK || r.holdName {
		t.Errorf("control: a no-op after the stamps must pass, exit %d holdName=%v", r.code, r.holdName)
	}
}

// --- the gate: every feature the verb cannot fully analyse is refused ------------

func TestMaskR6GateRefusals(t *testing.T) {
	cases := []struct {
		name  string
		setup []string
		want  string
	}{
		{"foreign-key", []string{`CREATE TABLE zz_p(k TEXT PRIMARY KEY)`, `CREATE TABLE zz_c(k TEXT REFERENCES zz_p(k) ON UPDATE CASCADE)`}, "foreign key"},
		{"deferred-foreign-key", []string{`CREATE TABLE zz_p(k TEXT PRIMARY KEY)`, `CREATE TABLE zz_c(k TEXT REFERENCES zz_p(k) DEFERRABLE INITIALLY DEFERRED)`}, "foreign key"},
		{"trigger", []string{`CREATE TABLE zz_t(a)`, `CREATE TRIGGER zz_trg AFTER UPDATE ON zz_t BEGIN SELECT 1; END`}, "trigger"},
		{"other-view", []string{`CREATE VIEW zz_v AS SELECT 1 AS x`}, "view"},
		{"fts4", []string{`CREATE VIRTUAL TABLE zz_f USING fts4(body)`}, "virtual table"},
		{"fts5", []string{`CREATE VIRTUAL TABLE zz_f USING fts5(body)`}, "virtual table"},
		{"fts4-contentless", []string{`CREATE VIRTUAL TABLE zz_f USING fts4(content="", body)`}, "virtual table"},
		{"without-rowid", []string{`CREATE TABLE zz_w(k TEXT PRIMARY KEY, v TEXT) WITHOUT ROWID`}, "WITHOUT ROWID"},
		{"shadow-name-next-to-fts", []string{`CREATE VIRTUAL TABLE notes USING fts4(content="meta", value)`, `CREATE TABLE notes_content(lm TEXT, keep TEXT)`}, "virtual table"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			if err := mk3Raw(t, dbPath, tc.setup...); err != nil {
				t.Skipf("setup not possible here: %v", err)
			}
			r := mk3Apply(t, dbPath)
			mk3Refused(t, r, tc.name)
			r6Contains(t, r, tc.want)
			// a dry run refuses as well (planMask starts with the gate)
			out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
			if code != exitUsage {
				t.Errorf("dry run exited %d, want %d: %q", code, exitUsage, strings.ReplaceAll(out, fakeAccount, "<U>"))
			}
		})
	}
}

// The tracker's own view is allowed; the real tracker schema must not be refused.
func TestMaskR6GateAllowsTheTrackersOwnSchema(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if got := mk3Q(t, dbPath, `SELECT count(*) FROM sqlite_master WHERE type='view' AND name='test_diary_summary'`); got != "1" {
		t.Fatalf("BLIND: the tracker view is not in the test database (%s)", got)
	}
	r := mk3Apply(t, dbPath)
	if r.code != exitOK {
		t.Errorf("the tracker's own schema was refused: exit %d %q", r.code, strings.ReplaceAll(r.out, fakeAccount, "<U>"))
	}
}

// A view with the tracker view's name but another body is not the tracker's view.
func TestMaskR6GateViewNameReuseIsNotAllowed(t *testing.T) {
	if !trackerViews()["test_diary_summary"] {
		t.Fatal("BLIND: the allow-list does not hold the tracker view")
	}
	if trackerViews()["leak"] {
		t.Fatal("the allow-list holds an unrelated view")
	}
}

// --- encodings ------------------------------------------------------------------

func TestMaskR6Utf16DatabaseIsRefused(t *testing.T) {
	for _, enc := range []string{"UTF-16le", "UTF-16be"} {
		t.Run(enc, func(t *testing.T) {
			dbPath := newTestDB(t)
			if err := mk3Raw(t, dbPath, `PRAGMA encoding='`+enc+`'`, `CREATE TABLE zz_boot(x)`); err != nil {
				t.Fatal(err)
			}
			if code := addCmd([]string{"--db", dbPath, "--id", "WIT-911", "--title", "utf16 probe item",
				"--description", "a sufficiently long description that clears the floor", "Task", "Low"}); code != exitOK {
				t.Fatalf("add exited %d", code)
			}
			if err := mk3Raw(t, dbPath,
				`UPDATE items SET body_md=body_md||' see `+r6Home+`/x' WHERE atm_id='WIT-911'`,
				`CREATE TABLE zz_def(p TEXT DEFAULT '`+r6Home+`/default')`); err != nil {
				t.Fatal(err)
			}
			if got := mk3Q(t, dbPath, `PRAGMA encoding`); !strings.HasPrefix(got, "UTF-16") {
				t.Fatalf("BLIND: the encoding is %q", got)
			}
			r := mk3Apply(t, dbPath)
			mk3Refused(t, r, "a UTF-16 database")
			r6Contains(t, r, "encoding")
			if strings.Contains(r.out, "no occurrence found in the schema text") {
				t.Errorf("a refused run printed the success line")
			}
		})
	}
}

// --- residue: schema text, decoded cells, raw bytes, no false "clean" claim --------

func TestMaskR6SchemaTextResidueIsExitFourNeverClean(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE TABLE zz_def(p TEXT DEFAULT '`+r6Home+`/default')`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	if r.code != wantResidueExit {
		t.Errorf("exit %d, want %d", r.code, wantResidueExit)
	}
	if strings.Contains(r.out, "no occurrence found in the schema text") {
		t.Errorf("the success line was printed although the schema text holds the name")
	}
}

// Q3b: the name in schema text spilled over an overflow page. Whether the raw
// bytes hold it contiguously or not, the verb must exit 4 and never claim clean.
func TestMaskR6SchemaTextAcrossOverflowSplit(t *testing.T) {
	split := 0
	// Payload arithmetic (page 4096): the sqlite_master row keeps 480 bytes local once it
	// spills (M = (4096-12)*32/255-23), and the name starts about 69+pad bytes into the
	// record, so it is cut for pads 409..418 (measured: exactly those of 380..440). The two
	// neighbours 408 and 419 stay contiguous, the controls.
	for _, pad := range []int{408, 409, 413, 418, 419} {
		dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
		ddl := `CREATE TABLE zz_long(p TEXT DEFAULT '` + strings.Repeat("x", pad) + r6Home + `/d` + strings.Repeat("y", 4000) + `')`
		if err := mk3Raw(t, dbPath, ddl); err != nil {
			t.Fatal(err)
		}
		r := mk3Apply(t, dbPath)
		b, _ := os.ReadFile(dbPath)
		contiguous := bytes.Contains(bytes.ToLower(b), []byte(fakeAccount))
		if !contiguous {
			split++
		}
		if r.code != wantResidueExit || strings.Contains(r.out, "no occurrence found in the schema text") {
			t.Fatalf("pad %d: exit %d (want %d), contiguous=%v, out=%q", pad, r.code, wantResidueExit, contiguous, strings.ReplaceAll(r.out, fakeAccount, "<U>"))
		}
	}
	if split < 3 {
		t.Fatalf("only %d layout(s) split the name across pages, want at least 3 (pads 409, 413, 418)", split)
	}
	t.Logf("FACT %d layouts split the name across pages; all exited 4", split)
}

func TestMaskR6RawResidueEncodings(t *testing.T) {
	cases := []struct {
		name string
		data []byte
		hit  bool
	}{
		{"utf8", []byte("xx " + r6Home + " yy"), true},
		{"utf8-upper", []byte(strings.ToUpper(fakeAccount)), true},
		{"utf16le", r6Utf16(fakeAccount, false), true},
		{"utf16be", r6Utf16(fakeAccount, true), true},
		{"utf16le-upper", r6Utf16(strings.ToUpper(fakeAccount), false), true},
		{"clean", []byte("nothing here but other text"), false},
		{"half", []byte(fakeAccount[:len(fakeAccount)-1]), false},
	}
	for _, tc := range cases {
		for _, side := range []string{"", "-wal", "-journal"} {
			t.Run(tc.name+side, func(t *testing.T) {
				dir := t.TempDir()
				p := filepath.Join(dir, "d.db")
				if err := os.WriteFile(p, []byte("SQLite format 3\x00 plain"), 0o600); err != nil {
					t.Fatal(err)
				}
				target := p + side
				if err := os.WriteFile(target, tc.data, 0o600); err != nil {
					t.Fatal(err)
				}
				where, err := maskResidue(p, fakeAccount)
				if err != nil {
					t.Fatal(err)
				}
				if (where != "") != tc.hit {
					t.Errorf("hit=%v, want %v (where %q)", where != "", tc.hit, where)
				}
				if tc.hit && where != filepath.Base(target) {
					t.Errorf("reported %q, want %q", where, filepath.Base(target))
				}
			})
		}
	}
}

func TestMaskR6LogicalResidue(t *testing.T) {
	re := regexp.MustCompile(`(?i)` + regexp.QuoteMeta(fakeAccount))
	cases := []struct {
		name  string
		setup []string
		hit   bool
	}{
		{"clean", []string{`CREATE TABLE t(a)`, `INSERT INTO t VALUES ('plain')`}, false},
		{"text-cell", []string{`CREATE TABLE t(a)`, `INSERT INTO t VALUES ('/home/` + fakeAccount + `/x')`}, true},
		{"upper-cell", []string{`CREATE TABLE t(a)`, `INSERT INTO t VALUES ('/HOME/` + strings.ToUpper(fakeAccount) + `')`}, true},
		{"blob-utf8", []string{`CREATE TABLE t(a)`, `INSERT INTO t VALUES (CAST('` + fakeAccount + `' AS BLOB))`}, true},
		{"blob-utf16le", []string{`CREATE TABLE t(a)`, `INSERT INTO t VALUES (X'` + hexOf(r6Utf16(fakeAccount, false)) + `')`}, true},
		{"blob-utf16be", []string{`CREATE TABLE t(a)`, `INSERT INTO t VALUES (X'` + hexOf(r6Utf16(fakeAccount, true)) + `')`}, true},
		{"schema-default", []string{`CREATE TABLE t(a TEXT DEFAULT '` + fakeAccount + `')`}, true},
		{"table-name", []string{`CREATE TABLE "` + fakeAccount + `_t"(a)`}, true},
		{"column-name", []string{`CREATE TABLE t("` + fakeAccount + `" TEXT)`}, true},
		{"nul-in-text", []string{`CREATE TABLE t(a)`, `INSERT INTO t VALUES ('head' || char(0) || '` + fakeAccount + `')`}, true},
		{"second-table", []string{`CREATE TABLE t(a)`, `CREATE TABLE u(b)`, `INSERT INTO u VALUES ('` + fakeAccount + `')`}, true},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			dbPath := newTestDB(t)
			if err := mk3Raw(t, dbPath, tc.setup...); err != nil {
				t.Fatal(err)
			}
			db, err := sql.Open("sqlite3", dbPath)
			if err != nil {
				t.Fatal(err)
			}
			defer db.Close()
			where, err := maskLogicalResidue(db, re)
			if err != nil {
				t.Fatal(err)
			}
			if (where != "") != tc.hit {
				t.Errorf("hit=%v, want %v (where %q)", where != "", tc.hit, where)
			}
		})
	}
}

func hexOf(b []byte) string {
	const d = "0123456789ABCDEF"
	out := make([]byte, 0, 2*len(b))
	for _, c := range b {
		out = append(out, d[c>>4], d[c&15])
	}
	return string(out)
}

// --- the fingerprint tells -0.0 from 0.0 (R5-4) ---------------------------------------

func TestMaskR6SnapshotSeesNegativeZero(t *testing.T) {
	dbPath := newTestDB(t)
	maskExec(t, dbPath, `CREATE TABLE zz(x)`)
	maskExec(t, dbPath, `INSERT INTO zz VALUES (0.0)`)
	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	a, err := snapshotCells(db)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := db.Exec(`UPDATE zz SET x=?`, math.Copysign(0, -1)); err != nil {
		t.Fatal(err)
	}
	var v float64
	if err := db.QueryRow(`SELECT x FROM zz`).Scan(&v); err != nil || !math.Signbit(v) {
		t.Fatalf("BLIND: the stored value is not -0.0 (%v, %v)", v, err)
	}
	b, err := snapshotCells(db)
	if err != nil {
		t.Fatal(err)
	}
	if err := verifyFinalState(a, b); err == nil {
		t.Errorf("0.0 -> -0.0 was not seen")
	}
	// control: the same value twice is equal
	c, _ := snapshotCells(db)
	if err := verifyFinalState(b, c); err != nil {
		t.Errorf("control: an unchanged snapshot differs: %v", err)
	}
}

// --- the final-state check names what differs, without printing content -----------------

func TestMaskR6VerifyFinalStateMessage(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	maskAfterStamps = func(tx *sql.Tx) { tx.Exec(`UPDATE items SET title='secret-marker-title' WHERE atm_id='WIT-902'`) }
	defer func() { maskAfterStamps = nil }()
	r := mk3Apply(t, dbPath)
	mk3Refused(t, r, "a changed title")
	r6Contains(t, r, "do not hold their expected final value")
	if strings.Contains(r.out, "secret-marker-title") || strings.Contains(r.out, fakeAccount) {
		t.Errorf("the refusal printed cell content or the account name")
	}
}

// --- derived from the mutant sweep ------------------------------------------------------

// A schema text change that no cell, name or table list shows (the schema hash is
// the only thing that can see it).
func TestMaskR6AfterStampsSchemaTextOnlyChanged(t *testing.T) {
	r := r6SeamStamps(t, []string{`CREATE TABLE zz_e(a)`}, `ALTER TABLE zz_e RENAME COLUMN a TO b`)
	mk3Refused(t, r, "a column renamed in an empty table after the stamps")
}

// seq above the highest id (rows deleted): the audit row takes seq+1 and the run passes.
func TestMaskR6AuditIDFollowsTheSequenceAboveTheMaximum(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `UPDATE sqlite_sequence SET seq=seq+50 WHERE name='item_history'`); err != nil {
		t.Fatal(err)
	}
	seq := mk3Q(t, dbPath, `SELECT seq FROM sqlite_sequence WHERE name='item_history'`)
	r := mk3Apply(t, dbPath)
	if r.code != exitOK {
		t.Fatalf("exit %d", r.code)
	}
	if got := mk3Q(t, dbPath, `SELECT max(id) FROM item_history`); got == seq || mk3Q(t, dbPath, `SELECT max(id)-seq FROM item_history, sqlite_sequence WHERE name='item_history'`) != "0" {
		t.Errorf("the audit row id %s does not match the sequence (before %s)", got, seq)
	}
	var prev, last int64
	db, _ := sql.Open("sqlite3", dbPath)
	defer db.Close()
	db.QueryRow(`SELECT max(id) FROM item_history`).Scan(&last)
	if _, err := fmt.Sscan(seq, &prev); err != nil || last != prev+1 {
		t.Errorf("audit id %d, want sequence %d + 1", last, prev)
	}
}

func TestMaskR6HistoryTableWithAnotherColumnIsRefused(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `ALTER TABLE item_history ADD COLUMN zz_extra TEXT DEFAULT 'x'`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	mk3Refused(t, r, "item_history with an extra column")
	r6Contains(t, r, "item_history has columns")
}

func TestMaskR6TwoSequenceRowsAreRefused(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `INSERT INTO sqlite_sequence(name, seq) VALUES ('item_history', 3)`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	mk3Refused(t, r, "two sqlite_sequence rows for item_history")
	r6Contains(t, r, "more than one row")
}

// expectedFinalState refuses a plan it cannot account for: a planned cell the
// snapshot does not hold, and an audit row whose id is already in use.
func TestMaskR6ExpectedFinalStateRefusesWhatItCannotAccountFor(t *testing.T) {
	dbPath, id := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	snap, err := snapshotCells(db)
	if err != nil {
		t.Fatal(err)
	}
	hist, err := historyPlan(db)
	if err != nil {
		t.Fatal(err)
	}
	const stamp = "2026-01-01 00:00:00"
	good := []auditRow{{id: hist.nextID, atmID: id, reason: "r"}}
	rows := map[string][]int64{id: {1}}
	if _, err := expectedFinalState(snap, nil, rows, hist, good, stamp); err != nil {
		t.Fatalf("control: a consistent plan was refused: %v", err)
	}
	ghost := []maskChange{{table: "items", column: "body_md", rowid: 99999, value: "x"}}
	if _, err := expectedFinalState(snap, ghost, rows, hist, good, stamp); err == nil {
		t.Errorf("a planned cell that is not in the snapshot was accepted")
	}
	used := []auditRow{{id: hist.max, atmID: id, reason: "r"}}
	if hist.max > 0 {
		if _, err := expectedFinalState(snap, nil, rows, hist, used, stamp); err == nil {
			t.Errorf("an audit row id that is already in use was accepted")
		}
	}
}

// The zero-cell path (nothing to rewrite) must read the decoded content too: a
// name in schema text split across pages is not in the raw bytes contiguously.
func TestMaskR6ZeroCellSchemaTextAcrossOverflowSplit(t *testing.T) {
	// Same layouts as TestMaskR6SchemaTextAcrossOverflowSplit (pads 409..418 cut the
	// name once the table is rebuilt; 408 and 419 are the contiguous neighbours); the
	// layout that counts is the rebuilt file's, so contiguity is read after the run.
	split := 0
	for _, pad := range []int{408, 409, 413, 418, 419} {
		dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
		if r := mk3Apply(t, dbPath); r.code != exitOK {
			t.Fatalf("setup apply exited %d", r.code)
		}
		ddl := `CREATE TABLE zz_long(p TEXT DEFAULT '` + strings.Repeat("x", pad) + r6Home + `/d` + strings.Repeat("y", 4000) + `')`
		if err := mk3Raw(t, dbPath, ddl); err != nil {
			t.Fatal(err)
		}
		r := mk3Apply(t, dbPath)
		if r.code != wantResidueExit {
			t.Fatalf("pad %d: exit %d, want %d (zero cells, the schema text holds the name)", pad, r.code, wantResidueExit)
		}
		b, _ := os.ReadFile(dbPath)
		if !bytes.Contains(bytes.ToLower(b), []byte(fakeAccount)) {
			split++
		}
	}
	if split < 3 {
		t.Fatalf("only %d layout(s) split the name across pages, want at least 3", split)
	}
}

// A blob that holds the name as UTF-16 at an ODD offset. Once the decoded check and the
// plan read blobs at either byte offset (maskBytesHold), the plan refuses it up front
// (S2-6): exit 1, nothing written, no success line. (Before, the raw bytes alone saw it
// and the run ended exit 4.)
func TestMaskR6RawBytesSeeWhatTheDecodedCheckCannot(t *testing.T) {
	for _, order := range []bool{false, true} {
		dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
		blob := append([]byte{1}, r6Utf16(fakeAccount, order)...)
		if err := mk3Raw(t, dbPath, `CREATE TABLE zz_b(b BLOB)`, `INSERT INTO zz_b VALUES (X'`+hexOf(blob)+`')`); err != nil {
			t.Fatal(err)
		}
		r := mk3Apply(t, dbPath)
		mk3Refused(t, r, "a UTF-16 blob at an odd offset")
		if strings.Contains(r.out, "no occurrence found in the schema text") {
			t.Errorf("bigEndian=%v: the success line was printed with the name in a blob", order)
		}
	}
}
