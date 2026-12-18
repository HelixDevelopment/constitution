// CON-584 round S2 of the structural-v2 review: the reviewer's probe P1 (an index
// inconsistent with its table) and killer tests K-M2, K-M3, K-M4, K-M5, K-M11, K-M13,
// K-M14, K-M15 and K-M41 (review mask_s2, ev/tools/zz_s2_killers_test.go) adopted as tests
// (§11.4.276(D)), plus the split-layout tests §11.4.276(C) asks for: each decoded scan
// at the size points it claims, for every source it reads. The layouts are chosen from the
// payload arithmetic stated at each test, not swept.
package main

import (
	"bytes"
	"context"
	"database/sql"
	"encoding/hex"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// s2Conn runs statements on ONE connection (writable_schema is per connection).
func s2Conn(t *testing.T, dbPath string, stmts ...string) {
	t.Helper()
	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	db.SetMaxOpenConns(1)
	ctx := context.Background()
	c, err := db.Conn(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	for _, s := range stmts {
		if _, err := c.ExecContext(ctx, s); err != nil {
			t.Fatalf("%.120s: %v", s, err)
		}
	}
}

func s2Apply(t *testing.T, dbPath string) (string, int) {
	t.Helper()
	return maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount, "--apply"})
}

// S2-1 (probe P1): a plain column index made inconsistent with its table keeps a key
// that holds the name while no cell does. `VACUUM` copies index records as they are and
// the decoded check does not read index keys, so the only safe answer is to refuse a
// database whose integrity check does not report exactly "ok" (quick_check does not
// compare index keys with rows). Pads 472 and 476 split the key over two pages (the
// raw search cannot see it); 490 keeps it contiguous. Dry run and --apply both refuse
// and leave the file as it was.
func TestMaskS2IntegrityCheckRefusesAnInconsistentIndex(t *testing.T) {
	for _, pad := range []int{472, 476, 490} {
		dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
		// no cell may hold the name: the item cells of the seed are rewritten first
		if _, code := s2Apply(t, dbPath); code != exitOK {
			t.Fatalf("pad %d: control run exit %d", pad, code)
		}
		v := strings.Repeat("q", pad) + "/home/" + fakeAccount + "/" + strings.Repeat("z", 2500)
		s2Conn(t, dbPath, `CREATE TABLE zz_o(x TEXT)`, `INSERT INTO zz_o VALUES ('`+v+`')`, `CREATE INDEX zz_o_i ON zz_o(x)`)
		root := mk3Q(t, dbPath, `SELECT rootpage FROM sqlite_master WHERE name='zz_o_i'`)
		s2Conn(t, dbPath, `PRAGMA writable_schema=ON`, `DELETE FROM sqlite_master WHERE name='zz_o_i'`)
		s2Conn(t, dbPath, `UPDATE zz_o SET x='clean'`)
		s2Conn(t, dbPath, `PRAGMA writable_schema=ON`,
			`INSERT INTO sqlite_master(type,name,tbl_name,rootpage,sql) VALUES('index','zz_o_i','zz_o',`+root+`,'CREATE INDEX zz_o_i ON zz_o(x)')`)
		keyQ := `SELECT count(*) FROM (SELECT x FROM zz_o INDEXED BY zz_o_i WHERE x > '') WHERE x LIKE '%` + fakeAccount + `%'`
		ic := mk3Q(t, dbPath, `PRAGMA integrity_check`)
		if ic == "ok" || mk3Q(t, dbPath, `PRAGMA quick_check`) != "ok" ||
			mk3Q(t, dbPath, `SELECT count(*) FROM zz_o WHERE x LIKE '%`+fakeAccount+`%'`) != "0" ||
			mk3Q(t, dbPath, keyQ) != "1" {
			t.Fatalf("pad %d: control: the fixture is not an inconsistent index holding the name (integrity=%q)", pad, ic)
		}
		before, _ := os.ReadFile(dbPath)
		dry, dcode := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
		if dcode != exitUsage || strings.Contains(dry, s1Success) || !strings.Contains(dry, "integrity check") {
			t.Errorf("pad %d dry run: exit %d, want %d naming the integrity check: %q", pad, dcode, exitUsage, dry)
		}
		r := mk3Apply(t, dbPath)
		mk3Refused(t, r, "an index inconsistent with its table")
		after, _ := os.ReadFile(dbPath)
		if !bytes.Equal(before, after) || strings.Contains(r.out, s1Success) || !strings.Contains(r.out, "integrity check") {
			t.Errorf("pad %d: file changed=%v or the refusal does not name the integrity check: %q", pad, !bytes.Equal(before, after), r.out)
		}
	}
}

// S2-6: a blob holding the name in UTF-16 (either order, either offset) is refused up
// front, like a UTF-8 one: on the dry run too, nothing written.
func TestMaskS2UTF16BlobRefusedUpFront(t *testing.T) {
	for _, tc := range []struct {
		name string
		blob []byte
	}{
		{"le", s1Utf16(fakeAccount, false, 0)},
		{"be", s1Utf16(fakeAccount, true, 0)},
		{"le-odd-offset", s1Utf16(fakeAccount, false, 1)},
		{"be-upper-odd-offset", s1Utf16(strings.ToUpper(fakeAccount), true, 1)},
	} {
		dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
		if err := mk3Raw(t, dbPath, `CREATE TABLE zz_b16(b BLOB)`, `INSERT INTO zz_b16 VALUES (X'`+hex.EncodeToString(tc.blob)+`')`); err != nil {
			t.Fatal(err)
		}
		before, _ := os.ReadFile(dbPath)
		dry, dcode := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
		if dcode != exitUsage || !strings.Contains(dry, "zz_b16") {
			t.Errorf("%s dry run: exit %d, want %d naming the table: %q", tc.name, dcode, exitUsage, dry)
		}
		r := mk3Apply(t, dbPath)
		mk3Refused(t, r, "a UTF-16 blob "+tc.name)
		after, _ := os.ReadFile(dbPath)
		if !bytes.Equal(before, after) {
			t.Errorf("%s: the file changed", tc.name)
		}
	}
}

// K-M2: the main database file is gone after the rebuild; the raw search must not read
// that as "no occurrence".
func TestMaskS2KM2MainFileGoneIsNotClean(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	maskAfterRebuild = func(p string) {
		if err := os.Rename(p, p+".moved"); err != nil {
			t.Error(err)
		}
	}
	defer func() { maskAfterRebuild = nil }()
	out, code := s2Apply(t, dbPath)
	t.Logf("FACT K-M2 exit=%d out=%q", code, strings.ReplaceAll(out, fakeAccount, "<U>"))
	if code != exitMaskResidue || strings.Contains(out, s1Success) {
		t.Errorf("exit %d (want %d, the rewrite is committed) while the database file it claims to have searched is gone", code, exitMaskResidue)
	}
}

// K-M3: a sidecar that holds the name and cannot be read must not be skipped.
func TestMaskS2KM3UnreadableSidecarIsNotClean(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("SKIP-with-reason: root reads a mode-000 file; the probe needs a non-root user")
	}
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	maskAfterRebuild = func(p string) {
		if err := os.WriteFile(p+"-journal", []byte("x/home/"+fakeAccount+"/y"), 0o600); err != nil {
			t.Error(err)
		}
		if err := os.Chmod(p+"-journal", 0); err != nil {
			t.Error(err)
		}
	}
	defer func() { maskAfterRebuild = nil }()
	out, code := s2Apply(t, dbPath)
	t.Logf("FACT K-M3 exit=%d out=%q", code, strings.ReplaceAll(out, fakeAccount, "<U>"))
	if code != exitMaskResidue || strings.Contains(out, s1Success) {
		t.Errorf("exit %d (want %d, the rewrite is committed) while an unreadable -journal holds the name", code, exitMaskResidue)
	}
}

// s2StatSplit drives a UTF-16LE name inside the stat blob of sqlite_stat1, one layout
// per tail length, straight at the decoded check (maskLogicalResidue) on a file that was
// VACUUMed the way the verb does. A contiguous UTF-16 blob is refused up front by the
// plan (S2-6), so through the verb such a cell never reaches the decoded check; the
// check is the layer that must still read it, which is what a mutant that skips a
// source or a size band shows. For every layout in which the compact file does NOT hold
// the name contiguously (the raw search is blind), the cell still holds it and
// maskLogicalResidue must say where. Which tails cut the name across the leaf/overflow
// boundary follows from the payload arithmetic; each caller names its window.
func s2StatSplit(t *testing.T, tag string, be bool, pad int, tails []int, wantSplits int) {
	t.Helper()
	needle := s1Utf16(fakeAccount, be, 0)
	hexNeedle := hex.EncodeToString(needle)
	re := maskNameRE(fakeAccount)
	splits := 0
	for _, tail := range tails {
		dbPath := filepath.Join(t.TempDir(), "s2.db")
		blob := append(s1Utf16(fakeAccount, be, pad), bytes.Repeat([]byte{0x7e}, tail)...)
		if err := mk3Raw(t, dbPath, `CREATE TABLE zz_x(a)`, `INSERT INTO zz_x VALUES (1)`, `ANALYZE`,
			`INSERT INTO sqlite_stat1 VALUES ('zz_x', NULL, X'`+hex.EncodeToString(blob)+`')`, `VACUUM`); err != nil {
			t.Fatal(err)
		}
		raw, _ := os.ReadFile(dbPath)
		cont := bytes.Contains(raw, needle)
		still := mk3Q(t, dbPath, `SELECT count(*) FROM sqlite_stat1 WHERE instr(stat, X'`+hexNeedle+`') > 0`)
		if still != "1" {
			t.Fatalf("control: the stat blob does not hold the name (%s)", still)
		}
		db, err := sql.Open("sqlite3", dbPath)
		if err != nil {
			t.Fatal(err)
		}
		where, err := maskLogicalResidue(db, re)
		db.Close()
		if err != nil {
			t.Fatal(err)
		}
		rawWhere, _ := maskResidue(dbPath, fakeAccount)
		t.Logf("FACT %s tail=%d contiguous=%v logical=%q raw=%q", tag, tail, cont, where, rawWhere)
		if !cont {
			splits++
			if rawWhere != "" {
				t.Errorf("%s tail=%d: the layout is not split for the raw search (it saw the name in %s)", tag, tail, rawWhere)
			}
		}
		if where != "table sqlite_stat1 column stat" {
			t.Errorf("%s tail=%d contiguous=%v: the decoded check reports %q, want the stat cell of sqlite_stat1", tag, tail, cont, where)
		}
	}
	if splits < wantSplits {
		t.Fatalf("%s: only %d split layouts seen, want at least %d (the control needle did not split)", tag, splits, wantSplits)
	}
}

// K-M5: a UTF-16 name split across an overflow boundary in a sqlite_* table
// (below 64 KiB). Mutant M5 skips the sqlite_* tables. Window for pad 501: tails 4071..4089.
func TestMaskS2KM5StatTableUTF16Split(t *testing.T) {
	s2StatSplit(t, "K-M5", false, 501, []int{4073, 4079, 4085}, 3)
}

// The decoded check reads UTF-16BE and an even byte offset too (S1-1, S1-4): the S1 split
// layouts of the user-table tests, now aimed at the check itself.
func TestMaskS2DecodedCheckBigEndianAndEvenOffset(t *testing.T) {
	s2StatSplit(t, "S2-BE-odd", true, 501, []int{4073, 4079, 4085}, 3)
	s2StatSplit(t, "S2-LE-even", false, 500, []int{4074, 4080, 4086}, 3)
}

// K-M4: the same at the 64 KiB size point (a cell of 64 KiB and more). Mutant M4 skips
// such cells in the decoded check. Window derived for pad 501: tails 65451..65469 split.
func TestMaskS2KM4LargeStatBlobUTF16Split(t *testing.T) {
	s2StatSplit(t, "K-M4", false, 501, []int{65453, 65459, 65465}, 3)
}

// K-M13: a blob changed after the cell writes at byte 150 (same length, same first 64
// bytes) must be seen by the final-state comparison.
func TestMaskS2KM13BlobChangedPastItsHead(t *testing.T) {
	changed := make([]byte, 200)
	changed[150] = 1
	r := r4Seam(t, []string{`CREATE TABLE zz_b(b BLOB)`, `INSERT INTO zz_b VALUES (zeroblob(200))`}, `UPDATE zz_b SET b=?`, changed)
	mk3Refused(t, r, "blob changed at byte 150 after the cell writes")
}

// K-M14: a 3000-character text changed after the cell writes at character 2001.
func TestMaskS2KM14TextChangedPastItsHead(t *testing.T) {
	changed := strings.Repeat("a", 2000) + "b" + strings.Repeat("a", 999)
	r := r4Seam(t, []string{`CREATE TABLE zz_t(v TEXT)`, `INSERT INTO zz_t VALUES (replace(hex(zeroblob(1500)),'0','a'))`},
		`UPDATE zz_t SET v=?`, changed)
	mk3Refused(t, r, "text changed at character 2001 after the cell writes")
}

// K-M15: a UNIQUE expression index (and a UNIQUE partial index) are refused like the
// plain-keyword forms.
func TestMaskS2KM15UniqueExpressionAndPartialIndexRefused(t *testing.T) {
	for _, ddl := range []string{
		`CREATE UNIQUE INDEX zz_u_i ON zz_u(lower(k))`,
		`CREATE UNIQUE INDEX zz_u_i ON zz_u(k) WHERE k <> ''`,
	} {
		dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
		if err := mk3Raw(t, dbPath, `CREATE TABLE zz_u(k TEXT)`, ddl); err != nil {
			t.Fatal(err)
		}
		r := mk3Apply(t, dbPath)
		mk3Refused(t, r, ddl)
		if !strings.Contains(r.out, "expression or partial index") {
			t.Errorf("%s: the refusal does not name the index: %q", ddl, r.out)
		}
	}
}

// K-M11: a meta row added after the cell writes (not planned) must refuse the run.
func TestMaskS2KM11UnplannedMetaRowAdded(t *testing.T) {
	r := r4Seam(t, nil, `INSERT INTO meta(key,value) VALUES('zz_s2_unplanned','plain')`)
	mk3Refused(t, r, "a meta row added after the cell writes")
}

// K-M41: the schema text holds the name at character 4001 (one past a 4000-character
// prefix) and the rebuilt file splits it over the leaf/overflow boundary of its
// sqlite_master row. Arithmetic (page 4096): header 7 bytes + 'table' + 'zz_s' + 'zz_s' +
// rootpage = 21, so character 4001 sits at payload offset 4021; a payload P in
// 4581..8153 keeps P-4092 bytes local, so P in 8114..8123 (tail 4079..4088) cuts the
// name. Every split layout must end exit 4.
func TestMaskS2KM41SchemaTextPastChar4000Split(t *testing.T) {
	splits, falseClean := 0, 0
	for tail := 4080; tail <= 4086; tail += 2 {
		dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
		def := strings.Repeat("q", 3960) + "/home/" + fakeAccount + "/" + strings.Repeat("z", tail)
		if err := mk3Raw(t, dbPath, `CREATE TABLE zz_s(a TEXT DEFAULT '`+def+`')`); err != nil {
			t.Fatal(err)
		}
		if pos := mk3Q(t, dbPath, `SELECT instr(sql,'`+fakeAccount+`') FROM sqlite_master WHERE name='zz_s'`); pos != "4001" {
			t.Fatalf("precondition: the name starts at character %s of the schema text, want 4001", pos)
		}
		r := mk3Apply(t, dbPath)
		b, _ := os.ReadFile(dbPath)
		contiguous := bytes.Contains(bytes.ToLower(b), []byte(fakeAccount))
		if !contiguous {
			splits++
			if r.code != exitMaskResidue {
				falseClean++
			}
		}
		t.Logf("FACT K-M41 tail=%d exit=%d contiguous=%v", tail, r.code, contiguous)
	}
	if splits < 2 {
		t.Fatalf("only %d split layout(s); the probe did not reach its precondition", splits)
	}
	if falseClean > 0 {
		t.Errorf("%d split layout(s) did not end exit 4 while the schema text holds the name", falseClean)
	}
}

// A TEXT cell whose bytes are a UTF-16 name is not a match for the plan (it reads the
// text as UTF-8, the name is not there); since round 4 (S3-4) the verb refuses it up
// front with exit 1 and writes nothing, never the success line, at
// the size points of a cell (below the overflow band, and 64 KiB and more) and with the
// name split over a page boundary of the rebuilt file. Every listed layout is split
// (control); the tails come from the same payload arithmetic as the stat1 layouts, with
// the record header of a one-column table.
func TestMaskS2TextCellHoldingUTF16Decoded(t *testing.T) {
	for _, tc := range []struct {
		tag   string
		pad   int
		tails []int
	}{
		{"small", 501, []int{4077, 4081, 4085}},
		{"64KiB", 501, []int{65455, 65461, 65467}},
	} {
		splits := 0
		for _, tail := range tc.tails {
			dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			blob := append(s1Utf16(fakeAccount, false, tc.pad), bytes.Repeat([]byte{0x7e}, tail)...)
			if err := mk3Raw(t, dbPath, `CREATE TABLE zz_t16(c TEXT)`, `INSERT INTO zz_t16 VALUES (CAST(X'`+hex.EncodeToString(blob)+`' AS TEXT))`); err != nil {
				t.Fatal(err)
			}
			r := mk3Apply(t, dbPath)
			raw, _ := os.ReadFile(dbPath)
			cont := bytes.Contains(raw, s1Utf16(fakeAccount, false, 0))
			still := mk3Q(t, dbPath, `SELECT instr(CAST(c AS BLOB), X'`+hex.EncodeToString(s1Utf16(fakeAccount, false, 0))+`') > 0 FROM zz_t16`)
			t.Logf("FACT text16 %s tail=%d exit=%d contiguous=%v cellStillHoldsName=%s", tc.tag, tail, r.code, cont, still)
			if still != "1" {
				t.Fatalf("control: the cell no longer holds the name (%s)", still)
			}
			if !cont {
				splits++
			}
			// S3-4: refused up front since round 4 (exit 1, nothing written), not left to the
			// decoded check after the commit.
			if r.code != exitUsage || strings.Contains(r.out, s1Success) || !strings.Contains(r.out, "in UTF-16 inside a text cell") {
				t.Errorf("%s tail=%d contiguous=%v: exit %d, want %d (refused up front) and no success line", tc.tag, tail, cont, r.code, exitUsage)
			}
		}
		if splits < 2 {
			t.Fatalf("%s: only %d split layouts, want at least 2", tc.tag, splits)
		}
	}
}
