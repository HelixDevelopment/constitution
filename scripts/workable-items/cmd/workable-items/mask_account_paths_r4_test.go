// CON-584 round 5 of v2 review: the reviewer probes of round 4
// (ev/tools/zz_r4_probe_test.go of the round-4 review, sha256 recorded in the
// findings doc) adopted as strict tests (§11.4.276(D)), plus the tests the fixer
// added to exhaust the class "every write the verb performs, and every row any
// table could lose or change, is inside the invariant".
package main

import (
	"database/sql"
	"fmt"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
)

const r4Home = "/home/" + fakeAccount

// r4Rebuild rebuilds a table with an extra table constraint appended, keeping its rows.
func r4Rebuild(t *testing.T, dbPath, table, constraint string) {
	t.Helper()
	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	var ddl string
	if err := db.QueryRow(`SELECT sql FROM sqlite_master WHERE type='table' AND name=?`, table).Scan(&ddl); err != nil {
		t.Fatal(err)
	}
	i := strings.LastIndex(ddl, ")")
	open := strings.Index(ddl, "(")
	newDDL := "CREATE TABLE r4_new " + ddl[open:i] + ", " + constraint + ")"
	var idx []string
	rows, err := db.Query(`SELECT sql FROM sqlite_master WHERE type='index' AND tbl_name=? AND sql IS NOT NULL`, table)
	if err != nil {
		t.Fatal(err)
	}
	for rows.Next() {
		var s string
		rows.Scan(&s)
		idx = append(idx, s)
	}
	rows.Close()
	stmts := []string{"PRAGMA foreign_keys=OFF", "BEGIN", newDDL, "INSERT INTO r4_new SELECT * FROM " + table,
		"DROP TABLE " + table, "ALTER TABLE r4_new RENAME TO " + table}
	stmts = append(stmts, idx...)
	stmts = append(stmts, "COMMIT")
	for _, s := range stmts {
		if _, err := db.Exec(s); err != nil {
			t.Fatalf("%s: %v", s, err)
		}
	}
}

// P1: the audit INSERT into item_history runs AFTER the invariant. A table-level
// ON CONFLICT REPLACE on item_history lets that INSERT delete an unplanned row.
func TestMaskR4RvwHistoryInsertReplaceDeletesUnplannedRow(t *testing.T) {
	for _, withChild := range []bool{false, true} {
		t.Run(fmt.Sprintf("child=%v", withChild), func(t *testing.T) {
			dbPath, id := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			r4Rebuild(t, dbPath, "item_history", "UNIQUE(atm_id, event_type) ON CONFLICT REPLACE")
			stmts := []string{`INSERT INTO item_history(atm_id,event_type,by,on_date,reason) VALUES('` + id + `','Updated','AI','2026-01-01','unrelated updated row, keep me')`}
			if withChild {
				stmts = append(stmts, `CREATE TABLE hist_note(hid INTEGER REFERENCES item_history(id) ON DELETE CASCADE, note TEXT)`,
					`INSERT INTO hist_note SELECT id, 'note on the keep row' FROM item_history WHERE reason LIKE 'unrelated%'`)
			}
			if err := mk3Raw(t, dbPath, stmts...); err != nil {
				t.Fatal(err)
			}
			r := mk3Apply(t, dbPath)
			keep := mk3Q(t, dbPath, `SELECT count(*) FROM item_history WHERE reason LIKE 'unrelated%'`)
			child := "n/a"
			if withChild {
				child = mk3Q(t, dbPath, `SELECT count(*) FROM hist_note`)
			}
			t.Logf("FACT exit=%d changed=%v keepRow=%s childRows=%s", r.code, r.changed, keep, child)
			if keep != "1" || (withChild && child != "1") {
				t.Errorf("SILENT DATA LOSS? exit %d: an unplanned row is gone (keep=%s child=%s)", r.code, keep, child)
			}
		})
	}
}

// P2: the item stamp UPDATE runs AFTER the invariant; an FK ON UPDATE action on
// items.last_modified changes an unplanned row.
func TestMaskR4RvwItemStampFKActionChangesUnplannedRow(t *testing.T) {
	for _, act := range []string{"CASCADE", "SET NULL"} {
		t.Run(act, func(t *testing.T) {
			dbPath, id := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			if err := mk3Raw(t, dbPath, `UPDATE items SET last_modified='2000-01-01 00:00:00' WHERE atm_id='`+id+`'`,
				`CREATE UNIQUE INDEX r4_lm ON items(last_modified)`,
				`CREATE TABLE stamp_child(lm TEXT REFERENCES items(last_modified) ON UPDATE `+act+`, note TEXT)`,
				`INSERT INTO stamp_child VALUES('2000-01-01 00:00:00','unplanned child')`); err != nil {
				t.Fatal(err)
			}
			r := mk3Apply(t, dbPath)
			got := mk3Q(t, dbPath, `SELECT quote(lm) FROM stamp_child`)
			t.Logf("FACT exit=%d changed=%v child.lm=%s", r.code, r.changed, got)
			mk3Refused(t, r, "a foreign key on the stamped column")
			if got != "'2000-01-01 00:00:00'" {
				t.Errorf("an unplanned row changed: %s", got)
			}
		})
	}
}

// r4Seam runs the verb with maskAfterCellWrites set to stmt (with args).
func r4Seam(t *testing.T, setup []string, stmt string, args ...any) mk3Result {
	t.Helper()
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	for _, s := range setup {
		if _, err := db.Exec(s); err != nil {
			t.Fatalf("%s: %v", s, err)
		}
	}
	db.Close()
	maskAfterCellWrites = func(tx *sql.Tx) {
		if _, err := tx.Exec(stmt, args...); err != nil {
			t.Error(err)
		}
	}
	defer func() { maskAfterCellWrites = nil }()
	return mk3Apply(t, dbPath)
}

// P3: the invariant hashes quote(col); quote() of TEXT stops at an embedded NUL.
func TestMaskR4RvwInvariantSeesChangeAfterNul(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	maskExec(t, dbPath, `CREATE TABLE nulkeep(v TEXT)`)
	maskExec(t, dbPath, `INSERT INTO nulkeep VALUES (?)`, "head\x00tail-original")
	maskAfterCellWrites = func(tx *sql.Tx) {
		if _, err := tx.Exec(`UPDATE nulkeep SET v=?`, "head\x00tail-CHANGED"); err != nil {
			t.Error(err)
		}
	}
	defer func() { maskAfterCellWrites = nil }()
	r := mk3Apply(t, dbPath)
	got := mk3Q(t, dbPath, `SELECT hex(CAST(v AS BLOB)) FROM nulkeep`)
	t.Logf("FACT exit=%d changed=%v hex=%s", r.code, r.changed, got)
	mk3Refused(t, r, "an unplanned change after a NUL byte")
}

// P4: storage class only ('1' text -> 1 integer) in an untyped column.
func TestMaskR4RvwInvariantSeesStorageClassChange(t *testing.T) {
	r := r4Seam(t, []string{`CREATE TABLE sc(v)`, `INSERT INTO sc VALUES ('1')`}, `UPDATE sc SET v=1`)
	mk3Refused(t, r, "a storage-class-only change")
}

// P4b: text 'a' -> blob X'61'.
func TestMaskR4RvwInvariantSeesTextToBlob(t *testing.T) {
	r := r4Seam(t, []string{`CREATE TABLE tb2(v)`, `INSERT INTO tb2 VALUES ('a')`}, `UPDATE tb2 SET v=X'61'`)
	mk3Refused(t, r, "text to blob of the same bytes")
}

// P5: a REAL changed by one ulp.
func TestMaskR4RvwInvariantSeesRealUlp(t *testing.T) {
	r := r4Seam(t, []string{`CREATE TABLE re(v REAL)`, `INSERT INTO re VALUES (0.1)`}, `UPDATE re SET v=?`, 0.10000000000000002)
	mk3Refused(t, r, "a REAL changed by one ulp")
}

// P6: a STORED generated column holding the name only in its second row.
func TestMaskR4RvwStoredGeneratedNameInSecondRow(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath,
		`CREATE TABLE gen3(a TEXT, b TEXT GENERATED ALWAYS AS (CASE WHEN a='y' THEN '`+r4Home+`/c' ELSE a END) STORED)`,
		`INSERT INTO gen3(a) VALUES ('x'),('y')`); err != nil {
		t.Fatal(err)
	}
	mk3Refused(t, mk3Apply(t, dbPath), "stored generated column holding the name in row 2")
}

// P6b: two STORED generated columns, only the second holds the name.
func TestMaskR4RvwStoredGeneratedSecondColumn(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath,
		`CREATE TABLE gen4(a TEXT, b TEXT GENERATED ALWAYS AS (a) STORED, c TEXT GENERATED ALWAYS AS (a || '`+r4Home+`/c') STORED)`,
		`INSERT INTO gen4(a) VALUES ('x')`); err != nil {
		t.Fatal(err)
	}
	mk3Refused(t, mk3Apply(t, dbPath), "stored generated column (second) holding the name")
}

// P7: an FTS4 table whose value shares a prefix with the name is refused (R6).
func TestMaskR4RvwFTSSharedPrefixMasksExit0(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE VIRTUAL TABLE ftab USING fts4(body)`,
		`INSERT INTO ftab(body) VALUES ('alice `+r4Home+`/n')`); err != nil {
		t.Skipf("fts4: %v", err)
	}
	r := mk3Apply(t, dbPath)
	mk3Refused(t, r, "a text-search table (R6: refused whatever it holds)")
}

// P8: a NOCASE UNIQUE index: the masked value collides with an existing row.
func TestMaskR4RvwNocaseUniqueCollisionRefuses(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE TABLE nc(k TEXT)`, `CREATE UNIQUE INDEX nc_k ON nc(k COLLATE NOCASE)`,
		`INSERT INTO nc VALUES ('`+r4Home+`/x'),('/home/user/x')`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	t.Logf("FACT rows=%s", mk3Q(t, dbPath, `SELECT group_concat(k,'|') FROM nc`))
	mk3Refused(t, r, "NOCASE unique collision")
}

// P9: a view with an INSTEAD OF trigger.
func TestMaskR4RvwViewInsteadOfTriggerRefused(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE TABLE vb(v TEXT)`, `CREATE VIEW vv AS SELECT v FROM vb`,
		`CREATE TRIGGER vv_ins INSTEAD OF INSERT ON vv BEGIN INSERT INTO vb VALUES (NEW.v); END`); err != nil {
		t.Fatal(err)
	}
	mk3Refused(t, mk3Apply(t, dbPath), "view with INSTEAD OF trigger")
}

// P10: deferred FK, child table sorts before the parent; both hold the name.
func TestMaskR4RvwDeferredFKChildFirst(t *testing.T) {
	for _, act := range []string{"CASCADE", "SET NULL", "NO ACTION"} {
		t.Run(act, func(t *testing.T) {
			dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			if err := mk3Raw(t, dbPath, `CREATE TABLE z_par(k TEXT PRIMARY KEY)`,
				`CREATE TABLE a_chi(pk TEXT REFERENCES z_par(k) ON UPDATE `+act+` DEFERRABLE INITIALLY DEFERRED, note TEXT)`,
				`INSERT INTO z_par VALUES ('`+r4Home+`/p')`, `INSERT INTO a_chi VALUES ('`+r4Home+`/p','child')`); err != nil {
				t.Fatal(err)
			}
			r := mk3Apply(t, dbPath)
			fk := mk3Q(t, dbPath, `SELECT count(*) FROM pragma_foreign_key_check`)
			t.Logf("FACT exit=%d changed=%v par=%q chi=%q fk_check=%s", r.code, r.changed,
				mk3Q(t, dbPath, `SELECT k FROM z_par`), mk3Q(t, dbPath, `SELECT pk FROM a_chi`), fk)
			mk3Refused(t, r, "a deferred foreign key")
			if fk != "0" {
				t.Errorf("fk_check=%s", fk)
			}
		})
	}
}

// P11: a table without INTEGER PRIMARY KEY with a rowid gap: does the VACUUM keep its rowids?
func TestMaskR4RvwVacuumKeepsRowidsOfUnplannedTable(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE TABLE norid(v TEXT)`, `INSERT INTO norid VALUES ('a'),('b'),('c')`,
		`DELETE FROM norid WHERE v='b'`); err != nil {
		t.Fatal(err)
	}
	before := mk3Q(t, dbPath, `SELECT group_concat(rowid||':'||v,',') FROM norid`)
	r := mk3Apply(t, dbPath)
	after := mk3Q(t, dbPath, `SELECT group_concat(rowid||':'||v,',') FROM norid`)
	t.Logf("FACT exit=%d before=%s after=%s", r.code, before, after)
	// Documented (README): VACUUM may renumber the implicit rowids of a table
	// without INTEGER PRIMARY KEY. Nothing in the engine keys by them; the test
	// pins the data, not the numbering.
	if mk3Q(t, dbPath, `SELECT group_concat(v,',') FROM (SELECT v FROM norid ORDER BY rowid)`) != "a,c" {
		t.Errorf("VACUUM changed the values of an unplanned table: %s -> %s", before, after)
	}
}

// P12: a named cell in a non-items table whose atm_id names no item.
func TestMaskR4RvwOrphanAtmIDStamp(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE TABLE side(atm_id TEXT, note TEXT)`,
		`INSERT INTO side VALUES ('WIT-999','`+r4Home+`/s')`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	mk3Refused(t, r, "a cell whose atm_id names no item")
	if h := mk3Q(t, dbPath, `SELECT count(*) FROM item_history WHERE atm_id='WIT-999'`); h != "0" {
		t.Errorf("an orphan history row was written: %s", h)
	}
}

// P13: a dangling FK child holding the name (FK enforcement on at the write).
func TestMaskR4RvwDanglingFKChildRefusesUnchanged(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE TABLE dpar(k TEXT PRIMARY KEY)`,
		`CREATE TABLE dchi(pk TEXT REFERENCES dpar(k), note TEXT)`,
		`INSERT INTO dchi VALUES ('nope','`+r4Home+`/d')`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	t.Logf("FACT exit=%d changed=%v out=%q", r.code, r.changed, r.out)
	mk3Refused(t, r, "a dangling foreign-key child (any foreign key is refused)")
}

// P14: an AUTOINCREMENT table with a named cell: sqlite_sequence not moved by the cell write.
func TestMaskR4RvwAutoincrementSequence(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE TABLE ai(id INTEGER PRIMARY KEY AUTOINCREMENT, note TEXT)`,
		`INSERT INTO ai(note) VALUES ('`+r4Home+`/ai'),('plain')`); err != nil {
		t.Fatal(err)
	}
	before := mk3Q(t, dbPath, `SELECT seq FROM sqlite_sequence WHERE name='ai'`)
	r := mk3Apply(t, dbPath)
	after := mk3Q(t, dbPath, `SELECT seq FROM sqlite_sequence WHERE name='ai'`)
	t.Logf("FACT exit=%d seq %s -> %s", r.code, before, after)
	if r.code != exitOK || before != after {
		t.Errorf("exit %d seq %s -> %s", r.code, before, after)
	}
}

// P15: a change to sqlite_sequence (an ordinary table SQLite owns) after the cell writes.
func TestMaskR4RvwInvariantSeesSqliteSequence(t *testing.T) {
	r := r4Seam(t, nil, `UPDATE sqlite_sequence SET seq=seq+5 WHERE name='item_history'`)
	mk3Refused(t, r, "a change to sqlite_sequence")
}

// P16: direct measurement: quote() of two TEXT values that differ only after a NUL.
func TestMaskR4RvwQuoteStopsAtNul(t *testing.T) {
	db, err := sql.Open("sqlite3", ":memory:")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	var a, b, ha, hb string
	if err := db.QueryRow(`SELECT quote(?), quote(?), hex(?), hex(?)`, "head\x00tail-original", "head\x00tail-CHANGED",
		"head\x00tail-original", "head\x00tail-CHANGED").Scan(&a, &b, &ha, &hb); err != nil {
		t.Fatal(err)
	}
	t.Logf("FACT quote a=%q b=%q equal=%v; hex equal=%v", a, b, a == b, ha == hb)
	// Documents why the fingerprint uses hex(): quote() stops at the NUL, hex() does not.
	if a != b || ha == hb {
		t.Errorf("the premise of cellFingerprint changed: quote equal=%v hex equal=%v", a == b, ha == hb)
	}
}

// ---- round 5: the class "every write of the verb, every row any table could
// lose or change" ------------------------------------------------------------

// r5Keys returns the row ids the snapshot holds for a table.
func r5Keys(t *testing.T, tx *sql.Tx, table string) []string {
	t.Helper()
	snap, err := snapshotCells(tx)
	if err != nil {
		t.Fatal(err)
	}
	seen := map[string]bool{}
	var out []string
	for k := range snap.cells {
		if k.table == table && !seen[k.row] {
			seen[k.row] = true
			out = append(out, k.row)
		}
	}
	return out
}

// RM5: sqlite_sequence is an ordinary table SQLite owns; the snapshot covers it.
// R6: a database with a virtual table is refused by the gate; the snapshot of
// one is an error, never a silent skip of its shadow tables.
func TestMaskR5SnapshotCoversSequenceAndRefusesVirtualTables(t *testing.T) {
	dbPath := newTestDB(t)
	maskExec(t, dbPath, `CREATE TABLE ai(id INTEGER PRIMARY KEY AUTOINCREMENT, note TEXT)`)
	maskExec(t, dbPath, `INSERT INTO ai(note) VALUES ('x')`)
	tx := mk3Tx(t, dbPath)
	if n := len(r5Keys(t, tx, "sqlite_sequence")); n == 0 {
		t.Errorf("sqlite_sequence rows are not in the snapshot")
	}
	if n := len(r5Keys(t, tx, "ai")); n != 1 {
		t.Errorf("the ordinary table ai has %d snapshot rows, want 1", n)
	}
	_ = tx.Rollback()
	maskExec(t, dbPath, `CREATE VIRTUAL TABLE ftab USING fts4(body)`)
	maskExec(t, dbPath, `INSERT INTO ftab(body) VALUES ('hello')`)
	if _, err := snapshotCells(mk3Tx(t, dbPath)); err == nil {
		t.Errorf("a snapshot of a database with a virtual table was taken")
	}
}

// R4-2 / RM1 at the unit level: the fingerprint tells apart a change after a NUL,
// a storage-class-only change (text '1' / integer 1 / real 1.0 / blob X'31'), a
// NULL from an empty text, and a REAL one ulp away.
func TestMaskR5FingerprintDistinguishesEverything(t *testing.T) {
	dbPath := newTestDB(t)
	tx := mk3Tx(t, dbPath)
	vals := []struct {
		name string
		lit  string
		arg  any
	}{
		{"text1", `?`, "1"}, {"int1", `1`, nil}, {"real1", `1.0`, nil}, {"blob31", `X'31'`, nil},
		{"null", `NULL`, nil}, {"empty", `''`, nil}, {"emptyblob", `X''`, nil},
		{"nul-a", `?`, "head\x00a"}, {"nul-b", `?`, "head\x00b"}, {"nul-only", `?`, "\x00"}, {"nuls2", `?`, "\x00\x00"},
		{"real-a", `0.1`, nil}, {"real-b", `0.10000000000000002`, nil},
		{"case-a", `?`, "ABC"}, {"case-b", `?`, "abc"},
	}
	seen := map[string]string{}
	for _, v := range vals {
		var fp string
		var err error
		if v.arg != nil {
			err = tx.QueryRow(`SELECT `+cellFingerprint("v")+` FROM (SELECT ? AS v)`, v.arg).Scan(&fp)
		} else {
			err = tx.QueryRow(`SELECT ` + cellFingerprint("v") + ` FROM (SELECT ` + v.lit + ` AS v)`).Scan(&fp)
		}
		if err != nil {
			t.Fatalf("%s: %v", v.name, err)
		}
		if prev, dup := seen[fp]; dup {
			t.Errorf("%s and %s have the same fingerprint %q", prev, v.name, fp)
		}
		seen[fp] = v.name
	}
}

// R4-1: the audit INSERT and both stamps are inside the invariant. The verb's
// own writes are listed here as the allowed set; the positive control shows the
// allowed set is accepted, the negative controls are the P1/P2 probes above and
// the seam tests below.
func TestMaskR5AllowedSetAcceptsTheVerbsOwnWrites(t *testing.T) {
	dbPath, id := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	maskExec(t, dbPath, `CREATE TABLE ai(id INTEGER PRIMARY KEY AUTOINCREMENT, note TEXT)`)
	maskExec(t, dbPath, `INSERT INTO ai(note) VALUES ('x')`)
	before := mk3Q(t, dbPath, `SELECT count(*) FROM item_history`)
	r := mk3Apply(t, dbPath)
	if r.code != exitOK || r.holdName {
		t.Fatalf("the plain run was refused: exit %d", r.code)
	}
	after := mk3Q(t, dbPath, `SELECT count(*) FROM item_history`)
	if before == after {
		t.Errorf("no audit row was written")
	}
	if n := mk3Q(t, dbPath, `SELECT count(*) FROM item_history WHERE atm_id='`+id+`' AND event_type='Updated' AND by='AI' AND reason LIKE 'local account paths masked%'`); n != "1" {
		t.Errorf("want one audit row for %s, got %s", id, n)
	}
}

// R4-1 at the seam after the LAST write: a change the verb's own audit rows must
// not make. The seam runs after the cell writes; a second hook after the stamps
// is exercised through the audit table below.
func TestMaskR5ExtraHistoryRowRefused(t *testing.T) {
	for name, stmt := range map[string]string{
		"second row for the item": `INSERT INTO item_history(atm_id,event_type,by,on_date,reason) SELECT atm_id,'Updated','AI','2026-01-01','extra' FROM items LIMIT 1`,
		"row for another item":    `INSERT INTO item_history(atm_id,event_type,by,on_date,reason) VALUES('WIT-999','Updated','AI','2026-01-01','x')`,
	} {
		t.Run(name, func(t *testing.T) {
			r := r4Seam(t, nil, stmt)
			mk3Refused(t, r, name)
		})
	}
}

// R4-1: a meta stamp is inside the invariant too; an unplanned meta row changing
// is refused, a planned meta row (with its stamp) is accepted.
func TestMaskR5MetaStampOnlyForTheMaskedRow(t *testing.T) {
	r := r4Seam(t, nil, `UPDATE meta SET last_modified='tampered' WHERE rowid=(SELECT min(rowid) FROM meta)`)
	mk3Refused(t, r, "an unplanned change to a meta row")
}

// R2/R3 enumerated features, one test per SQLite feature that can make a write
// reach an unplanned row. Each is either masked cleanly or refused with the file
// untouched; "exit 0 with an unplanned row changed" never happens.
func TestMaskR5SQLiteFeatureEnumeration(t *testing.T) {
	type tc struct {
		name   string
		setup  []string
		wantOK bool   // true: exit 0 and the table check passes; false: refusal
		check  string // for wantOK: query that must return "1"
	}
	cases := []tc{
		{"table-level ON CONFLICT REPLACE on a named column", []string{`CREATE TABLE e1(k TEXT UNIQUE ON CONFLICT REPLACE, n TEXT)`,
			`INSERT INTO e1 VALUES ('` + r4Home + `/x','a'),('/home/USER/x','b')`}, false, ""},
		{"UNIQUE index with NOCASE collation collides", []string{`CREATE TABLE e2(k TEXT)`, `CREATE UNIQUE INDEX e2k ON e2(k COLLATE NOCASE)`,
			`INSERT INTO e2 VALUES ('` + r4Home + `/x'),('/home/user/x')`}, false, ""},
		{"CHECK constraint the masked value violates", []string{`CREATE TABLE e3(k TEXT CHECK(k NOT LIKE '%USER%'))`,
			`INSERT INTO e3 VALUES ('` + r4Home + `/x')`}, false, ""},
		{"FK ON UPDATE CASCADE child keyed by the named parent", []string{`CREATE TABLE e4p(k TEXT PRIMARY KEY)`,
			`CREATE TABLE e4c(pk TEXT REFERENCES e4p(k) ON UPDATE CASCADE, n TEXT)`,
			`INSERT INTO e4p VALUES ('` + r4Home + `/p')`, `INSERT INTO e4c VALUES ('` + r4Home + `/p','c')`}, false, ""},
		{"FK ON DELETE CASCADE with a REPLACE parent", []string{`CREATE TABLE e5p(k TEXT UNIQUE ON CONFLICT REPLACE, n TEXT)`,
			`CREATE TABLE e5c(pk INTEGER REFERENCES e5p(rowid) ON DELETE CASCADE)`,
			`INSERT INTO e5p VALUES ('/home/USER/p','keep')`, `INSERT INTO e5p VALUES ('` + r4Home + `/p','named')`,
			`INSERT INTO e5c VALUES (1)`}, false, ""},
		{"trigger", []string{`CREATE TABLE e6(a TEXT)`, `CREATE TRIGGER e6t AFTER UPDATE ON e6 BEGIN SELECT 1; END`,
			`INSERT INTO e6 VALUES ('` + r4Home + `/x')`}, false, ""},
		{"view with an INSTEAD OF trigger", []string{`CREATE TABLE e7(v TEXT)`, `CREATE VIEW e7v AS SELECT v FROM e7`,
			`CREATE TRIGGER e7t INSTEAD OF INSERT ON e7v BEGIN INSERT INTO e7 VALUES (NEW.v); END`}, false, ""},
		{"stored generated column that keeps the name", []string{`CREATE TABLE e8(a TEXT, b TEXT GENERATED ALWAYS AS ('` + r4Home + `/c') STORED)`,
			`INSERT INTO e8(a) VALUES ('x')`}, false, ""},
		{"virtual generated column follows its base", []string{`CREATE TABLE e9(a TEXT, b TEXT GENERATED ALWAYS AS (a||'!') VIRTUAL)`,
			`INSERT INTO e9(a) VALUES ('` + r4Home + `/x')`}, true, `SELECT b='/home/USER/x!' OR b='home/USER/x!' OR b LIKE '%USER/x!' FROM e9`},
		{"WITHOUT ROWID table without the name", []string{`CREATE TABLE e10(k TEXT PRIMARY KEY, v TEXT) WITHOUT ROWID`,
			`INSERT INTO e10 VALUES ('a','b')`}, false, ""},
		{"WITHOUT ROWID table with the name", []string{`CREATE TABLE e11(k TEXT PRIMARY KEY, v TEXT) WITHOUT ROWID`,
			`INSERT INTO e11 VALUES ('a','` + r4Home + `/b')`}, false, ""},
		{"AUTOINCREMENT table keeps its sequence", []string{`CREATE TABLE e12(id INTEGER PRIMARY KEY AUTOINCREMENT, n TEXT)`,
			`INSERT INTO e12(n) VALUES ('` + r4Home + `/x'),('plain')`}, true, `SELECT seq=2 FROM sqlite_sequence WHERE name='e12'`},
		{"table with a column named rowid", []string{`CREATE TABLE e13(rowid TEXT, n TEXT)`,
			`INSERT INTO e13 VALUES ('r','` + r4Home + `/x')`}, true, `SELECT n NOT LIKE '%` + fakeAccount + `%' FROM e13`},
		// a pre-existing dangling reference is not this verb's to fix and not made worse
		{"dangling foreign-key child", []string{`CREATE TABLE e14p(k TEXT PRIMARY KEY)`,
			`CREATE TABLE e14c(pk TEXT REFERENCES e14p(k), n TEXT)`, `INSERT INTO e14c VALUES ('nope','` + r4Home + `/d')`}, false, ""},
		{"deferred foreign key, child first", []string{`CREATE TABLE z15p(k TEXT PRIMARY KEY)`,
			`CREATE TABLE a15c(pk TEXT REFERENCES z15p(k) ON UPDATE NO ACTION DEFERRABLE INITIALLY DEFERRED, n TEXT)`,
			`INSERT INTO z15p VALUES ('` + r4Home + `/p')`, `INSERT INTO a15c VALUES ('` + r4Home + `/p','c')`}, false, ""},
		{"full-text table", []string{`CREATE VIRTUAL TABLE e17 USING fts4(body)`}, false, ""},
		{"ordinary table named like a shadow table of a full-text table", []string{`CREATE VIRTUAL TABLE notes USING fts4(content="meta", value)`,
			`CREATE TABLE notes_content(lm TEXT, keep TEXT)`}, false, ""},
		{"an unrelated view", []string{`CREATE TABLE e18(v TEXT)`, `CREATE VIEW e18v AS SELECT v FROM e18`}, false, ""},
		{"INTEGER affinity converts the text", []string{`CREATE TABLE e16(n INTEGER)`, `INSERT INTO e16 VALUES ('` + r4Home + `/x')`}, true, `SELECT n NOT LIKE '%` + fakeAccount + `%' FROM e16`},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			if err := mk3Raw(t, dbPath, c.setup...); err != nil {
				t.Fatal(err)
			}
			snapKeep := mk3Q(t, dbPath, `SELECT count(*) FROM sqlite_master`)
			r := mk3Apply(t, dbPath)
			if mk3Q(t, dbPath, `SELECT count(*) FROM sqlite_master`) != snapKeep {
				t.Errorf("the schema changed")
			}
			if c.wantOK {
				if r.code != exitOK || r.holdName {
					t.Fatalf("want a clean mask, got exit %d hold=%v", r.code, r.holdName)
				}
				if c.check != "" && mk3Q(t, dbPath, c.check) != "1" {
					t.Errorf("post-condition %q does not hold", c.check)
				}
				return
			}
			if r.code == exitOK {
				t.Fatalf("exit 0 where a refusal was expected")
			}
			if r.changed {
				t.Errorf("a refused run changed the file")
			}
		})
	}
}

// PRAGMA foreign_keys off, or checks deferred, on the handle the verb writes
// with: refused before any write.
func TestMaskR5ForeignKeyPragmaState(t *testing.T) {
	dbPath := newTestDB(t)
	off, err := sql.Open("sqlite3", dbPath+"?_foreign_keys=off")
	if err != nil {
		t.Fatal(err)
	}
	defer off.Close()
	tx, err := off.Begin()
	if err != nil {
		t.Fatal(err)
	}
	defer tx.Rollback()
	if err := requireForeignKeysOn(tx); err == nil {
		t.Errorf("foreign_keys=off was accepted")
	}
	on := mk3Tx(t, dbPath)
	if err := requireForeignKeysOn(on); err != nil {
		t.Errorf("control: %v", err)
	}
	if _, err := on.Exec(`PRAGMA defer_foreign_keys=1`); err != nil {
		t.Fatal(err)
	}
	if err := requireForeignKeysOn(on); err == nil {
		t.Errorf("defer_foreign_keys=1 was accepted")
	}
}

// R4-4 at the unit level.
func TestMaskR5StampTargetsRefuseAnUnknownItem(t *testing.T) {
	dbPath, id := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	tx := mk3Tx(t, dbPath)
	got, err := stampTargets(tx, map[string]map[string]int{id: {"items.body_md": 1}})
	if err != nil || len(got[id]) != 1 {
		t.Fatalf("control: %v %v", got, err)
	}
	if _, err := stampTargets(tx, map[string]map[string]int{"WIT-999": {"x.y": 1}}); err == nil {
		t.Errorf("an id that names no item was accepted")
	}
}

// R4-3 (RM2, RM3): the stored-generated check reads every row and every
// generated column; unit level, apart from the probes at verb level (P6, P6b).
func TestMaskR5StoredGeneratedCheckReadsEveryRowAndColumn(t *testing.T) {
	re := regexpName()
	for name, ddl := range map[string][]string{
		"second row": {`CREATE TABLE g(a TEXT, b TEXT GENERATED ALWAYS AS (CASE WHEN a='y' THEN '` + r4Home + `/c' ELSE a END) STORED)`, `INSERT INTO g(a) VALUES ('x'),('y')`},
		"second col": {`CREATE TABLE g(a TEXT, b TEXT GENERATED ALWAYS AS (a) STORED, c TEXT GENERATED ALWAYS AS (a||'` + r4Home + `/c') STORED)`, `INSERT INTO g(a) VALUES ('x')`},
		"third row":  {`CREATE TABLE g(a TEXT, b TEXT GENERATED ALWAYS AS (CASE WHEN a='z' THEN '` + r4Home + `/c' ELSE a END) STORED)`, `INSERT INTO g(a) VALUES ('x'),('y'),('z')`},
	} {
		t.Run(name, func(t *testing.T) {
			dbPath := newTestDB(t)
			for _, s := range ddl {
				maskExec(t, dbPath, s)
			}
			held, err := storedGeneratedHoldName(mk3Tx(t, dbPath), re)
			if err != nil || held != "g."+map[string]string{"second row": "b", "second col": "c", "third row": "b"}[name] {
				t.Errorf("held=%q err=%v", held, err)
			}
		})
	}
	dbPath := newTestDB(t)
	maskExec(t, dbPath, `CREATE TABLE g(a TEXT, b TEXT GENERATED ALWAYS AS (a) STORED)`)
	maskExec(t, dbPath, `INSERT INTO g(a) VALUES ('x'),('y')`)
	if held, err := storedGeneratedHoldName(mk3Tx(t, dbPath), re); err != nil || held != "" {
		t.Errorf("control: held=%q err=%v", held, err)
	}
}

func regexpName() *regexp.Regexp { return regexp.MustCompile("(?i)" + fakeAccount) }

// R5: the foreign-key state is checked on the verb's own path (applyMask), not
// only by the helper: a handle that does not enforce foreign keys refuses the
// run before any write.
func TestMaskR5ApplyMaskRefusesWithoutForeignKeys(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	db, err := sql.Open("sqlite3", dbPath+"?_foreign_keys=off&_txlock=immediate")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	tx, err := db.Begin()
	if err != nil {
		t.Fatal(err)
	}
	defer tx.Rollback()
	n, err := applyMask(tx, dbPath, regexpName(), nil)
	if err == nil || n != 0 || !strings.Contains(err.Error(), "foreign keys") {
		t.Fatalf("applyMask on a handle without foreign keys: n=%d err=%v", n, err)
	}
	var kept int
	if err := tx.QueryRow(`SELECT count(*) FROM items WHERE body_md LIKE '%` + fakeAccount + `%'`).Scan(&kept); err != nil || kept == 0 {
		t.Errorf("a refused run must leave the cells as they were: %d %v", kept, err)
	}
}

// R5 (M6, M7): the audit INSERT and the stamp are pinned on their own, apart from
// the invariant that would also catch their damage.
func TestMaskR5AuditInsertDoesNotReplace(t *testing.T) {
	dbPath, id := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	r4Rebuild(t, dbPath, "item_history", "UNIQUE(atm_id, event_type) ON CONFLICT REPLACE")
	if err := mk3Raw(t, dbPath, `INSERT INTO item_history(atm_id,event_type,by,on_date,reason) VALUES('`+id+`','Updated','AI','2026-01-01','keep me')`); err != nil {
		t.Fatal(err)
	}
	tx := mk3Tx(t, dbPath)
	if err := writeAudit(tx, auditRow{id: 99999, atmID: id, reason: "x"}, "2026-01-01 00:00:00"); err == nil {
		t.Fatalf("the audit INSERT was accepted over a conflicting row")
	}
	if n := mk3Count(t, tx, `SELECT count(*) FROM item_history WHERE reason='keep me'`); n != 1 {
		t.Fatalf("the audit INSERT replaced a row: %d left", n)
	}
	// control: with no conflicting row the same call writes one row.
	dbPath2, id2 := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	tx2 := mk3Tx(t, dbPath2)
	before := mk3Count(t, tx2, `SELECT count(*) FROM item_history`)
	if err := writeAudit(tx2, auditRow{id: 99999, atmID: id2, reason: "x"}, "2026-01-01 00:00:00"); err != nil {
		t.Fatalf("control: %v", err)
	}
	if mk3Count(t, tx2, `SELECT count(*) FROM item_history`) != before+1 {
		t.Fatalf("control: no row was written")
	}
}

func TestMaskR5StampMustTouchTheRowsFound(t *testing.T) {
	dbPath, id := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	tx := mk3Tx(t, dbPath)
	if err := stampItem(tx, id, 1, "2026-01-01 00:00:00"); err != nil {
		t.Fatalf("control: %v", err)
	}
	if err := stampItem(tx, id, 2, "2026-01-01 00:00:00"); err == nil {
		t.Errorf("a stamp that touched 1 row was accepted where 2 were expected")
	}
	if err := stampItem(tx, "WIT-999", 1, "2026-01-01 00:00:00"); err == nil {
		t.Errorf("a stamp that touched 0 rows was accepted where 1 was expected")
	}
}

// The sequence row of ANOTHER table is not the verb's to move.
func TestMaskR5OtherTablesSequenceRefused(t *testing.T) {
	r := r4Seam(t, []string{`CREATE TABLE ai(id INTEGER PRIMARY KEY AUTOINCREMENT, n TEXT)`, `INSERT INTO ai(n) VALUES ('x')`},
		`UPDATE sqlite_sequence SET seq=seq+9 WHERE name='ai'`)
	mk3Refused(t, r, "a change to another table's sequence")
}
