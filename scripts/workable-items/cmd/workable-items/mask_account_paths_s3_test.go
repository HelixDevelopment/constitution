// CON-584 structural round 4 (review round S3 of the structural-v2 line): the
// reviewer's probes PX1, PX2, PX3, PX3b, PX5 and killer K-N1 (review mask_s3,
// ev/tools/zz_s3_probe_test.go, zz_s3_killers_test.go) adopted as tests
// (§11.4.276(D)), plus the tests the structural fix needs: the post-commit stages
// (one error site, one test per stage), the b-tree gate at the sizes it claims
// (local payload thresholds, overflow chains, index keys, free and unreachable
// pages, every cell type) and the record rebuild. Layouts are chosen from the
// payload arithmetic stated at each test. Only synthetic databases.
package main

import (
	"bytes"
	"context"
	"database/sql"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

func s3Copy(t *testing.T, src string, withWal bool) string {
	t.Helper()
	dst := filepath.Join(t.TempDir(), "cp.db")
	b, err := os.ReadFile(src)
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(dst, b, 0o600); err != nil {
		t.Fatal(err)
	}
	if withWal {
		if w, err := os.ReadFile(src + "-wal"); err == nil {
			if err := os.WriteFile(dst+"-wal", w, 0o600); err != nil {
				t.Fatal(err)
			}
		}
	}
	return dst
}

// s3Hidden restores a table's original declaration on a COPY and counts the rows
// whose column holds the name: the control that proves the file still carries it.
func s3Hidden(t *testing.T, dbPath, table, restoreSQL, col string) string {
	t.Helper()
	cp := s3Copy(t, dbPath, true)
	s2Conn(t, cp, `PRAGMA writable_schema=ON`, `UPDATE sqlite_master SET sql='`+restoreSQL+`' WHERE name='`+table+`'`)
	return mk3Q(t, cp, `SELECT count(*) FROM `+table+` WHERE instr(lower(`+col+`), '`+fakeAccount+`') > 0`)
}

func s3Contiguous(t *testing.T, p string) bool {
	t.Helper()
	b, _ := os.ReadFile(p)
	w, _ := os.ReadFile(p + "-wal")
	re := maskNameRE(fakeAccount)
	return maskBytesHold(b, re) || maskBytesHold(w, re)
}

// s3Clean makes the seed's own cells clean first, so the only copy of the name is
// the one the test plants.
func s3Clean(t *testing.T) string {
	t.Helper()
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	if _, code := s2Apply(t, dbPath); code != exitOK {
		t.Fatalf("control run exit %d", code)
	}
	return dbPath
}

func s3Planted(pad, tail int) string {
	return strings.Repeat("q", pad) + "/home/" + fakeAccount + "/" + strings.Repeat("z", tail)
}

// S3-1 (PX1, PX2): a record field no declared column reads. The declaration was
// narrowed (PX1) or the stored column re-declared VIRTUAL (PX2) after the row was
// written; integrity_check says ok, VACUUM copies the record as it is. The verb now
// rebuilds every record from its declared columns first, so the field is gone:
// whatever the layout, a success line must mean that the file, with the wider
// declaration restored on a copy, no longer carries the name. Pads 470 and 474
// split the name over a page boundary (the raw search is blind there, and the
// decoded check never read the field); 466 keeps it contiguous.
func TestMaskS3ExtraRecordFieldIsRebuiltAway(t *testing.T) {
	for _, tc := range []struct{ name, edited string }{
		{"PX1-narrowed", `CREATE TABLE zz_e(a TEXT)`},
		{"PX2-virtual", `CREATE TABLE zz_e(a TEXT, b TEXT AS (''k'') VIRTUAL)`},
	} {
		for _, pad := range []int{466, 470, 474} {
			dbPath := s3Clean(t)
			s2Conn(t, dbPath, `CREATE TABLE zz_e(a TEXT, b TEXT)`, `INSERT INTO zz_e VALUES ('x', '`+s3Planted(pad, 3600)+`')`)
			s2Conn(t, dbPath, `PRAGMA writable_schema=ON`, `UPDATE sqlite_master SET sql='`+tc.edited+`' WHERE name='zz_e'`)
			if ic := mk3Q(t, dbPath, `PRAGMA integrity_check`); ic != "ok" {
				t.Fatalf("%s pad %d: control: integrity_check %q", tc.name, pad, ic)
			}
			if h := s3Hidden(t, dbPath, "zz_e", `CREATE TABLE zz_e(a TEXT, b TEXT)`, "b"); h != "1" {
				t.Fatalf("%s pad %d: control: the field is not carried before the run (%s)", tc.name, pad, h)
			}
			r := mk3Apply(t, dbPath)
			after := s3Hidden(t, dbPath, "zz_e", `CREATE TABLE zz_e(a TEXT, b TEXT)`, "b")
			if r.code != exitOK || !strings.Contains(r.out, s1Success) || after != "0" || s3Contiguous(t, dbPath) {
				t.Errorf("%s pad %d: exit %d, success=%v, fieldStillInFile=%s, contiguous=%v; want exit 0, success, 0, false",
					tc.name, pad, r.code, strings.Contains(r.out, s1Success), after, s3Contiguous(t, dbPath))
			}
		}
	}
}

// The same two shapes on a database that still has cells to mask (the changes>0 path
// of the verb, which rebuilds the records in the masking transaction): the seed is not
// cleaned first, so the record rebuild in that path is what removes the field.
func TestMaskS3ExtraRecordFieldIsRebuiltAwayWithCellsToMask(t *testing.T) {
	for _, pad := range []int{470, 474} {
		dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
		s2Conn(t, dbPath, `CREATE TABLE zz_e(a TEXT, b TEXT)`, `INSERT INTO zz_e VALUES ('x', '`+s3Planted(pad, 3600)+`')`)
		s2Conn(t, dbPath, `PRAGMA writable_schema=ON`, `UPDATE sqlite_master SET sql='CREATE TABLE zz_e(a TEXT)' WHERE name='zz_e'`)
		r := mk3Apply(t, dbPath)
		after := s3Hidden(t, dbPath, "zz_e", `CREATE TABLE zz_e(a TEXT, b TEXT)`, "b")
		if r.code != exitOK || !strings.Contains(r.out, "rewritten in one transaction") || after != "0" || s3Contiguous(t, dbPath) {
			t.Errorf("pad %d: exit %d, fieldStillInFile=%s, contiguous=%v; want exit 0 after masking, 0, false", pad, r.code, after, s3Contiguous(t, dbPath))
		}
	}
}

// The b-tree gate alone (the record rebuild is not in its way): the same files,
// with the rebuild undone by the seam, end in exit 4 naming the gate at the split
// layouts where neither the raw search nor the decoded check can see the field.
func TestMaskS3BtreeGateAloneCatchesTheUndeclaredField(t *testing.T) {
	for _, pad := range []int{470, 474} {
		dbPath := s3Clean(t)
		s2Conn(t, dbPath, `CREATE TABLE zz_e(a TEXT, b TEXT)`, `INSERT INTO zz_e VALUES ('x', '`+s3Planted(pad, 3600)+`')`)
		s2Conn(t, dbPath, `PRAGMA writable_schema=ON`, `UPDATE sqlite_master SET sql='CREATE TABLE zz_e(a TEXT)' WHERE name='zz_e'`)
		s2Conn(t, dbPath, `PRAGMA wal_checkpoint(TRUNCATE)`)
		pre := s3Copy(t, dbPath, false)
		if s3Contiguous(t, pre) {
			t.Fatalf("pad %d: control: the name is contiguous in the prepared file", pad)
		}
		// The rebuilt file is replaced by the prepared one right before the raw search.
		maskAfterRebuild = func(p string) {
			b, err := os.ReadFile(pre)
			if err != nil {
				t.Error(err)
				return
			}
			if err := os.WriteFile(p, b, 0o600); err != nil {
				t.Error(err)
			}
			_ = os.Remove(p + "-wal")
		}
		out, code := s2Apply(t, dbPath)
		maskAfterRebuild = nil
		if code != exitMaskResidue || !strings.Contains(out, "btree-gate") {
			t.Errorf("pad %d: exit %d, want %d naming btree-gate: %q", pad, code, exitMaskResidue, strings.ReplaceAll(out, fakeAccount, "<U>"))
		}
	}
}

// S3-2: another connection holds the file. With only an idle connection (no
// transaction) the checkpoint completes, the main file is the rebuilt one and the
// verb says so; with a reader that holds a snapshot the checkpoint cannot complete
// and the verb must say exit 4 naming the cause. In neither case may it exit 0
// while the main file alone still holds the name. Pads 470 and 474 split the name.
func TestMaskS3SecondConnectionIdleThenReaderWithSnapshot(t *testing.T) {
	for _, pad := range []int{470, 474} {
		for _, snapshot := range []bool{false, true} {
			dbPath := s3Clean(t)
			s2Conn(t, dbPath, `CREATE TABLE zz_w(a TEXT, b TEXT)`, `INSERT INTO zz_w VALUES ('x', '`+s3Planted(pad, 3600)+`')`, `PRAGMA wal_checkpoint(TRUNCATE)`)
			other, err := sql.Open("sqlite3", dbPath)
			if err != nil {
				t.Fatal(err)
			}
			other.SetMaxOpenConns(1)
			ctx := context.Background()
			c, err := other.Conn(ctx)
			if err != nil {
				t.Fatal(err)
			}
			var tx *sql.Tx
			if snapshot {
				if tx, err = c.BeginTx(ctx, nil); err != nil {
					t.Fatal(err)
				}
				var n int
				if err := tx.QueryRow(`SELECT count(*) FROM sqlite_master`).Scan(&n); err != nil {
					t.Fatal(err)
				}
			} else {
				c.Close() // an idle connection must not stop the checkpoint; reopen as plain idle
				if c, err = other.Conn(ctx); err != nil {
					t.Fatal(err)
				}
				var n int
				if err := c.QueryRowContext(ctx, `SELECT count(*) FROM sqlite_master`).Scan(&n); err != nil {
					t.Fatal(err)
				}
			}
			r := mk3Apply(t, dbPath)
			walSize := int64(0)
			if fi, werr := os.Stat(dbPath + "-wal"); werr == nil {
				walSize = fi.Size()
			}
			mainAlone := mk3Q(t, s3Copy(t, dbPath, false), `SELECT count(*) FROM zz_w WHERE instr(lower(b),'`+fakeAccount+`')>0`)
			if tx != nil {
				tx.Rollback()
			}
			c.Close()
			other.Close()
			if snapshot {
				if r.code != exitMaskResidue || !strings.Contains(r.out, "another connection") || strings.Contains(r.out, s1Success) {
					t.Errorf("pad %d with a snapshot reader: exit %d, want %d naming the other connection: %q", pad, r.code, exitMaskResidue, strings.ReplaceAll(r.out, fakeAccount, "<U>"))
				}
			} else if walSize > 0 {
				// TRUNCATE (not PASSIVE) empties the -wal: no old page lingers beside the file
				t.Errorf("pad %d idle second connection: the -wal still holds %d bytes after the run", pad, walSize)
			} else if r.code != exitOK || !strings.Contains(r.out, s1Success) || mainAlone != "0" {
				t.Errorf("pad %d idle second connection: exit %d, main file alone holds the name=%s, want exit 0 and 0", pad, r.code, mainAlone)
			}
			if r.code == exitOK && mainAlone != "0" {
				t.Errorf("pad %d: exit 0 while the main file alone still holds the name", pad)
			}
		}
	}
}

// S3-2 across processes: python's sqlite3 module holds the file open (one read, no
// transaction) during the run.
func TestMaskS3OtherProcessHoldsTheFile(t *testing.T) {
	if _, err := exec.LookPath("python3"); err != nil {
		t.Skip("python3 not found: no second process to hold the file (honest SKIP)")
	}
	for _, pad := range []int{470, 474} {
		dbPath := s3Clean(t)
		s2Conn(t, dbPath, `CREATE TABLE zz_w(a TEXT, b TEXT)`, `INSERT INTO zz_w VALUES ('x', '`+s3Planted(pad, 3600)+`')`, `PRAGMA wal_checkpoint(TRUNCATE)`)
		holder := exec.Command("python3", "-I", "-c", `import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
c.execute("select count(*) from sqlite_master").fetchall()
print("ready", flush=True)
sys.stdin.read()
c.close()`, dbPath)
		stdin, err := holder.StdinPipe()
		if err != nil {
			t.Fatal(err)
		}
		stdout, err := holder.StdoutPipe()
		if err != nil {
			t.Fatal(err)
		}
		if err := holder.Start(); err != nil {
			t.Fatal(err)
		}
		buf := make([]byte, 6)
		if _, err := io.ReadFull(stdout, buf); err != nil || string(buf) != "ready\n" {
			t.Fatalf("holder not ready: %q %v", buf, err)
		}
		r := mk3Apply(t, dbPath)
		mainAlone := mk3Q(t, s3Copy(t, dbPath, false), `SELECT count(*) FROM zz_w WHERE instr(lower(b),'`+fakeAccount+`')>0`)
		stdin.Close()
		_ = holder.Wait()
		if r.code != exitOK || mainAlone != "0" {
			t.Errorf("pad %d: exit %d, main file alone holds the name=%s, want exit 0 and 0", pad, r.code, mainAlone)
		}
	}
}

// S3-3: every stage after the commit answers exit 4 and nothing else, with ONE
// error site. Each stage fails through the seam; with a cell to rewrite (the rewrite
// is committed, so exit 1 "nothing written" would be false) and with none.
func TestMaskS3EveryPostCommitStageIsExitFour(t *testing.T) {
	for _, stage := range []string{"vacuum", "checkpoint", "decoded-check", "close", "raw-search", "btree-gate"} {
		for _, cells := range []bool{true, false} {
			dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			if !cells {
				if _, code := s2Apply(t, dbPath); code != exitOK {
					t.Fatalf("control run exit %d", code)
				}
			}
			maskStageHook = func(s string) error {
				if s == stage {
					return fmt.Errorf("injected failure in %s", s)
				}
				return nil
			}
			out, code := s2Apply(t, dbPath)
			maskStageHook = nil
			rewritten := strings.Contains(out, "rewritten in one transaction")
			if rewritten != cells {
				t.Fatalf("%s cells=%v: precondition: rewritten=%v: %q", stage, cells, rewritten, out)
			}
			if code != exitMaskResidue || !strings.Contains(out, stage+": injected failure") || strings.Contains(out, s1Success) {
				t.Errorf("%s cells=%v: exit %d, want %d naming the stage: %q", stage, cells, code, exitMaskResidue, out)
			}
		}
	}
}

// S3-3 (K-N1): a residue read that cannot run after the commit is exit 4.
func TestMaskS3KN1PostCommitResidueErrorIsExit4(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	maskAfterRebuild = func(p string) {
		if err := os.Rename(p, p+".moved"); err != nil {
			t.Error(err)
		}
	}
	defer func() { maskAfterRebuild = nil }()
	out, code := s2Apply(t, dbPath)
	if !strings.Contains(out, "rewritten in one transaction") {
		t.Fatalf("precondition: the rewrite was not committed: %q", out)
	}
	if code != exitMaskResidue {
		t.Errorf("exit %d, want %d: the rewrite is committed, so exit 1 (nothing written) would be false", code, exitMaskResidue)
	}
}

// A stage that FINDS the name (not an error) is exit 4 too, naming the stage.
func TestMaskS3FoundIsExitFourNamingTheStage(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	maskAfterRebuild = func(p string) {
		b, _ := os.ReadFile(p)
		if err := os.WriteFile(p, append(b, []byte("/home/"+fakeAccount)...), 0o600); err != nil {
			t.Error(err)
		}
	}
	defer func() { maskAfterRebuild = nil }()
	out, code := s2Apply(t, dbPath)
	if code != exitMaskResidue || !strings.Contains(out, "raw-search:") || strings.Contains(out, s1Success) {
		t.Errorf("exit %d: %q", code, out)
	}
}

// S3-4: a TEXT cell whose bytes hold the name in UTF-16 is refused on the dry run
// too, naming the table, and by --apply with nothing written.
func TestMaskS3Utf16TextCellRefusedOnTheDryRun(t *testing.T) {
	for _, tc := range []struct {
		name string
		blob []byte
	}{
		{"le", s1Utf16(fakeAccount, false, 0)},
		{"be-odd", s1Utf16(fakeAccount, true, 1)},
	} {
		dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
		if err := mk3Raw(t, dbPath, `CREATE TABLE zz_t16(c TEXT)`, fmt.Sprintf(`INSERT INTO zz_t16 VALUES (CAST(X'%x' AS TEXT))`, tc.blob)); err != nil {
			t.Fatal(err)
		}
		if typ := mk3Q(t, dbPath, `SELECT typeof(c) FROM zz_t16`); typ != "text" {
			t.Fatalf("%s: control: the cell is %s", tc.name, typ)
		}
		before, _ := os.ReadFile(dbPath)
		dry, dcode := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
		if dcode != exitUsage || !strings.Contains(dry, "zz_t16") || !strings.Contains(dry, "UTF-16") {
			t.Errorf("%s dry run: exit %d, want %d naming zz_t16: %q", tc.name, dcode, exitUsage, dry)
		}
		r := mk3Apply(t, dbPath)
		mk3Refused(t, r, "a UTF-16 text cell "+tc.name)
		if after, _ := os.ReadFile(dbPath); !bytes.Equal(before, after) {
			t.Errorf("%s: the file changed", tc.name)
		}
	}
	// A cell that holds the name in UTF-8 AND in UTF-16 is refused too: the UTF-8
	// part would be rewritten and the other left behind.
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	both := "/home/" + fakeAccount + "/x" + string(s1Utf16(fakeAccount, false, 0))
	if err := mk3Raw(t, dbPath, `CREATE TABLE zz_t16(c TEXT)`, fmt.Sprintf(`INSERT INTO zz_t16 VALUES (CAST(X'%x' AS TEXT))`, []byte(both))); err != nil {
		t.Fatal(err)
	}
	if r := mk3Apply(t, dbPath); r.code != exitUsage || r.changed || !strings.Contains(r.out, "UTF-16") {
		t.Errorf("both encodings: exit %d changed=%v: %q", r.code, r.changed, r.out)
	}
}

// The record rebuild refuses a database with a trigger (it would fire), directly:
// planMask refuses one earlier, so this pins the rebuild's own refusal.
func TestMaskS3ReencodeRefusesATrigger(t *testing.T) {
	dbPath := newTestDB(t)
	if err := mk3Raw(t, dbPath, `CREATE TABLE zz_t(a TEXT)`, `CREATE TRIGGER zz_trg AFTER UPDATE ON zz_t BEGIN SELECT 1; END`); err != nil {
		t.Fatal(err)
	}
	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	tx, err := db.Begin()
	if err != nil {
		t.Fatal(err)
	}
	defer tx.Rollback()
	if err := reencodeRecords(tx); err == nil || !strings.Contains(err.Error(), "trigger") {
		t.Errorf("want a refusal naming the trigger, got %v", err)
	}
}

// The record rebuild keeps every row id and every cell (a table with an INTEGER
// PRIMARY KEY, a NOT NULL, a UNIQUE index and a generated column) and re-encodes
// records whose bytes it can see change: a column added with a default is not in
// old records until they are rewritten.
func TestMaskS3ReencodeKeepsRowsAndRewritesRecords(t *testing.T) {
	dbPath := filepath.Join(t.TempDir(), "r.db")
	if err := mk3Raw(t, dbPath, `CREATE TABLE zz_k(id INTEGER PRIMARY KEY, n TEXT NOT NULL UNIQUE, g TEXT AS (n||'!') STORED)`,
		`INSERT INTO zz_k(id,n) VALUES (7,'a'),(9,'b')`, `CREATE INDEX zz_k_g ON zz_k(g)`); err != nil {
		t.Fatal(err)
	}
	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	tx, err := db.Begin()
	if err != nil {
		t.Fatal(err)
	}
	before, err := snapshotCells(tx)
	if err != nil {
		t.Fatal(err)
	}
	if err := reencodeRecords(tx); err != nil {
		t.Fatal(err)
	}
	after, err := snapshotCells(tx)
	if err != nil {
		t.Fatal(err)
	}
	if err := verifyFinalState(before, after); err != nil {
		t.Errorf("the rebuild changed a cell: %v", err)
	}
	var ids string
	if err := tx.QueryRow(`SELECT group_concat(id) FROM zz_k`).Scan(&ids); err != nil || ids != "7,9" {
		t.Errorf("row ids %q %v", ids, err)
	}
	tx.Commit()
}

// --- the b-tree gate ---------------------------------------------------------

// s3Build makes a database file with the given page size and statements and
// returns its bytes (checkpointed, single file).
func s3Build(t *testing.T, pageSize int, stmts ...string) (string, []byte) {
	t.Helper()
	p := filepath.Join(t.TempDir(), "g.db")
	all := []string{fmt.Sprintf(`PRAGMA page_size=%d`, pageSize)}
	all = append(all, stmts...)
	s2Conn(t, p, all...)
	b, err := os.ReadFile(p)
	if err != nil {
		t.Fatal(err)
	}
	return p, b
}

func s3Gate(t *testing.T, b []byte) (string, error) {
	t.Helper()
	return btreeResidue(b, maskNameRE(fakeAccount))
}

// The gate finds the name wherever the payload threshold puts it: a table leaf cell
// keeps U-35 = 4061 bytes locally at page size 4096 (so sizes around it flip between
// a local payload and an overflow chain whose last bytes hold the name); an index
// cell keeps (U-12)*64/255-23 = 1002. Every size is checked with the name at the
// very end of the value, and a clean database of the same shape is not flagged.
func TestMaskS3GateFindsTheNameAtThePayloadThresholds(t *testing.T) {
	tail := "/" + fakeAccount
	for _, tc := range []struct {
		kind           string
		sizeLo, sizeHi int
		stmts          func(v string) []string
	}{
		{"table-leaf", 4056, 4066, func(v string) []string {
			return []string{`CREATE TABLE zz(a TEXT)`, `INSERT INTO zz VALUES ('` + v + `')`}
		}},
		{"index", 996, 1008, func(v string) []string {
			return []string{`CREATE TABLE zz(a TEXT)`, `CREATE INDEX zz_i ON zz(a)`, `INSERT INTO zz VALUES ('` + v + `')`}
		}},
	} {
		for size := tc.sizeLo; size <= tc.sizeHi; size++ {
			v := strings.Repeat("k", size-len(tail)) + tail
			_, b := s3Build(t, 4096, tc.stmts(v)...)
			where, err := s3Gate(t, b)
			if err != nil || where == "" {
				t.Fatalf("%s size %d: found=%q err=%v, want the name found", tc.kind, size, where, err)
			}
			clean := strings.Repeat("k", size)
			_, b = s3Build(t, 4096, tc.stmts(clean)...)
			if where, err := s3Gate(t, b); err != nil || where != "" {
				t.Fatalf("%s size %d clean: found=%q err=%v, want clean", tc.kind, size, where, err)
			}
		}
	}
}

// A value that fills a chain of overflow pages (100 KB, a 25-page chain): the name
// straddles the boundary of two overflow pages at the offsets the arithmetic gives:
// the local part holds 1792 bytes (incl. the 4-byte record header), then 4092 per page; the sweep
// moves the name over consecutive offsets around the first boundary. At least one
// offset must be invisible to the raw search (the control that the gate adds something).
func TestMaskS3GateReassemblesAcrossOverflowPages(t *testing.T) {
	re := maskNameRE(fakeAccount)
	rawBlind := 0
	// P=100004 (4 header bytes), M=489, K=M+((P-M)%4092)=1792: the value's first 1788 bytes are local.
	for off := 1788 - len(fakeAccount) - 3; off <= 1788+3; off++ {
		v := []byte(strings.Repeat("k", 100000))
		copy(v[off:], fakeAccount)
		_, b := s3Build(t, 4096, `CREATE TABLE zz(a TEXT)`, `INSERT INTO zz VALUES ('`+string(v)+`')`)
		if !maskBytesHold(b, re) {
			rawBlind++
		}
		if where, err := s3Gate(t, b); err != nil || where == "" {
			t.Fatalf("offset %d: found=%q err=%v, want found", off, where, err)
		}
	}
	if rawBlind == 0 {
		t.Errorf("control: the raw search saw the name at every offset; the sweep never straddled a page boundary")
	}
}

// Both byte orders and both offsets of UTF-16 inside a payload, a name in a blob
// field of an index key, and the index interior cells of a deep index (page size
// 512: about 90 entries per level, so 3000 keys make interior cells whose key IS
// the entry). Every key holds the name once, in a different place of the tree.
func TestMaskS3GateReadsInteriorIndexCellsAndEveryEncoding(t *testing.T) {
	for i, blob := range [][]byte{s1Utf16(fakeAccount, false, 0), s1Utf16(fakeAccount, true, 0), s1Utf16(fakeAccount, false, 1), s1Utf16(fakeAccount, true, 1)} {
		_, b := s3Build(t, 4096, `CREATE TABLE zz(a BLOB)`, fmt.Sprintf(`INSERT INTO zz VALUES (X'%x')`, blob))
		if where, err := s3Gate(t, b); err != nil || where == "" {
			t.Errorf("encoding %d: found=%q err=%v", i, where, err)
		}
	}
	// Interior index cells: 4000 distinct keys of one length over a 512-byte page, so
	// the tree shape does not depend on what the keys say. Learn which keys the
	// interior pages hold, then rebuild with the name written into the tail of one of
	// them: it is then in an interior cell and nowhere else.
	deep := func(planted int) []string {
		key := `printf('key%05d-xxxxxxxxxxxxxxxxxxxx', n)`
		if planted > 0 {
			key = `CASE WHEN n=` + fmt.Sprint(planted) + ` THEN substr(` + key + `,1,29-` + fmt.Sprint(len(fakeAccount)) + `)||'` + fakeAccount + `' ELSE ` + key + ` END`
		}
		return []string{`CREATE TABLE zz(a TEXT)`, `CREATE INDEX zz_i ON zz(a)`,
			`WITH RECURSIVE s(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM s WHERE n<4000) INSERT INTO zz SELECT ` + key + ` FROM s`}
	}
	_, b := s3Build(t, 512, deep(0)...)
	if where, err := s3Gate(t, b); err != nil || where != "" {
		t.Fatalf("clean deep index: found=%q err=%v", where, err)
	}
	interior := s3InteriorIndexKeys(t, b)
	if len(interior) < 20 {
		t.Fatalf("control: only %d interior index cells in the fixture", len(interior))
	}
	for _, key := range []string{interior[0], interior[len(interior)/2], interior[len(interior)-1]} {
		n, _ := strconv.Atoi(key[3:8])
		_, nb := s3Build(t, 512, deep(n)...)
		s3ScrubTableLeaves(nb)
		if !s3NameInInteriorIndexPage(nb) {
			t.Fatalf("control: key %d is not in an interior index page in the rebuilt file", n)
		}
		if where, err := s3Gate(t, nb); err != nil || where == "" {
			t.Errorf("name in the key of an interior index cell (key %d): found=%q err=%v", n, where, err)
		}
	}
}

// s3ScrubTableLeaves overwrites the name with filler in every table-leaf page, so the
// table row that carries the same text as the index key no longer holds it: the
// interior index cell is then the only place of the name in the file.
func s3ScrubTableLeaves(b []byte) {
	ps := int(binary.BigEndian.Uint16(b[16:18]))
	for p := 1; p*ps <= len(b); p++ {
		d := b[(p-1)*ps : p*ps]
		h := 0
		if p == 1 {
			h = 100
		}
		if d[h] != 0x0d {
			continue
		}
		for i := 0; i+len(fakeAccount) <= len(d); i++ {
			if string(d[i:i+len(fakeAccount)]) == fakeAccount {
				copy(d[i:], strings.Repeat("k", len(fakeAccount)))
			}
		}
	}
}

func s3NameInInteriorIndexPage(b []byte) bool {
	ps := int(binary.BigEndian.Uint16(b[16:18]))
	for p := 1; p*ps <= len(b); p++ {
		d := b[(p-1)*ps : p*ps]
		h := 0
		if p == 1 {
			h = 100
		}
		if d[h] == 0x02 && bytes.Contains(d, []byte(fakeAccount)) {
			return true
		}
	}
	return false
}

// s3InteriorIndexKeys lists the keys held by index-interior cells of the file.
func s3InteriorIndexKeys(t *testing.T, b []byte) []string {
	t.Helper()
	ps := int(binary.BigEndian.Uint16(b[16:18]))
	var keys []string
	re := regexp.MustCompile(`key\d{5}-x{20}`)
	for p := 1; p*ps <= len(b); p++ {
		d := b[(p-1)*ps : p*ps]
		h := 0
		if p == 1 {
			h = 100
		}
		if d[h] != 0x02 {
			continue
		}
		n := int(binary.BigEndian.Uint16(d[h+3:]))
		for i := 0; i < n; i++ {
			off := int(binary.BigEndian.Uint16(d[h+12+2*i:]))
			if m := re.Find(d[off:]); m != nil {
				keys = append(keys, string(m))
			}
		}
	}
	return keys
}

// Pages nobody reads are a reason not to certify the file: a free page (the header
// count), and a page no tree reaches (the header count forged to 0).
func TestMaskS3GateRefusesFreeAndUnreachablePages(t *testing.T) {
	stmts := []string{`CREATE TABLE zz(a TEXT)`, `INSERT INTO zz VALUES ('` + strings.Repeat("k", 20000) + `')`, `DELETE FROM zz`}
	_, b := s3Build(t, 4096, stmts...)
	if n := binary.BigEndian.Uint32(b[36:40]); n == 0 {
		t.Fatalf("control: no free page in the fixture")
	}
	where, err := s3Gate(t, b)
	if err != nil || !strings.Contains(where, "free page") {
		t.Errorf("free pages: found=%q err=%v", where, err)
	}
	forged := append([]byte(nil), b...)
	binary.BigEndian.PutUint32(forged[36:40], 0)
	binary.BigEndian.PutUint32(forged[32:36], 0)
	where, err = s3Gate(t, forged)
	if err != nil || !strings.Contains(where, "no b-tree and no overflow chain reaches") {
		t.Errorf("unreachable page: found=%q err=%v", where, err)
	}
}

// Unused bytes inside a reached page are read: the name left in the gap between the
// cell pointer array and the cell content of a leaf page.
func TestMaskS3GateReadsUnusedBytesOfAReachedPage(t *testing.T) {
	_, b := s3Build(t, 4096, `CREATE TABLE zz(a TEXT)`, `INSERT INTO zz VALUES ('x')`)
	if where, err := s3Gate(t, b); err != nil || where != "" {
		t.Fatalf("control: found=%q err=%v", where, err)
	}
	// page 2 is the table's leaf; plant the name in its unused middle
	ps := 4096
	pg := b[ps : 2*ps]
	if pg[0] != 0x0d {
		t.Fatalf("control: page 2 is not a table leaf (%#x)", pg[0])
	}
	copy(pg[1000:], fakeAccount)
	where, err := s3Gate(t, b)
	if err != nil || !strings.Contains(where, "no cell uses") {
		t.Errorf("found=%q err=%v, want the unused bytes named", where, err)
	}
}

// A clean database of every shape the gate walks is not flagged (the golden-FALSE
// side): page sizes 512, 4096 and 65536, auto_vacuum with a pointer map, several
// tables, an index, overflow chains, a rowid-less table, and the file after VACUUM.
func TestMaskS3GateCleanFilesAreNotFlagged(t *testing.T) {
	big := strings.Repeat("c", 70000)
	for _, ps := range []int{512, 4096, 65536} {
		for _, av := range []string{"0", "1", "2"} {
			stmts := []string{`PRAGMA auto_vacuum=` + av, `CREATE TABLE zz(a TEXT, b BLOB)`, `CREATE INDEX zz_i ON zz(a)`,
				`CREATE TABLE zw(k TEXT PRIMARY KEY, v) WITHOUT ROWID`,
				`INSERT INTO zz VALUES ('` + big + `', X'00'), ('small', X'` + strings.Repeat("ab", 3000) + `')`,
				`INSERT INTO zw VALUES ('k', '` + big[:5000] + `')`, `VACUUM`}
			_, b := s3Build(t, ps, stmts...)
			if where, err := s3Gate(t, b); err != nil || where != "" {
				t.Errorf("page %d auto_vacuum %s: found=%q err=%v", ps, av, where, err)
			}
		}
	}
}

// What the gate cannot parse it does not certify.
func TestMaskS3GateRefusesWhatItCannotParse(t *testing.T) {
	_, good := s3Build(t, 4096, `CREATE TABLE zz(a TEXT)`, `INSERT INTO zz VALUES ('x')`)
	for name, mut := range map[string]func([]byte) []byte{
		"not a database": func(b []byte) []byte { return []byte("hello") },
		"bad page size":  func(b []byte) []byte { c := append([]byte(nil), b...); c[16], c[17] = 0, 3; return c },
		"truncated":      func(b []byte) []byte { return append([]byte(nil), b[:len(b)-7]...) },
		"bad page type":  func(b []byte) []byte { c := append([]byte(nil), b...); c[4096] = 0x07; return c },
		"cycle": func(b []byte) []byte {
			c := append([]byte(nil), b...)
			// the schema leaf's first cell names root page 1 again
			binary.BigEndian.PutUint16(c[103:105], 0) // page 1 has no cell
			c[100] = 0x05                             // interior table page whose right pointer is page 1
			binary.BigEndian.PutUint32(c[108:112], 1)
			return c
		},
	} {
		if where, err := s3Gate(t, mut(good)); err == nil {
			t.Errorf("%s: found=%q, want an error", name, where)
		}
	}
}

// The cell parser on hand-built pages, one per cell type: the payload and the child
// pointer it returns, and where the cell ends.
func TestMaskS3GateCellTypes(t *testing.T) {
	f := &btreeFile{usable: 4096, ps: 4096, b: make([]byte, 4096)}
	page := make([]byte, 4096)
	pl := []byte("PAYLOAD")
	put := func(off int, parts ...[]byte) {
		for _, p := range parts {
			copy(page[off:], p)
			off += len(p)
		}
	}
	child := []byte{0, 0, 0, 9}
	// table interior: child, rowid
	put(200, child, []byte{0x05})
	if end, p, c, err := f.cell(page, 200, 0x05); err != nil || p != nil || c != 9 || end != 205 {
		t.Errorf("table interior: end=%d p=%v c=%d err=%v", end, p, c, err)
	}
	// table leaf: size 7, rowid 3, payload
	put(300, []byte{7, 3}, pl)
	if end, p, c, err := f.cell(page, 300, 0x0d); err != nil || string(p) != "PAYLOAD" || c != 0 || end != 309 {
		t.Errorf("table leaf: end=%d p=%q c=%d err=%v", end, p, c, err)
	}
	// index leaf: size 7, payload
	put(400, []byte{7}, pl)
	if end, p, c, err := f.cell(page, 400, 0x0a); err != nil || string(p) != "PAYLOAD" || c != 0 || end != 408 {
		t.Errorf("index leaf: end=%d p=%q c=%d err=%v", end, p, c, err)
	}
	// index interior: child, size 7, payload
	put(500, child, []byte{7}, pl)
	if end, p, c, err := f.cell(page, 500, 0x02); err != nil || string(p) != "PAYLOAD" || c != 9 || end != 512 {
		t.Errorf("index interior: end=%d p=%q c=%d err=%v", end, p, c, err)
	}
	// a two-byte varint size (200) and a nine-byte varint
	if v, n, ok := varint([]byte{0x81, 0x48}); !ok || v != 200 || n != 2 {
		t.Errorf("varint 200: %d %d %v", v, n, ok)
	}
	if v, n, ok := varint([]byte{0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff}); !ok || v != ^uint64(0) || n != 9 {
		t.Errorf("varint max: %d %d %v", v, n, ok)
	}
	if _, _, ok := varint([]byte{0x80}); ok {
		t.Errorf("a truncated varint was accepted")
	}
}

// The schema record's root page for every integer width, and the constants.
func TestMaskS3MasterRoot(t *testing.T) {
	rec := func(rootType byte, root []byte) []byte {
		// header: size, text(1), text(1), text(1), root type, text(1): 1 byte each
		r := []byte{6, 15, 15, 15, rootType, 15}
		r = append(r, 'a', 'b', 'c')
		r = append(r, root...)
		return append(r, 'd')
	}
	for _, tc := range []struct {
		typ  byte
		root []byte
		want uint32
	}{{1, []byte{5}, 5}, {2, []byte{1, 2}, 258}, {3, []byte{0, 1, 0}, 256}, {4, []byte{0, 0, 3, 0}, 768},
		{5, []byte{0, 0, 0, 0, 1, 0}, 256}, {6, []byte{0, 0, 0, 0, 0, 0, 2, 0}, 512}, {8, nil, 0}, {9, nil, 1}} {
		if got, err := masterRoot(rec(tc.typ, tc.root)); err != nil || got != tc.want {
			t.Errorf("type %d: %d %v, want %d", tc.typ, got, err, tc.want)
		}
	}
	if _, err := masterRoot(rec(1, []byte{0xff})); err == nil {
		t.Errorf("a negative root page was accepted")
	}
	if _, err := masterRoot(rec(7, make([]byte, 8))); err == nil {
		t.Errorf("a float root page was accepted")
	}
}

// A VACUUM that fails by itself (not through the stage hook) is a post-commit error:
// exit 4, never the success line. Kills the mutant that drops the VACUUM error.
func TestMaskS3VacuumFailureIsExitFour(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	maskVacuumFault = func() error { return errors.New("disk full") }
	r := mk3Apply(t, dbPath)
	maskVacuumFault = nil
	if r.code != exitMaskResidue || strings.Contains(r.out, s1Success) || !strings.Contains(r.out, "VACUUM failed") {
		t.Errorf("exit %d, want %d naming the VACUUM failure: %q", r.code, exitMaskResidue, strings.ReplaceAll(r.out, fakeAccount, "<U>"))
	}
}

// The unused tail of the last page of an overflow chain: a name left there (a page
// reused after a longer value) belongs to no payload and the raw search is blind when
// the name is split, but the gate reads those bytes too.
// 20653 bytes: P=20657 with its header, K would exceed X, so M=489 bytes are local and the
// last of five overflow pages carries 3800 bytes, leaving 292 unused.
func TestMaskS3GateReadsTheUnusedTailOfAnOverflowPage(t *testing.T) {
	_, b := s3Build(t, 4096, `CREATE TABLE zz(a TEXT)`, `INSERT INTO zz VALUES ('`+strings.Repeat("k", 20653)+`')`)
	if where, err := s3Gate(t, b); err != nil || where != "" {
		t.Fatalf("control: clean fixture: found=%q err=%v", where, err)
	}
	ps := int(binary.BigEndian.Uint16(b[16:18]))
	last := -1
	for p := 2; p*ps <= len(b); p++ {
		d := b[(p-1)*ps : p*ps]
		if binary.BigEndian.Uint32(d[:4]) == 0 && d[4] == 'k' {
			last = p
		}
	}
	if last < 0 {
		t.Fatal("control: no last overflow page found")
	}
	d := b[(last-1)*ps : last*ps]
	off := ps - len(fakeAccount) - 5
	for i := off; i < ps; i++ {
		if d[i] != 0 {
			t.Fatalf("control: byte %d of the last overflow page is not unused", i)
		}
	}
	copy(d[off:], fakeAccount)
	where, err := s3Gate(t, b)
	if err != nil || where == "" {
		t.Errorf("name in the unused tail of the last overflow page: found=%q err=%v", where, err)
	}
}

// A WITHOUT ROWID table (and a virtual table) cannot be rebuilt record by record
// through UPDATE of its first column in a way that proves the record was re-encoded;
// the verb refuses them before anything is written.
func TestMaskS3ReencodeRefusesWithoutRowid(t *testing.T) {
	dbPath := filepath.Join(t.TempDir(), "w.db")
	if err := mk3Raw(t, dbPath, `CREATE TABLE zw(k TEXT PRIMARY KEY, v) WITHOUT ROWID`, `INSERT INTO zw VALUES ('a','b')`); err != nil {
		t.Fatal(err)
	}
	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	tx, err := db.Begin()
	if err != nil {
		t.Fatal(err)
	}
	defer tx.Rollback()
	err = reencodeRecords(tx)
	if err == nil || !strings.Contains(err.Error(), "refused, nothing written") || !strings.Contains(err.Error(), "zw") {
		t.Errorf("WITHOUT ROWID table: err=%v, want a refusal naming zw", err)
	}
}
