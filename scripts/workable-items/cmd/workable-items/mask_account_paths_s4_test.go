// CON-584 structural round 5 (review round S4 of the structural-v2 line): the
// reviewer probes P1, P2, P3, P9, P10, P16, P17 and P18 (review mask_s4,
// ev/probes/zz_r4x_probe_test.go, zz_r4y_probe_test.go) adopted as tests
// (§11.4.276(D)), the logging-only ones made strict, plus unit tests of the gate's
// pointer-map arithmetic. Each test names the reviewer mutant it kills. Synthetic
// databases and the fake account only.
package main

import (
	"bytes"
	"context"
	"database/sql"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"unicode/utf16"

	sqlite3 "github.com/mattn/go-sqlite3"
)

// s4Holds is an oracle independent of maskBytesHold: the ASCII fake name,
// case-insensitive, as UTF-8 and UTF-16 either order, in the main file, the -wal and
// the -journal.
func s4Holds(p string) string {
	needles := [][]byte{[]byte(fakeAccount)}
	for _, be := range []bool{false, true} {
		var b []byte
		for _, u := range utf16.Encode([]rune(fakeAccount)) {
			if be {
				b = append(b, byte(u>>8), byte(u))
			} else {
				b = append(b, byte(u), byte(u>>8))
			}
		}
		needles = append(needles, b)
	}
	for _, f := range []string{p, p + "-wal", p + "-journal"} {
		raw, err := os.ReadFile(f)
		if err != nil {
			continue
		}
		low := bytes.ToLower(raw)
		for _, n := range needles {
			if bytes.Contains(low, n) {
				return filepath.Base(f)
			}
		}
	}
	return ""
}

func s4Dry(t *testing.T, dbPath string) (string, int, bool) {
	t.Helper()
	before, _ := os.ReadFile(dbPath)
	out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
	after, _ := os.ReadFile(dbPath)
	return out, code, !bytes.Equal(before, after)
}

// R4-1 (P16, kills M2: the final-state check of the zero-cell path removed): a REAL
// 5.0 in a column whose declaration was edited to INTEGER. integrity_check answers
// ok, the record rebuild applies INTEGER affinity and would store 5. Both paths
// (with and without cells to mask) and both column positions must refuse with
// nothing written and the type unchanged.
func TestMaskS4AffinityLosslessReal(t *testing.T) {
	for _, first := range []bool{true, false} {
		for _, withCells := range []bool{false, true} {
			var dbPath string
			if withCells {
				dbPath, _ = seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			} else {
				dbPath = s3Clean(t)
			}
			decl, edited := `CREATE TABLE zz_g(a, b TEXT)`, `CREATE TABLE zz_g(a INTEGER, b TEXT)`
			if !first {
				decl, edited = `CREATE TABLE zz_g(b TEXT, a)`, `CREATE TABLE zz_g(b TEXT, a INTEGER)`
			}
			s2Conn(t, dbPath, decl, `INSERT INTO zz_g(a, b) VALUES (5.0, 'x')`)
			s2Conn(t, dbPath, `PRAGMA writable_schema=ON`, `UPDATE sqlite_master SET sql='`+edited+`' WHERE name='zz_g'`)
			if ic, tb := mk3Q(t, dbPath, `PRAGMA integrity_check`), mk3Q(t, dbPath, `SELECT typeof(a) FROM zz_g`); ic != "ok" || tb != "real" {
				t.Fatalf("control: integrity %q typeof %q", ic, tb)
			}
			r := mk3Apply(t, dbPath)
			if ta := mk3Q(t, dbPath, `SELECT typeof(a) FROM zz_g`); ta != "real" {
				t.Errorf("first=%v cells=%v: typeof changed to %s", first, withCells, ta)
			}
			if r.code != exitUsage || r.changed {
				t.Errorf("first=%v cells=%v: want a refusal (exit %d) with nothing written, got exit %d changed %v", first, withCells, exitUsage, r.code, r.changed)
			}
		}
	}
}

// R4-2 (P1, kills M1: REINDEX removed): an index narrowed to (b) after its records
// were written for (b, id, c): every index record keeps an undeclared field that
// holds the name; integrity_check says ok and VACUUM copies it. REINDEX rebuilds
// the index records, so the run ends exit 0 and the wide declaration, restored on a
// copy, finds nothing. Pads 470/478/486 put the name across a page boundary.
func TestMaskS4IndexRecordExtraField(t *testing.T) {
	for _, pad := range []int{300, 470, 478, 486} {
		dbPath := s3Clean(t)
		s2Conn(t, dbPath, `CREATE TABLE zz_i(a TEXT, id INTEGER PRIMARY KEY, b TEXT, c TEXT)`,
			`CREATE INDEX zz_ii ON zz_i(b, id, c)`,
			`INSERT INTO zz_i(a, id, b, c) VALUES ('x', 7, 'k', '`+s3Planted(pad, 3000)+`')`)
		s2Conn(t, dbPath, `PRAGMA writable_schema=ON`, `UPDATE sqlite_master SET sql='CREATE INDEX zz_ii ON zz_i(b)' WHERE name='zz_ii'`)
		s2Conn(t, dbPath, `UPDATE zz_i SET c='clean'`)
		hidden := func() string {
			cp := s3Copy(t, dbPath, true)
			s2Conn(t, cp, `PRAGMA writable_schema=ON`, `UPDATE sqlite_master SET sql='CREATE INDEX zz_ii ON zz_i(b, id, c)' WHERE name='zz_ii'`)
			return mk3Q(t, cp, `SELECT count(*) FROM zz_i INDEXED BY zz_ii WHERE b='k' AND instr(lower(c), '`+fakeAccount+`') > 0`)
		}
		if ic, hb := mk3Q(t, dbPath, `PRAGMA integrity_check`), hidden(); ic != "ok" || hb != "1" {
			t.Fatalf("pad %d: control failed (integrity %q, hidden %s)", pad, ic, hb)
		}
		r := mk3Apply(t, dbPath)
		if r.code != exitOK || !strings.Contains(r.out, s1Success) {
			t.Errorf("pad %d: want exit 0 with the index rebuilt away; got exit %d: %s", pad, r.code, r.out)
		}
		if ha, own := hidden(), s4Holds(dbPath); ha != "0" || own != "" {
			t.Errorf("pad %d: the index still carries the name (hidden %s, oracle %q)", pad, ha, own)
		}
	}
}

// R4-3 (P17, kills M6: spacing from the page size instead of the usable size):
// auto_vacuum together with reserved bytes per page, through the verb, with more
// pages than one pointer-map page covers. A clean file must give exit 0.
func TestMaskS4PtrmapWithReservedBytes(t *testing.T) {
	for _, ps := range []int{512, 1024} {
		for _, av := range []string{"FULL", "INCREMENTAL"} {
			dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			db, err := sql.Open("sqlite3", dbPath)
			if err != nil {
				t.Fatal(err)
			}
			db.SetMaxOpenConns(1)
			ctx := context.Background()
			c, _ := db.Conn(ctx)
			for _, s := range []string{`PRAGMA journal_mode=DELETE`, `PRAGMA page_size=` + strconv.Itoa(ps), `PRAGMA auto_vacuum=` + av} {
				if _, err := c.ExecContext(ctx, s); err != nil {
					t.Fatal(err)
				}
			}
			if err := c.Raw(func(dc any) error { return dc.(*sqlite3.SQLiteConn).SetFileControlInt("main", 38, 32) }); err != nil {
				t.Skipf("reserve bytes: %v", err)
			}
			stmts := []string{`VACUUM`, `PRAGMA journal_mode=WAL`, `CREATE TABLE zz_r(v TEXT, w TEXT)`, `CREATE INDEX zz_rv ON zz_r(v)`}
			for i := 0; i < 600; i++ {
				v := "/home/" + fakeAccount + "/r" + strconv.Itoa(i) + strings.Repeat("q", 200)
				stmts = append(stmts, `INSERT INTO zz_r VALUES ('`+v+`', '`+strings.Repeat("z", 150)+`')`)
			}
			for _, s := range stmts {
				if _, err := c.ExecContext(ctx, s); err != nil {
					t.Fatal(err)
				}
			}
			c.Close()
			db.Close()
			raw, _ := os.ReadFile(dbPath)
			pages, _ := strconv.Atoi(mk3Q(t, dbPath, `PRAGMA page_count`))
			if raw[20] != 32 || pages < 205 {
				t.Fatalf("control: reserved bytes %d, pages %d", raw[20], pages)
			}
			r := mk3Apply(t, dbPath)
			raw2, _ := os.ReadFile(dbPath)
			if raw2[20] != 32 || mk3Q(t, dbPath, `PRAGMA auto_vacuum`) == "0" {
				t.Fatalf("control after: reserved %d", raw2[20])
			}
			if r.code != exitOK || s4Holds(dbPath) != "" {
				t.Errorf("ps %d av %s: exit %d oracle %q out %q", ps, av, r.code, s4Holds(dbPath), strings.TrimSpace(r.out))
			}
		}
	}
}

// R4-3/R4-8: the pointer-map arithmetic of the gate, computed without a big file.
// SQLite (ptrmapPageno, btree.c): a pointer-map page every usable/5+1 pages from
// page 2; one that would be the lock-byte page (offset 2^30) is the next page
// instead. Kills M6 (spacing from the page size) and a missing lock-byte shift.
func TestMaskS4PtrmapPagesArithmetic(t *testing.T) {
	// spacing uses the usable size: page size 1024, 32 reserved bytes -> 992/5+1 = 199
	got := ptrmapPages(900, 992, 1024)
	want := []int{2, 201, 400, 599, 798}
	if len(got) != len(want) {
		t.Fatalf("ptrmapPages(900,992,1024) = %v, want %v", got, want)
	}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("ptrmapPages(900,992,1024) = %v, want %v", got, want)
		}
	}
	// the same file read with the page size would put them 205 apart: a different list
	if g := ptrmapPages(900, 1024, 1024); g[1] != 207 {
		t.Fatalf("usable 1024: second map page %d, want 207", g[1])
	}
	// lock-byte shift: for page size 1024 the lock-byte page is 1048577; a map page
	// that falls on it moves to 1048578. By arithmetic (1048575 = 3*5^2*11*31*41)
	// 15 reserved-byte counts below 256 put it there.
	lb := lockBytePage(1024)
	if lb != 1048577 {
		t.Fatalf("lockBytePage(1024) = %d", lb)
	}
	hit := 0
	for reserved := 0; reserved < 256; reserved++ {
		usable := 1024 - reserved
		if usable < 480 {
			continue
		}
		per := usable/5 + 1
		list := ptrmapPages(lb+2, usable, 1024)
		has := func(p int) bool {
			for _, x := range list {
				if x == p {
					return true
				}
			}
			return false
		}
		if (lb-2)%per == 0 {
			hit++
			if has(lb) || !has(lb+1) {
				t.Errorf("reserved %d: map page must move from the lock-byte page %d to %d (list tail %v)", reserved, lb, lb+1, list[len(list)-2:])
			}
		} else if has(lb + 1) {
			t.Errorf("reserved %d: page %d is not a map page", reserved, lb+1)
		}
	}
	if hit != 15 {
		t.Errorf("lock-byte coincidences below 256 reserved bytes = %d, the review computed 15", hit)
	}
	// a file too small to reach it lists no page past its end
	for _, p := range ptrmapPages(10, 1024, 1024) {
		if p > 10 {
			t.Errorf("page %d beyond a 10-page file", p)
		}
	}
	// other page sizes: no coincidence with the lock-byte page (checked for 512, 2048,
	// 4096, 8192, 16384, 32768, 65536 over every usable size the file format allows)
	for _, ps := range []int{512, 2048, 4096, 8192, 16384, 32768, 65536} {
		l := lockBytePage(ps)
		for reserved := 0; reserved < 256; reserved++ {
			usable := ps - reserved
			if usable < 480 {
				continue
			}
			if per := usable/5 + 1; (l-2)%per == 0 {
				// not an error: the shift then applies; just require the function agrees
				list := ptrmapPages(l+1, usable, ps)
				if list[len(list)-1] != l+1 {
					t.Errorf("ps %d reserved %d: shift missing", ps, reserved)
				}
			}
		}
	}
}

// R4-4 (P9): a stale STORED generated value (its expression edited through
// writable_schema; integrity_check says ok). The record rebuild recomputes it;
// the snapshot holds stored generated cells, so the run refuses with nothing
// written, with and without cells to mask. The golden-FALSE case: a stored
// generated value that follows a base cell the verb masks is NOT a refusal.
func TestMaskS4StaleStoredGeneratedRefused(t *testing.T) {
	for _, withCells := range []bool{false, true} {
		var dbPath string
		if withCells {
			dbPath, _ = seedNamed(t, filepath.Join(t.TempDir(), "repo"))
		} else {
			dbPath = s3Clean(t)
		}
		s2Conn(t, dbPath, `CREATE TABLE zz_s(a TEXT, g TEXT AS (a||'-1') STORED)`, `INSERT INTO zz_s(a) VALUES ('x')`)
		s2Conn(t, dbPath, `PRAGMA writable_schema=ON`, `UPDATE sqlite_master SET sql='CREATE TABLE zz_s(a TEXT, g TEXT AS (a||''-2'') STORED)' WHERE name='zz_s'`)
		if ic, g := mk3Q(t, dbPath, `PRAGMA integrity_check`), mk3Q(t, dbPath, `SELECT g FROM zz_s`); ic != "ok" || g != "x-1" {
			t.Fatalf("control: integrity %q g %q", ic, g)
		}
		r := mk3Apply(t, dbPath)
		if r.code != exitUsage || r.changed || mk3Q(t, dbPath, `SELECT g FROM zz_s`) != "x-1" {
			t.Errorf("cells=%v: want a refusal with nothing written and g unchanged; exit %d changed %v g %q", withCells, r.code, r.changed, mk3Q(t, dbPath, `SELECT g FROM zz_s`))
		}
	}
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	s2Conn(t, dbPath, `CREATE TABLE zz_s(a TEXT, g TEXT AS (a||'-1') STORED)`, `INSERT INTO zz_s(a) VALUES ('/home/`+fakeAccount+`/x')`)
	r := mk3Apply(t, dbPath)
	if g := mk3Q(t, dbPath, `SELECT g FROM zz_s`); r.code != exitOK || g != "/home/USER/x-1" {
		t.Errorf("golden-FALSE: a stored generated value that follows a masked base cell: exit %d g %q", r.code, g)
	}
}

// R4-5, R4-6 (P2, P3; kills M7: the finding of the decoded check dropped): a name no
// cell rewrite removes (a generated column that builds it from split literals, or a
// schema DEFAULT clause). The dry run and --apply must give the SAME verdict, never a
// success, never a change on the dry run, and --apply must leave exit 0 out of it.
func TestMaskS4DryRunAndApplyAgreeOnNamesNoRewriteRemoves(t *testing.T) {
	expr := `'/home/` + fakeAccount[:5] + `'||'` + fakeAccount[5:] + `/'||a`
	type shape struct {
		name  string
		setup []string
		want  int // the verdict both runs must give: a STORED value is refused before the commit
	}
	var shapes []shape
	for _, kind := range []string{"VIRTUAL", "STORED"} {
		shapes = append(shapes, shape{"generated-" + kind, []string{`CREATE TABLE zz_g(a TEXT, g TEXT AS (` + expr + `) ` + kind + `)`, `INSERT INTO zz_g(a) VALUES ('x')`}, map[string]int{"VIRTUAL": exitMaskResidue, "STORED": exitUsage}[kind]})
	}
	shapes = append(shapes, shape{"default", []string{`CREATE TABLE zz_d(a TEXT, d TEXT DEFAULT '/home/` + fakeAccount + `/x')`, `INSERT INTO zz_d VALUES ('x','clean')`}, exitMaskResidue})
	for _, sh := range shapes {
		for _, withCells := range []bool{false, true} {
			var dbPath string
			if withCells {
				dbPath, _ = seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			} else {
				dbPath = s3Clean(t)
			}
			s2Conn(t, dbPath, sh.setup...)
			_, dcode, dchanged := s4Dry(t, dbPath)
			r := mk3Apply(t, dbPath)
			if dchanged {
				t.Errorf("%s cells=%v: the dry run changed the file", sh.name, withCells)
			}
			if r.code == exitOK || strings.Contains(r.out, s1Success) {
				t.Errorf("%s cells=%v: --apply ended with success while the name stays (exit %d)", sh.name, withCells, r.code)
			}
			if r.code != sh.want || (sh.want == exitUsage && r.changed) {
				t.Errorf("%s cells=%v: --apply exit %d changed %v, want exit %d (a refusal before the commit writes nothing)", sh.name, withCells, r.code, r.changed, sh.want)
			}
			if dcode != r.code {
				t.Errorf("%s cells=%v: dry run exit %d, --apply exit %d: the verdict must be the same", sh.name, withCells, dcode, r.code)
			}
		}
	}
	// a clean file: both succeed
	clean := s3Clean(t)
	if _, dcode, _ := s4Dry(t, clean); dcode != exitOK {
		t.Errorf("clean file: dry run exit %d", dcode)
	}
}

// R4-7 (P18, kills M3: the busy flag of the checkpoint ignored): a reader that
// begins after the rebuild holds the newest snapshot, so every frame is checkpointed
// (busy=1, log=checkpointed) and only busy says the checkpoint did not complete.
// The verb must exit 4 naming the connection and say that the frames were moved.
func TestMaskS4BusyOnlyCheckpoint(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	var rd *sql.DB
	var tx *sql.Tx
	maskStageHook = func(stage string) error {
		if stage != "vacuum" || rd != nil {
			return nil
		}
		var err error
		if rd, err = sql.Open("sqlite3", dbPath); err != nil {
			return err
		}
		rd.SetMaxOpenConns(1)
		if tx, err = rd.Begin(); err != nil {
			return err
		}
		var n int
		return tx.QueryRow(`SELECT count(*) FROM sqlite_master`).Scan(&n)
	}
	r := mk3Apply(t, dbPath)
	maskStageHook = nil
	if tx != nil {
		tx.Rollback()
	}
	if rd != nil {
		rd.Close()
	}
	if rd == nil {
		t.Fatal("the reader was never started")
	}
	if r.code != exitMaskResidue || !strings.Contains(r.out, "another connection") || strings.Contains(r.out, s1Success) {
		t.Errorf("exit %d, want %d naming the other connection: %q", r.code, exitMaskResidue, r.out)
	}
	if !strings.Contains(r.out, "busy=1") || strings.Contains(r.out, "still holds pages from before the rebuild") {
		t.Errorf("the message must show busy=1 and must not claim frames remain when all were checkpointed: %q", r.out)
	}
}

// R4-10 (P10): a hot rollback journal next to the file. Nothing is written, the
// journal stays, and the refusal names it.
func TestMaskS4HotJournalIsNamed(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	s2Conn(t, dbPath, `PRAGMA journal_mode=DELETE`)
	db, err := sql.Open("sqlite3", dbPath+"?_journal_mode=DELETE")
	if err != nil {
		t.Fatal(err)
	}
	db.SetMaxOpenConns(1)
	ctx := context.Background()
	c, err := db.Conn(ctx)
	if err != nil {
		t.Fatal(err)
	}
	for _, s := range []string{`PRAGMA cache_size=1`, `BEGIN`, `CREATE TABLE zz_j(v TEXT)`,
		`INSERT INTO zz_j VALUES ('` + strings.Repeat("j", 20000) + `')`, `UPDATE items SET title=title||'!'`} {
		if _, err := c.ExecContext(ctx, s); err != nil {
			t.Fatal(err)
		}
	}
	cp := filepath.Join(t.TempDir(), "hot.db")
	for _, sfx := range []string{"", "-journal"} {
		b, err := os.ReadFile(dbPath + sfx)
		if err != nil {
			t.Fatalf("%s: %v", sfx, err)
		}
		if err := os.WriteFile(cp+sfx, b, 0o600); err != nil {
			t.Fatal(err)
		}
	}
	_, _ = c.ExecContext(ctx, `ROLLBACK`)
	c.Close()
	db.Close()
	dout, dcode, dch := s4Dry(t, cp)
	r := mk3Apply(t, cp)
	if !strings.Contains(dout, "rollback journal") { // the dry run names it too (it copies nothing: a copy would not carry the journal)
		t.Errorf("the dry run must name the journal: %q", dout)
	}
	if _, jerr := os.Stat(cp + "-journal"); jerr != nil {
		t.Errorf("the journal must stay: %v", jerr)
	}
	if dcode != exitUsage || dch || r.code != exitUsage || r.changed {
		t.Errorf("want refusals with nothing written: dry %d changed %v, apply %d changed %v", dcode, dch, r.code, r.changed)
	}
	if !strings.Contains(r.out, "rollback journal") {
		t.Errorf("the refusal must name the journal: %q", r.out)
	}
}

// R4-7 (kills M3, busy ignored, AND the frames-left half): the checkpoint verdict
// for every combination of busy / log frames / checkpointed frames. The author's
// mutant B3 (`if false {`) switched the whole verdict off; it is killed by the
// first row, and each half has its own row.
func TestMaskS4CheckpointVerdictTable(t *testing.T) {
	for _, tc := range []struct {
		busy, log, done int
		want            string // "" = completed; else a fragment of the reason
	}{
		{0, 0, 0, ""},
		{0, -1, -1, ""}, // not a WAL database
		{0, 73, 73, ""},
		{1, 73, 73, "blocks the end of the checkpoint"}, // busy only
		{1, 73, 0, "still holds pages from before"},     // frames left, busy
		{0, 73, 10, "still holds pages from before"},    // frames left only
		{1, 0, 0, "blocks the end of the checkpoint"},
	} {
		got := checkpointVerdict(tc.busy, tc.log, tc.done)
		if (tc.want == "") != (got == "") || !strings.Contains(got, tc.want) {
			t.Errorf("busy=%d log=%d done=%d: got %q, want fragment %q", tc.busy, tc.log, tc.done, got, tc.want)
		}
	}
}
