// CON-584 round 3 of v2 review: the reviewer probes (work/tools/zz_r3_all_test.go, sha256 8846f78b...74d9)
// adopted as tests (§11.4.276(D)), the logging-only ones made strict.
package main

import (
	"bytes"
	"database/sql"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
	"time"
)

// mk3Raw runs statements on a plain handle (no migrations, no FK).
func mk3Raw(t *testing.T, dbPath string, stmts ...string) error {
	t.Helper()
	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	for _, s := range stmts {
		if _, err := db.Exec(s); err != nil {
			return fmt.Errorf("%s: %w", s, err)
		}
	}
	return nil
}

type mk3Result struct {
	out      string
	code     int
	changed  bool
	holdName bool
}

func mk3Apply(t *testing.T, dbPath string, extra ...string) mk3Result {
	t.Helper()
	before, _ := os.ReadFile(dbPath)
	out, code := maskCapture(t, append([]string{"--db", dbPath, "--account", fakeAccount, "--apply"}, extra...))
	after, _ := os.ReadFile(dbPath)
	r := mk3Result{out: out, code: code, changed: !bytes.Equal(before, after), holdName: rawHoldsName(t, dbPath)}
	t.Logf("RESULT exit=%d fileChanged=%v rawHoldsName=%v out=%q", r.code, r.changed, r.holdName, strings.TrimSpace(out))
	return r
}

func mk3Q(t *testing.T, dbPath, q string) string {
	t.Helper()
	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	var v sql.NullString
	if err := db.QueryRow(q).Scan(&v); err != nil {
		return "ERR:" + err.Error()
	}
	if !v.Valid {
		return "NULL"
	}
	return v.String
}

const mk3Home = "/home/" + fakeAccount

// mk3Refused: the run must have been refused (exit usage) with the file byte-identical.
func mk3Refused(t *testing.T, r mk3Result, what string) {
	t.Helper()
	if r.code != exitUsage || r.changed {
		t.Errorf("%s: want refusal (exit %d) with the file unchanged; got exit %d changed=%v", what, exitUsage, r.code, r.changed)
	}
}

// --- triggers -------------------------------------------------------------

// An AFTER UPDATE trigger copies the OLD value (with the name) into an audit table.
func TestMaskR3TriggerCopiesOldValue(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath,
		`CREATE TABLE extra(note TEXT)`, `CREATE TABLE audit_log(v TEXT)`,
		`CREATE TRIGGER trg_copy AFTER UPDATE OF note ON extra BEGIN INSERT INTO audit_log VALUES (OLD.note); END`,
		`INSERT INTO extra VALUES ('`+mk3Home+`/n')`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	t.Logf("FACT audit_log rows=%s first=%q extra=%q", mk3Q(t, dbPath, `SELECT count(*) FROM audit_log`),
		strings.ReplaceAll(mk3Q(t, dbPath, `SELECT v FROM audit_log LIMIT 1`), fakeAccount, "<U>"),
		mk3Q(t, dbPath, `SELECT note FROM extra`))
	mk3Refused(t, r, "trigger copying OLD into another table")
}

// An AFTER UPDATE trigger restores the old value: the read-back must refuse.
func TestMaskR3TriggerRestoresOldValue(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE TABLE extra(note TEXT)`,
		`CREATE TRIGGER trg_restore AFTER UPDATE OF note ON extra BEGIN UPDATE extra SET note=OLD.note WHERE rowid=NEW.rowid; END`,
		`INSERT INTO extra VALUES ('`+mk3Home+`/n')`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	if r.code != exitUsage || r.changed {
		t.Errorf("want refusal (exit %d) with the file unchanged; got exit %d changed=%v", exitUsage, r.code, r.changed)
	}
}

// An AFTER UPDATE trigger changes only the case of the written text.
func TestMaskR3TriggerChangesCase(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE TABLE extra(note TEXT)`,
		`CREATE TRIGGER trg_upper AFTER UPDATE OF note ON extra BEGIN UPDATE extra SET note=upper(NEW.note) WHERE rowid=NEW.rowid; END`,
		`INSERT INTO extra VALUES ('`+mk3Home+`/n')`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	t.Logf("FACT extra=%q", mk3Q(t, dbPath, `SELECT note FROM extra`))
	if r.code != exitUsage || r.changed {
		t.Errorf("want refusal (exit %d) with the file unchanged; got exit %d changed=%v", exitUsage, r.code, r.changed)
	}
}

// A trigger on table a rewrites a planned cell of table b; the plan then
// overwrites what the trigger wrote.
func TestMaskR3TriggerWritesAnotherPlannedCell(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath,
		`CREATE TABLE ta(id INTEGER PRIMARY KEY, note TEXT)`, `CREATE TABLE tb(id INTEGER PRIMARY KEY, note TEXT)`,
		`CREATE TRIGGER trg_sync AFTER UPDATE OF note ON ta BEGIN UPDATE tb SET note='derived from ' || NEW.note WHERE id=NEW.id; END`,
		`INSERT INTO ta VALUES (1,'`+mk3Home+`/a')`, `INSERT INTO tb VALUES (1,'`+mk3Home+`/b')`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	t.Logf("FACT ta=%q tb=%q (trigger semantics say tb='derived from <ta>')", mk3Q(t, dbPath, `SELECT note FROM ta`), mk3Q(t, dbPath, `SELECT note FROM tb`))
	mk3Refused(t, r, "trigger writing another planned cell")
}

// --- generated columns ----------------------------------------------------

func TestMaskR3GeneratedColumns(t *testing.T) {
	for _, kind := range []string{"STORED", "VIRTUAL"} {
		t.Run(kind, func(t *testing.T) {
			dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			if err := mk3Raw(t, dbPath,
				`CREATE TABLE gen(a TEXT, b TEXT GENERATED ALWAYS AS (a || '!') `+kind+`)`,
				`INSERT INTO gen(a) VALUES ('`+mk3Home+`/g')`); err != nil {
				t.Fatal(err)
			}
			r := mk3Apply(t, dbPath)
			t.Logf("FACT gen a=%q b=%q", mk3Q(t, dbPath, `SELECT a FROM gen`), mk3Q(t, dbPath, `SELECT b FROM gen`))
			// R3-4(b): the generated column follows its base column; it is not refused.
			if r.code != exitOK || r.holdName {
				t.Errorf("generated column: exit %d holds=%v", r.code, r.holdName)
			}
			if a, b := mk3Q(t, dbPath, `SELECT a FROM gen`), mk3Q(t, dbPath, `SELECT b FROM gen`); a != "/home/USER/g" || b != "/home/USER/g!" {
				t.Errorf("generated column: a=%q b=%q", a, b)
			}
		})
	}
}

// R3-4(b) other side: a STORED generated column that holds the name while its
// base column does not cannot be fixed by the plan: refused, file unchanged.
func TestMaskR3GeneratedColumnHoldsNameOnItsOwn(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath,
		`CREATE TABLE gen2(a TEXT, b TEXT GENERATED ALWAYS AS (a || '`+mk3Home+`/c') STORED)`,
		`INSERT INTO gen2(a) VALUES ('x')`); err != nil {
		t.Fatal(err)
	}
	mk3Refused(t, mk3Apply(t, dbPath), "stored generated column holding the name")
}

// --- virtual tables -------------------------------------------------------

func TestMaskR3VirtualTableFTS(t *testing.T) {
	// R6: a virtual table is refused outright, whatever the module and the content:
	// its stored content and shadow tables cannot be compared cell by cell.
	for _, tc := range []struct{ mod, ddl string }{
		{"fts4", `CREATE VIRTUAL TABLE ftab USING fts4(body)`},
		{"fts3", `CREATE VIRTUAL TABLE ftab USING fts3(body)`},
		{"fts5", `CREATE VIRTUAL TABLE ftab USING fts5(body)`},
		{"fts4-contentless", `CREATE VIRTUAL TABLE ftab USING fts4(content="", body)`},
	} {
		for _, body := range []string{mk3Home + "/n", "alice " + mk3Home + "/n"} {
			t.Run(tc.mod+"/"+strings.ReplaceAll(strings.ReplaceAll(body, fakeAccount, "U"), "/", "_"), func(t *testing.T) {
				dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
				if err := mk3Raw(t, dbPath, tc.ddl); err != nil {
					t.Skipf("module not available: %v", err)
				}
				if !strings.Contains(tc.mod, "contentless") {
					if err := mk3Raw(t, dbPath, `INSERT INTO ftab(body) VALUES ('`+body+`')`); err != nil {
						t.Fatal(err)
					}
				}
				r := mk3Apply(t, dbPath)
				mk3Refused(t, r, "a virtual table")
				if !strings.Contains(r.out, "virtual table") || !strings.Contains(r.out, "ftab") {
					t.Errorf("the refusal must name the virtual table and say why: %q", r.out)
				}
			})
		}
	}
}

// --- conflict resolution / FK actions ---------------------------------------

// A UNIQUE ... ON CONFLICT REPLACE column: the rewrite of one row makes the
// table's REPLACE delete ANOTHER row. changes() does not count REPLACE deletes.
func TestMaskR3OnConflictReplaceDeletesAnotherRow(t *testing.T) {
	for name, ddl := range map[string]string{
		"column-unique":   `CREATE TABLE rep(k TEXT UNIQUE ON CONFLICT REPLACE, note TEXT)`,
		"table-unique":    `CREATE TABLE rep(k TEXT, note TEXT, UNIQUE(k) ON CONFLICT REPLACE)`,
		"text-primarykey": `CREATE TABLE rep(k TEXT PRIMARY KEY ON CONFLICT REPLACE, note TEXT)`,
	} {
		t.Run(name, func(t *testing.T) {
			dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			if err := mk3Raw(t, dbPath, ddl,
				`INSERT INTO rep VALUES ('`+mk3Home+`/x','row with the name')`,
				`INSERT INTO rep VALUES ('/home/USER/x','unrelated row, keep me')`); err != nil {
				t.Fatal(err)
			}
			r := mk3Apply(t, dbPath)
			keep := mk3Q(t, dbPath, `SELECT count(*) FROM rep WHERE note='unrelated row, keep me'`)
			t.Logf("FACT rows=%s keep=%s", mk3Q(t, dbPath, `SELECT count(*) FROM rep`), keep)
			mk3Refused(t, r, "ON CONFLICT REPLACE collision")
			if keep != "1" {
				t.Errorf("the unrelated row is gone")
			}
		})
	}
}

// Two rows that mask to the same value under REPLACE.
func TestMaskR3OnConflictReplaceTwoNamedRows(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE TABLE rep(k TEXT UNIQUE ON CONFLICT REPLACE, note TEXT)`,
		`INSERT INTO rep VALUES ('`+mk3Home+`/x','first')`,
		`INSERT INTO rep VALUES ('/home/`+strings.ToUpper(fakeAccount)+`/x','second')`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	t.Logf("FACT rows=%s notes=%s", mk3Q(t, dbPath, `SELECT count(*) FROM rep`), mk3Q(t, dbPath, `SELECT group_concat(note) FROM rep`))
	mk3Refused(t, r, "two named rows masking to one REPLACE key")
	if mk3Q(t, dbPath, `SELECT count(*) FROM rep`) != "2" {
		t.Errorf("a row is gone")
	}
}

// ON DELETE CASCADE children of a row deleted by REPLACE.
func TestMaskR3ReplaceCascadesDelete(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath,
		`CREATE TABLE a_par(k TEXT UNIQUE ON CONFLICT REPLACE, id INTEGER PRIMARY KEY)`,
		`CREATE TABLE b_chi(pid INTEGER REFERENCES a_par(id) ON DELETE CASCADE, note TEXT)`,
		`INSERT INTO a_par VALUES ('`+mk3Home+`/x', 1)`, `INSERT INTO a_par VALUES ('/home/USER/x', 2)`,
		`INSERT INTO b_chi VALUES (2, 'child of 2, keep me')`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	t.Logf("FACT parents=%s children=%s", mk3Q(t, dbPath, `SELECT count(*) FROM a_par`), mk3Q(t, dbPath, `SELECT count(*) FROM b_chi`))
	mk3Refused(t, r, "REPLACE with a cascading child")
	if mk3Q(t, dbPath, `SELECT count(*) FROM b_chi`) != "1" {
		t.Errorf("the child row is gone")
	}
}

// FK ON UPDATE actions on a text key holding the name.
func TestMaskR3ForeignKeyOnUpdateActions(t *testing.T) {
	for _, act := range []string{"CASCADE", "SET NULL", "RESTRICT"} {
		t.Run(act, func(t *testing.T) {
			dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			if err := mk3Raw(t, dbPath,
				`CREATE TABLE a_par(k TEXT PRIMARY KEY)`,
				`CREATE TABLE b_chi(pk TEXT REFERENCES a_par(k) ON UPDATE `+act+`, note TEXT)`,
				`INSERT INTO a_par VALUES ('`+mk3Home+`/p')`, `INSERT INTO b_chi VALUES ('`+mk3Home+`/p', 'child')`); err != nil {
				t.Fatal(err)
			}
			r := mk3Apply(t, dbPath)
			t.Logf("FACT par=%q chi=%q fk_check=%s", mk3Q(t, dbPath, `SELECT k FROM a_par`), mk3Q(t, dbPath, `SELECT pk FROM b_chi`),
				mk3Q(t, dbPath, `SELECT count(*) FROM pragma_foreign_key_check`))
			mk3Refused(t, r, "a foreign key ON UPDATE "+act)
			if !strings.Contains(r.out, "foreign key") {
				t.Errorf("the refusal must name the cause: %q", r.out)
			}
		})
	}
}

// --- shapes of values ----------------------------------------------------

func TestMaskR3HugeRow(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	big := strings.Repeat("x", 30<<20)
	if err := mk3Raw(t, dbPath, `CREATE TABLE big(note TEXT)`); err != nil {
		t.Fatal(err)
	}
	maskExec(t, dbPath, `INSERT INTO big VALUES (?)`, mk3Home+"/start "+big+" "+mk3Home+"/end")
	start := time.Now()
	r := mk3Apply(t, dbPath)
	t.Logf("FACT elapsed=%v len=%s", time.Since(start), mk3Q(t, dbPath, `SELECT length(note) FROM big`))
	if r.code != exitOK || r.holdName {
		t.Errorf("huge row not masked: exit %d holds=%v", r.code, r.holdName)
	}
	want := "/home/USER/start " + big + " /home/USER/end"
	if got := maskQuery(t, dbPath, `SELECT note FROM big`); got != want {
		t.Errorf("huge row value differs (len %d vs %d)", len(got), len(want))
	}
}

func TestMaskR3NulBytes(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE TABLE nul(note TEXT)`); err != nil {
		t.Fatal(err)
	}
	v := mk3Home + "/a\x00mid\x00" + mk3Home + "/b"
	maskExec(t, dbPath, `INSERT INTO nul VALUES (?)`, v)
	t.Logf("FACT seeded typeof=%s length(bytes)=%s", mk3Q(t, dbPath, `SELECT typeof(note) FROM nul`), mk3Q(t, dbPath, `SELECT length(CAST(note AS BLOB)) FROM nul`))
	r := mk3Apply(t, dbPath)
	got := mk3Q(t, dbPath, `SELECT hex(CAST(note AS BLOB)) FROM nul`)
	want := fmt.Sprintf("%X", "/home/USER/a\x00mid\x00/home/USER/b")
	t.Logf("FACT hex got=%s", got)
	if r.code != exitOK || got != want || r.holdName {
		t.Errorf("NUL value: exit %d holds=%v got %s want %s", r.code, r.holdName, got, want)
	}
}

func TestMaskR3NonUTF8Text(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	hexName := fmt.Sprintf("%X", mk3Home)
	if err := mk3Raw(t, dbPath, `CREATE TABLE bad(note TEXT, b BLOB)`,
		`INSERT INTO bad VALUES (CAST(X'FFFE20`+hexName+`2F6E20C3' AS TEXT), X'00FF')`); err != nil {
		t.Fatal(err)
	}
	t.Logf("FACT seeded typeof=%s hex=%s", mk3Q(t, dbPath, `SELECT typeof(note) FROM bad`), mk3Q(t, dbPath, `SELECT hex(note) FROM bad`))
	r := mk3Apply(t, dbPath)
	got := mk3Q(t, dbPath, `SELECT typeof(note)||':'||hex(CAST(note AS BLOB))||':'||hex(b) FROM bad`)
	want := "text:" + fmt.Sprintf("%X", "\xff\xfe /home/USER/n \xc3") + ":00FF"
	t.Logf("FACT got=%s", got)
	if r.code != exitOK || got != want {
		t.Errorf("non-UTF-8 text: exit %d got %s want %s", r.code, got, want)
	}
}

func TestMaskR3BlobWithName(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE TABLE bl(b BLOB)`, `INSERT INTO bl VALUES (CAST('`+mk3Home+`/b' AS BLOB))`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	if r.code != exitUsage || r.changed {
		t.Errorf("blob holding the name: want refusal, file unchanged; got exit %d changed=%v", r.code, r.changed)
	}
}

// --- identity / identifiers ----------------------------------------------

func TestMaskR3WithoutRowid(t *testing.T) {
	for name, ddl := range map[string]string{
		"plain":      `CREATE TABLE wr(k TEXT PRIMARY KEY, note TEXT) WITHOUT ROWID`,
		"whitespace": "CREATE TABLE wr(k TEXT PRIMARY KEY, note TEXT) WITHOUT\n\t ROWID",
		"comment":    "CREATE TABLE wr(k TEXT PRIMARY KEY, note TEXT) WITHOUT/*x*/ROWID",
		"rowidcol":   "CREATE TABLE wr(rowid TEXT PRIMARY KEY, note TEXT) WITHOUT/**/ROWID",
	} {
		t.Run(name, func(t *testing.T) {
			dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			if err := mk3Raw(t, dbPath, ddl, `INSERT INTO wr VALUES ('k1','`+mk3Home+`/w')`); err != nil {
				t.Fatal(err)
			}
			r := mk3Apply(t, dbPath)
			mk3Refused(t, r, "WITHOUT ROWID holding the name")
			if !strings.Contains(r.out, "WITHOUT ROWID table(s)") || !strings.Contains(r.out, "wr") {
				t.Errorf("the refusal must name the table and say why: %q", r.out)
			}
		})
	}
}

// A normal table whose schema text mentions the phrase (comment) — false refusal?
func TestMaskR3WithoutRowidPhraseInComment(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, "CREATE TABLE cm(note TEXT -- this is not a WITHOUT ROWID table\n)",
		`INSERT INTO cm VALUES ('plain')`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	if r.code != exitOK || r.holdName {
		t.Errorf("a comment mentioning WITHOUT ROWID refused the run: exit %d out=%q", r.code, r.out)
	}
}

// R6: a WITHOUT ROWID table is refused even when it holds no name: its rows have
// no row id the verb could address or track.
func TestMaskR3WithoutRowidTableWithoutTheName(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE TABLE wr(k TEXT PRIMARY KEY, note TEXT) WITHOUT ROWID`,
		`INSERT INTO wr VALUES ('k1','plain')`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	mk3Refused(t, r, "a WITHOUT ROWID table that holds no name")
	if got := mk3Q(t, dbPath, `SELECT note FROM wr`); got != "plain" {
		t.Errorf("WITHOUT ROWID table changed: %q", got)
	}
}

func TestMaskR3OddIdentifiers(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath,
		`CREATE TABLE "we""ird tbl"("ro""wid" INTEGER, "Rowid" INTEGER, "nöte col" TEXT, [br]acket TEXT)`,
		`INSERT INTO "we""ird tbl" VALUES (1, 1, '`+mk3Home+`/1', 'keep1')`,
		`INSERT INTO "we""ird tbl" VALUES (1, 1, 'keep2', '`+mk3Home+`/2')`,
		`CREATE TABLE "ÄÖ table"("_ROWID_" TEXT, note TEXT)`,
		`INSERT INTO "ÄÖ table" VALUES ('x', '`+mk3Home+`/3')`, `INSERT INTO "ÄÖ table" VALUES ('x', 'keep3')`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	got := mk3Q(t, dbPath, `SELECT group_concat("nöte col"||'|'||[br], ';') FROM "we""ird tbl"`) + " / " +
		mk3Q(t, dbPath, `SELECT group_concat(note, ';') FROM "ÄÖ table"`)
	t.Logf("FACT %s", got)
	if r.code != exitOK || got != "/home/USER/1|keep1;keep2|/home/USER/2 / /home/USER/3;keep3" {
		t.Errorf("odd identifiers: exit %d got %q", r.code, got)
	}
}

// --- R2-4 (owed) -------------------------------------------------------------

func TestMaskR3PreexistingViolationLongAndTab(t *testing.T) {
	root := mk3Home + "/co"
	for name, ev := range map[string]string{
		"long": root + "/docs/" + strings.Repeat("m", 130) + ".txt",
		"tab":  "see\t" + root + "/docs/missing.txt",
	} {
		t.Run(name, func(t *testing.T) {
			dbPath := seedEveryFamily(t, "ev")
			maskExec(t, dbPath, `UPDATE item_history SET evidence_path=? WHERE atm_id='WIT-914' AND event_type='Obsolete'`, ev)
			r := mk3Apply(t, dbPath, "--repo-root", root)
			// R2-4: the violation is old; masking its text does not make it new.
			if r.code != exitOK || r.holdName {
				t.Errorf("a pre-existing violation was read as new: exit %d holds=%v out=%q", r.code, r.holdName, r.out)
			}
		})
	}
}

func TestMaskR3MetaStampShadowedRowid(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	old := "2000-01-01 00:00:00"
	if err := mk3Raw(t, dbPath,
		`ALTER TABLE meta ADD COLUMN rowid TEXT`,
		`INSERT INTO meta(key,value,last_modified) VALUES('r3_other','plain', '`+old+`')`,
		`UPDATE meta SET last_modified='`+old+`' WHERE key='mask_probe'`,
		`UPDATE meta SET rowid=(SELECT _rowid_ FROM meta WHERE key='mask_probe') WHERE key='r3_other'`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	probe := mk3Q(t, dbPath, `SELECT last_modified FROM meta WHERE key='mask_probe'`)
	other := mk3Q(t, dbPath, `SELECT last_modified FROM meta WHERE key='r3_other'`)
	t.Logf("FACT exit=%d mask_probe.last_modified=%q r3_other.last_modified=%q", r.code, probe, other)
	if r.code != exitOK {
		t.Fatalf("want exit 0, got %d", r.code)
	}
	if other != old {
		t.Errorf("unrelated meta row re-stamped: %q", other)
	}
	if probe == old {
		t.Errorf("masked meta row not stamped")
	}
}

// ---- unit level: each defence is pinned on its own (a mutant that removes one
// of two overlapping defences must not hide behind the other) -------------------

// mk3Tx opens one write transaction on a copy of the tracker the way the verb does.
func mk3Tx(t *testing.T, dbPath string) *sql.Tx {
	t.Helper()
	db, err := sql.Open("sqlite3", dbPath+"?_foreign_keys=on&_txlock=immediate")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	tx, err := db.Begin()
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { tx.Rollback() })
	return tx
}

func mk3Count(t *testing.T, tx *sql.Tx, q string) int {
	t.Helper()
	var n int
	if err := tx.QueryRow(q).Scan(&n); err != nil {
		t.Fatal(err)
	}
	return n
}

// R3-1 at the write: OR ABORT. With a plain UPDATE the REPLACE deletes the other
// row and RowsAffected still says 1.
func TestMaskR3WriteCellRefusesAConflictInsteadOfReplacing(t *testing.T) {
	dbPath := newTestDB(t)
	maskExec(t, dbPath, `CREATE TABLE rep(k TEXT UNIQUE ON CONFLICT REPLACE, note TEXT)`)
	maskExec(t, dbPath, `INSERT INTO rep VALUES (?, 'named')`, mk3Home+"/x")
	maskExec(t, dbPath, `INSERT INTO rep VALUES ('/home/USER/x', 'keep me')`)
	tx := mk3Tx(t, dbPath)
	err := writeCell(tx, maskChange{"rep", "k", "", mk3Home + "/x", "/home/USER/x", 1, "rowid"})
	if err == nil {
		t.Fatalf("a colliding write was accepted")
	}
	if n := mk3Count(t, tx, `SELECT count(*) FROM rep`); n != 2 {
		t.Fatalf("the colliding write removed a row: %d left", n)
	}
}

// R3-3 (X5, X6): the read-back compares the VALUE, exactly, and the storage class.
// A trigger (refused by the verb, so created here inside the transaction) changes
// the stored text after the write.
func TestMaskR3WriteCellReadBackComparesTheValue(t *testing.T) {
	for name, trg := range map[string]string{
		"case":    `UPDATE extra SET note=upper(NEW.note) WHERE rowid=NEW.rowid`,
		"restore": `UPDATE extra SET note=OLD.note WHERE rowid=NEW.rowid`,
		"suffix":  `UPDATE extra SET note=NEW.note||'x' WHERE rowid=NEW.rowid`,
	} {
		t.Run(name, func(t *testing.T) {
			dbPath := newTestDB(t)
			maskExec(t, dbPath, `CREATE TABLE extra(note TEXT)`)
			maskExec(t, dbPath, `INSERT INTO extra VALUES (?)`, mk3Home+"/n")
			tx := mk3Tx(t, dbPath)
			if _, err := tx.Exec(`CREATE TRIGGER t1 AFTER UPDATE OF note ON extra BEGIN ` + trg + `; END`); err != nil {
				t.Fatal(err)
			}
			if err := writeCell(tx, maskChange{"extra", "note", "", mk3Home + "/n", "/home/USER/n", 1, "rowid"}); err == nil {
				t.Fatalf("a stored value that differs from the planned one was accepted")
			}
		})
	}
	// control: no trigger, the same call is accepted.
	dbPath := newTestDB(t)
	maskExec(t, dbPath, `CREATE TABLE extra(note TEXT)`)
	maskExec(t, dbPath, `INSERT INTO extra VALUES (?)`, mk3Home+"/n")
	if err := writeCell(mk3Tx(t, dbPath), maskChange{"extra", "note", "", mk3Home + "/n", "/home/USER/n", 1, "rowid"}); err != nil {
		t.Fatalf("control refused: %v", err)
	}
}

// R3-1, R6: the final-state comparison on its own, without OR ABORT in the way:
// nothing the plan does not name may differ, planned cells included.
func TestMaskR3SnapshotSeesWhatTheCellWritesMayNotChange(t *testing.T) {
	setup := func(t *testing.T) *sql.Tx {
		dbPath := newTestDB(t)
		maskExec(t, dbPath, `CREATE TABLE a(k TEXT, v TEXT, w TEXT)`)
		maskExec(t, dbPath, `INSERT INTO a VALUES ('k1','v1','w1'),('k2','v2','w2')`)
		return mk3Tx(t, dbPath)
	}
	for name, stmt := range map[string]string{
		"delete other row":                         `DELETE FROM a WHERE rowid=2`,
		"change unplanned cell":                    `UPDATE a SET w='x' WHERE rowid=1`,
		"change another row":                       `UPDATE a SET v='x' WHERE rowid=2`,
		"insert a row":                             `INSERT INTO a VALUES ('n','n','n')`,
		"change a null to empty":                   `UPDATE a SET w='' WHERE rowid=1`,
		"change the planned cell to another value": `UPDATE a SET v='not the masked value' WHERE rowid=1`,
	} {
		t.Run(name, func(t *testing.T) {
			tx := setup(t)
			before, err := snapshotCells(tx)
			if err != nil {
				t.Fatal(err)
			}
			exp, err := expectedFinalState(before, []maskChange{{"a", "v", "", "v1", "masked", 1, "rowid"}}, nil, historyInfo{}, nil, "2026-01-01 00:00:00")
			if err != nil {
				t.Fatal(err)
			}
			if _, err := tx.Exec(`UPDATE a SET v='masked' WHERE rowid=1`); err != nil {
				t.Fatal(err)
			}
			if _, err := tx.Exec(stmt); err != nil {
				t.Fatal(err)
			}
			after, err := snapshotCells(tx)
			if err != nil {
				t.Fatal(err)
			}
			if verifyFinalState(exp, after) == nil {
				t.Fatalf("%s was not seen", name)
			}
		})
	}
	// a planned cell that was never written is not the expected final state.
	{
		tx := setup(t)
		before, _ := snapshotCells(tx)
		exp, err := expectedFinalState(before, []maskChange{{"a", "v", "", "v1", "masked", 1, "rowid"}}, nil, historyInfo{}, nil, "2026-01-01 00:00:00")
		if err != nil {
			t.Fatal(err)
		}
		after, _ := snapshotCells(tx)
		if verifyFinalState(exp, after) == nil {
			t.Errorf("a planned cell that was never written was accepted")
		}
	}
	// control: exactly the planned write is the expected final state.
	tx := setup(t)
	before, _ := snapshotCells(tx)
	exp, err := expectedFinalState(before, []maskChange{{"a", "v", "", "v1", "masked", 1, "rowid"}}, nil, historyInfo{}, nil, "2026-01-01 00:00:00")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := tx.Exec(`UPDATE a SET v='masked' WHERE rowid=1`); err != nil {
		t.Fatal(err)
	}
	after, _ := snapshotCells(tx)
	if err := verifyFinalState(exp, after); err != nil {
		t.Fatalf("the planned change was reported: %v", err)
	}
	for _, k := range []cellKey{{"a", "1", "v"}, {"a", "2", "w"}} {
		if _, ok := before.cells[k]; !ok {
			t.Fatalf("snapshot has no cell %v", k)
		}
	}
	// a table the snapshot cannot key is an error, never a skip.
	maskExecTx := func(q string) {
		if _, err := tx.Exec(q); err != nil {
			t.Fatal(err)
		}
	}
	maskExecTx(`CREATE TABLE wr(k TEXT PRIMARY KEY, v TEXT) WITHOUT ROWID`)
	if _, err := snapshotCells(tx); err == nil {
		t.Errorf("a WITHOUT ROWID table was skipped by the snapshot")
	}
}

// R3-2: the trigger refusal on its own, at the verb level, even when the trigger
// would do no harm to this plan.
func TestMaskR3AnyTriggerRefusesTheRun(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if err := mk3Raw(t, dbPath, `CREATE TABLE zz(a TEXT)`,
		`CREATE TRIGGER harmless AFTER INSERT ON zz BEGIN SELECT 1; END`); err != nil {
		t.Fatal(err)
	}
	r := mk3Apply(t, dbPath)
	mk3Refused(t, r, "a database with a trigger")
	if !strings.Contains(r.out, "harmless") {
		t.Errorf("the refusal must name the trigger: %q", r.out)
	}
}

// R3-4(a): the schema decides WITHOUT ROWID, not a text search; the table list
// says which table is which.
func TestMaskR3ListTablesReadsTheSchemaNotTheText(t *testing.T) {
	dbPath := newTestDB(t)
	maskExec(t, dbPath, "CREATE TABLE cm(note TEXT -- WITHOUT ROWID in a comment\n)")
	maskExec(t, dbPath, `CREATE TABLE wr(k TEXT PRIMARY KEY) WITHOUT ROWID`)
	tx := mk3Tx(t, dbPath)
	tables, err := listTables(tx)
	if err != nil {
		t.Fatal(err)
	}
	got := map[string]bool{}
	for _, tb := range tables {
		got[tb.name] = tb.noRowid
	}
	if v, ok := got["cm"]; !ok || v {
		t.Errorf("cm: present=%v noRowid=%v", ok, v)
	}
	if v, ok := got["wr"]; !ok || !v {
		t.Errorf("wr: present=%v noRowid=%v", ok, v)
	}
}

// R3-1: the invariant is wired into the run: an unplanned change made after the
// cell writes (here by the test seam, standing in for any path the other
// defences miss) refuses the run and leaves the file untouched.
func TestMaskR3UnplannedChangeAfterTheCellWritesRefusesTheRun(t *testing.T) {
	for name, stmt := range map[string]string{
		"delete": `DELETE FROM keepers WHERE k=2`,
		"change": `UPDATE keepers SET v='changed' WHERE k=1`,
		"add":    `INSERT INTO keepers VALUES (3,'new')`,
	} {
		t.Run(name, func(t *testing.T) {
			dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			if err := mk3Raw(t, dbPath, `CREATE TABLE keepers(k INTEGER PRIMARY KEY, v TEXT)`,
				`INSERT INTO keepers VALUES (1,'a'),(2,'b')`); err != nil {
				t.Fatal(err)
			}
			maskAfterCellWrites = func(tx *sql.Tx) {
				if _, err := tx.Exec(stmt); err != nil {
					t.Error(err)
				}
			}
			defer func() { maskAfterCellWrites = nil }()
			mk3Refused(t, mk3Apply(t, dbPath), "an unplanned "+name)
		})
	}
}

// R2-4: a violation about a history row is named by item and history id; a new
// history id is new, the same id with another quoted path is not.
func TestMaskR3NewViolationsAreNamedByItemAndHistoryID(t *testing.T) {
	nameRE := regexp.MustCompile("(?i)" + fakeAccount)
	v := func(item string, id int, path string) string {
		return fmt.Sprintf("%s: closure evidence_path does not resolve (missing) — history id=%d, event=Obsolete, on=Fixed: %q (§11.4.5)", item, id, path)
	}
	before := []string{v("WIT-1", 4, "/home/"+fakeAccount+"/co/"+strings.Repeat("m", 130))}
	if got := newViolations(before, []string{v("WIT-1", 4, "docs/"+strings.Repeat("m", 130))}, nameRE, []string{"/home/" + fakeAccount + "/co"}); len(got) != 0 {
		t.Errorf("same item and history id read as new: %v", got)
	}
	if got := newViolations(before, []string{v("WIT-1", 5, "x")}, nameRE, nil); len(got) != 1 {
		t.Errorf("a new history id was not seen: %v", got)
	}
	if got := newViolations(before, []string{v("WIT-2", 4, "x")}, nameRE, nil); len(got) != 1 {
		t.Errorf("a new item was not seen: %v", got)
	}
	if got := newViolations(before, append([]string{v("WIT-1", 4, "x")}, v("WIT-1", 4, "y")), nameRE, nil); len(got) != 1 {
		t.Errorf("a second violation of the same history row was swallowed: %v", got)
	}
}
