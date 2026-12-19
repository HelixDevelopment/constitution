// CON-584 structural round 6 (review round S5 findings R5-1 to R5-4, R5-8): the dry run
// runs the whole apply path on a private COPY of the database, so nothing SQLite
// does while simulating can reach the real file. Synthetic databases and the fake
// account only; signals go to the tool's own child process only.
package main

import (
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"fmt"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strings"
	"syscall"
	"testing"
	"time"
)

// s5Fingerprint: sha256 of the main file, plus size, mtime and the whole directory
// listing (name, size, mtime) so a -journal, -wal or -shm that appears, changes or
// vanishes is seen.
func s5Fingerprint(t *testing.T, dbPath string) string {
	t.Helper()
	b, err := os.ReadFile(dbPath)
	if err != nil {
		t.Fatal(err)
	}
	h := sha256.Sum256(b)
	st, _ := os.Stat(dbPath)
	var lines []string
	ents, _ := os.ReadDir(filepath.Dir(dbPath))
	for _, e := range ents {
		fi, err := e.Info()
		if err != nil {
			continue
		}
		lines = append(lines, fmt.Sprintf("%s %d %d", e.Name(), fi.Size(), fi.ModTime().UnixNano()))
	}
	sort.Strings(lines)
	return fmt.Sprintf("sha256=%s size=%d mtime=%d dir=[%s]", hex.EncodeToString(h[:]), st.Size(), st.ModTime().UnixNano(), strings.Join(lines, "; "))
}

// s5Big seeds a tracker database larger than SQLite's default page cache (2000 KiB)
// whose every big row holds the name, so the rewrite dirties every page and a
// writer would spill dirty pages to the main file.
func s5Big(t *testing.T, mode string) string {
	t.Helper()
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	s2Conn(t, dbPath, `PRAGMA journal_mode=`+mode, `CREATE TABLE zz_big(id INTEGER PRIMARY KEY, v TEXT)`)
	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	tx, err := db.Begin()
	if err != nil {
		t.Fatal(err)
	}
	pad := strings.Repeat("p", 1500)
	for i := 0; i < 3500; i++ {
		if _, err := tx.Exec(`INSERT INTO zz_big(v) VALUES(?)`, fmt.Sprintf("/home/%s/x%d/%s", fakeAccount, i, pad)); err != nil {
			t.Fatal(err)
		}
	}
	if err := tx.Commit(); err != nil {
		t.Fatal(err)
	}
	db.Close()
	if st, err := os.Stat(dbPath); err != nil || st.Size() < 4<<20 {
		t.Fatalf("seed too small to exceed the page cache: %v %v", st, err)
	}
	return dbPath
}

// settle runs one read-write connection and closes it so a WAL database has no
// leftover -wal/-shm before the fingerprint is taken.
func s5Settle(t *testing.T, dbPath string) {
	t.Helper()
	s2Conn(t, dbPath, `PRAGMA wal_checkpoint(TRUNCATE)`)
}

func s5Tail(s string) string {
	if len(s) > 400 {
		return "..." + s[len(s)-400:]
	}
	return s
}

func s5Scratch(t *testing.T) string {
	t.Helper()
	d := t.TempDir()
	t.Setenv("HELIX_MASK_SCRATCH", d)
	return d
}

func s5Empty(t *testing.T, dir string) {
	t.Helper()
	if ents, _ := os.ReadDir(dir); len(ents) != 0 {
		var n []string
		for _, e := range ents {
			n = append(n, e.Name())
		}
		t.Errorf("the scratch directory is not empty after the dry run: %v", n)
	}
}

// R5-1 (kills the mutant that runs the apply path on the real file): a dry run of a
// database larger than the page cache, in both journal modes, leaves the file
// (bytes, size, mtime) and its directory exactly as they were, and the copy is gone.
func TestMaskS5DryRunLeavesOriginalIdentical(t *testing.T) {
	for _, mode := range []string{"DELETE", "WAL"} {
		scratch := s5Scratch(t)
		dbPath := s5Big(t, mode)
		s5Settle(t, dbPath)
		before := s5Fingerprint(t, dbPath)
		out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
		after := s5Fingerprint(t, dbPath)
		if code != exitOK {
			t.Errorf("%s: dry run exit %d: %.300s", mode, code, out)
		}
		if before != after {
			t.Errorf("%s: the dry run changed the original:\n before %s\n after  %s", mode, before, after)
		}
		if !strings.Contains(out, "hold the account name") {
			t.Errorf("%s: no plan line: %.200s", mode, out)
		}
		s5Empty(t, scratch)
	}
}

// R5-1 (child process): runs the verb with the hook that stalls the simulation AFTER
// its writes began, so the parent can signal it while a writer on the real file
// would already have spilled pages.
func TestMaskS5Child(t *testing.T) {
	if os.Getenv("MASK_S5_CHILD") != "1" {
		t.Skip("helper for TestMaskS5InterruptedDryRun")
	}
	marker := os.Getenv("MASK_S5_MARKER")
	maskAfterCellWrites = func(*sql.Tx) {
		os.WriteFile(marker, []byte("x"), 0o600)
		time.Sleep(120 * time.Second)
	}
	os.Exit(maskAccountPathsCmd([]string{"--db", os.Getenv("MASK_S5_DB"), "--account", fakeAccount}))
}

// R5-1: a dry run killed by SIGINT or SIGKILL in the middle of the simulation leaves
// the original byte-identical, no hot journal, no -wal or -shm change; SIGINT also
// removes the copy, and the next dry run runs clean.
func TestMaskS5InterruptedDryRun(t *testing.T) {
	for _, mode := range []string{"DELETE", "WAL"} {
		for _, sg := range []syscall.Signal{syscall.SIGINT, syscall.SIGKILL} {
			scratch := s5Scratch(t)
			dbPath := s5Big(t, mode)
			s5Settle(t, dbPath)
			before := s5Fingerprint(t, dbPath)
			marker := filepath.Join(t.TempDir(), "mid")
			cmd := exec.Command(os.Args[0], "-test.run=^TestMaskS5Child$", "-test.v")
			cmd.Env = append(os.Environ(), "MASK_S5_CHILD=1", "MASK_S5_MARKER="+marker, "MASK_S5_DB="+dbPath, "HELIX_MASK_SCRATCH="+scratch)
			if err := cmd.Start(); err != nil {
				t.Fatal(err)
			}
			deadline := time.Now().Add(90 * time.Second)
			for {
				if _, err := os.Stat(marker); err == nil {
					break
				}
				if time.Now().After(deadline) {
					cmd.Process.Kill()
					cmd.Wait()
					t.Fatalf("%s %v: the child never reached the middle of the simulation", mode, sg)
				}
				time.Sleep(50 * time.Millisecond)
			}
			if err := cmd.Process.Signal(sg); err != nil { // our own child only
				t.Fatal(err)
			}
			cmd.Wait()
			if after := s5Fingerprint(t, dbPath); after != before {
				t.Errorf("%s %v: the original changed:\n before %s\n after  %s", mode, sg, before, after)
			}
			if _, err := os.Stat(dbPath + "-journal"); err == nil {
				t.Errorf("%s %v: a rollback journal appeared", mode, sg)
			}
			ents, _ := os.ReadDir(scratch)
			if sg == syscall.SIGINT && len(ents) != 0 {
				t.Errorf("%s: SIGINT left the copy behind", mode)
			}
			for _, e := range ents { // SIGKILL cannot clean up: the test does
				if !strings.HasPrefix(e.Name(), maskScratchPrefix) {
					t.Errorf("unexpected entry %s in the scratch directory", e.Name())
				}
				if err := maskRemoveScratch(filepath.Join(scratch, e.Name()), scratch); err != nil {
					t.Error(err)
				}
			}
			if _, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount}); code != exitOK {
				t.Errorf("%s %v: the next dry run exited %d", mode, sg, code)
			}
			if after := s5Fingerprint(t, dbPath); after != before {
				t.Errorf("%s %v: the next dry run changed the original", mode, sg)
			}
		}
	}
}

// R5-2 (kills the mutant that drops the no-op rebuild comparison): a stale STORED
// generated value is refused in a row the verb WRITES too, also when the column's
// inputs are not written, with nothing written; golden-FALSE: a fresh one passes.
func TestMaskS5StaleStoredGeneratedInWrittenRowRefused(t *testing.T) {
	for _, follows := range []bool{true, false} {
		dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
		expr := "b||'-1'"
		if follows { // g depends on the cell the verb masks
			expr = "a||'-1'"
		}
		s2Conn(t, dbPath, `CREATE TABLE zz_s(a TEXT, b TEXT, g TEXT AS (`+expr+`) STORED)`,
			`INSERT INTO zz_s(a,b) VALUES ('/home/`+fakeAccount+`/x','k')`)
		stale := strings.Replace(expr, "-1", "-2", 1)
		s2Conn(t, dbPath, `PRAGMA writable_schema=ON`,
			`UPDATE sqlite_master SET sql='CREATE TABLE zz_s(a TEXT, b TEXT, g TEXT AS (`+strings.ReplaceAll(stale, "'", "''")+`) STORED)' WHERE name='zz_s'`)
		g0 := mk3Q(t, dbPath, `SELECT g FROM zz_s`)
		if ic := mk3Q(t, dbPath, `PRAGMA integrity_check`); ic != "ok" {
			t.Fatalf("control: integrity %q", ic)
		}
		out, dcode := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
		r := mk3Apply(t, dbPath)
		if r.code != exitUsage || r.changed || mk3Q(t, dbPath, `SELECT g FROM zz_s`) != g0 {
			t.Errorf("follows=%v: --apply must refuse with nothing written: exit %d changed %v g %q (was %q)", follows, r.code, r.changed, mk3Q(t, dbPath, `SELECT g FROM zz_s`), g0)
		}
		if dcode != exitUsage || !strings.Contains(out, "zz_s") {
			t.Errorf("follows=%v: the dry run must give the same refusal naming the table: exit %d %.300s", follows, dcode, out)
		}
	}
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	s2Conn(t, dbPath, `CREATE TABLE zz_s(a TEXT, b TEXT, g TEXT AS (a||'-1') STORED)`, `INSERT INTO zz_s(a,b) VALUES ('/home/`+fakeAccount+`/x','k')`)
	if _, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount}); code != exitOK {
		t.Errorf("golden-FALSE: a fresh stored value, dry run exit %d", code)
	}
	if r := mk3Apply(t, dbPath); r.code != exitOK || mk3Q(t, dbPath, `SELECT g FROM zz_s`) != "/home/USER/x-1" {
		t.Errorf("golden-FALSE: a fresh stored value that follows a masked cell: exit %d", r.code)
	}
}

// R5-3 (kills the mutants that turn a failed copy, a missing scratch directory or a
// lack of room into exit 0): each way the simulation cannot run is exit 5 and says
// that nothing was simulated; the original is untouched and no copy is left.
func TestMaskS5CouldNotSimulateIsItsOwnExit(t *testing.T) {
	type tc struct {
		name  string
		setup func(t *testing.T, scratch string)
		want  string
	}
	for _, c := range []tc{
		{"no room", func(t *testing.T, _ string) {
			old := maskFreeBytes
			maskFreeBytes = func(string) (uint64, error) { return 1 << 20, nil }
			t.Cleanup(func() { maskFreeBytes = old })
		}, "free"},
		{"free space unreadable", func(t *testing.T, _ string) {
			old := maskFreeBytes
			maskFreeBytes = func(string) (uint64, error) { return 0, fmt.Errorf("statfs refused") }
			t.Cleanup(func() { maskFreeBytes = old })
		}, "statfs refused"},
		{"no scratch directory", func(t *testing.T, scratch string) {
			t.Setenv("HELIX_MASK_SCRATCH", filepath.Join(scratch, "does", "not", "exist"))
		}, "free space"},
		{"copy fails", func(t *testing.T, _ string) {
			old := maskCopyFn
			maskCopyFn = func(string, string) error { return fmt.Errorf("database is locked") }
			t.Cleanup(func() { maskCopyFn = old })
		}, "copy of the database failed"},
	} {
		c := c
		t.Run(c.name, func(t *testing.T) {
			scratch := s5Scratch(t)
			dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
			c.setup(t, scratch)
			before := s5Fingerprint(t, dbPath)
			out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
			if code != exitMaskNotSimulated || !strings.Contains(out, "NOT simulated") || !strings.Contains(out, c.want) {
				t.Errorf("%s: exit %d, want %d with NOT simulated and %q: %.300s", c.name, code, exitMaskNotSimulated, c.want, out)
			}
			if a := s5Fingerprint(t, dbPath); a != before {
				t.Errorf("%s: the original changed:\n before %s\n after  %s", c.name, before, a)
			}
			if c.name != "no scratch directory" {
				s5Empty(t, scratch)
			}
		})
	}
}

// maskRemoveScratch deletes only what the verb made.
func TestMaskS5RemoveScratchRefusals(t *testing.T) {
	base := t.TempDir()
	good := filepath.Join(base, maskScratchPrefix+"x")
	other := filepath.Join(base, "keep")
	for _, d := range []string{good, other} {
		if err := os.Mkdir(d, 0o700); err != nil {
			t.Fatal(err)
		}
	}
	for _, bad := range []string{"", "relative", other, base, "/", filepath.Join(good, ".."), filepath.Join(base, maskScratchPrefix+"x", "sub"), os.Getenv("HOME")} {
		if err := maskRemoveScratch(bad, base); err == nil {
			t.Errorf("maskRemoveScratch(%q) must refuse", bad)
		}
	}
	if _, err := os.Stat(other); err != nil {
		t.Error("a non-scratch directory was deleted")
	}
	if err := maskRemoveScratch(good, base); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(good); !os.IsNotExist(err) {
		t.Error("the scratch directory was not removed")
	}
}

// R5-4 (kills the mutant that makes the dry run skip the migrations): a tracker that
// lacks a column openDB adds. The dry run and --apply must answer the SAME; the
// choice: both migrate (the dry run on its copy), so both succeed; the dry run leaves
// the real file unmigrated and byte-identical.
func TestMaskS5UnmigratedTrackerDryRunAndApplyAgree(t *testing.T) {
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	s5Scratch(t)
	s2Conn(t, dbPath, `ALTER TABLE items DROP COLUMN round`)
	if got := mk3Q(t, dbPath, `SELECT count(*) FROM pragma_table_info('items') WHERE name='round'`); got != "0" {
		t.Skipf("control: the column is still there (%s)", got)
	}
	s5Settle(t, dbPath)
	before := s5Fingerprint(t, dbPath)
	dout, dcode := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
	if s5Fingerprint(t, dbPath) != before {
		t.Error("the dry run changed the original")
	}
	if mk3Q(t, dbPath, `SELECT count(*) FROM pragma_table_info('items') WHERE name='round'`) != "0" {
		t.Error("the dry run migrated the real file")
	}
	r := mk3Apply(t, dbPath)
	if dcode != r.code {
		t.Errorf("dry run exit %d (%.200s), --apply exit %d (%.200s): must be the same", dcode, dout, r.code, r.out)
	}
}

// R5-8 (kills N4f, N4g): the error branches of the simulation. The copy is locked by
// a second connection so the write transaction cannot begin: the dry run answers
// exit 1 naming it (never exit 0); a failure of the decoded-check stage on the copy
// answers exit 4 (never exit 0).
func TestMaskS5SimulationErrorBranches(t *testing.T) {
	s5Scratch(t)
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	var lock *sql.DB
	var cpPath string
	maskDryRunHook = func(cp string) { cpPath = cp }
	maskBeforeWrite = func() { // after the migrations, right before the write transaction begins
		var err error
		if lock, err = sql.Open("sqlite3", cpPath); err != nil {
			t.Error(err)
			return
		}
		lock.SetMaxOpenConns(1)
		if _, err = lock.Exec(`BEGIN IMMEDIATE`); err != nil {
			t.Error(err)
		}
	}
	out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
	maskDryRunHook, maskBeforeWrite = nil, nil
	if lock != nil {
		lock.Close()
	}
	if code != exitUsage || !strings.Contains(out, "begin") {
		t.Errorf("a copy that cannot be written: exit %d, want %d naming begin: %s", code, exitUsage, s5Tail(out))
	}
	maskStageHook = func(stage string) error {
		if stage == "decoded-check" {
			return fmt.Errorf("injected decoded-check failure")
		}
		return nil
	}
	out, code = maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
	maskStageHook = nil
	if code != exitMaskResidue || !strings.Contains(out, "injected decoded-check failure") {
		t.Errorf("a decoded-check error on the copy: exit %d, want %d: %s", code, exitMaskResidue, s5Tail(out))
	}
}

// the tests above must not leave scratch behind in the real temp dir
func TestMaskS5NoStrayScratchInTempDir(t *testing.T) {
	var stray []string
	filepath.WalkDir(os.TempDir(), func(p string, d fs.DirEntry, err error) error {
		if err == nil && d.IsDir() && strings.HasPrefix(d.Name(), maskScratchPrefix) {
			stray = append(stray, p)
		}
		if d != nil && d.IsDir() && p != os.TempDir() {
			return filepath.SkipDir
		}
		return nil
	})
	if len(stray) > 0 {
		t.Errorf("stray scratch directories: %v", stray)
	}
}

// R5-3 (kills the mutant that drops the changed-while-copied check): a writer that
// touches the file while it is copied makes the copy untrustworthy; not simulated.
func TestMaskS5FileChangedWhileCopiedIsNotSimulated(t *testing.T) {
	scratch := s5Scratch(t)
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	old := maskCopyFn
	maskCopyFn = func(src, dst string) error {
		err := old(src, dst)
		if src == dbPath { // a writer grows the real file after it was read
			f, e := os.OpenFile(src, os.O_WRONLY|os.O_APPEND, 0)
			if e == nil {
				f.Write(make([]byte, 4096))
				f.Close()
			}
		}
		return err
	}
	defer func() { maskCopyFn = old }()
	out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
	if code != exitMaskNotSimulated || !strings.Contains(out, "changed while it was copied") {
		t.Errorf("exit %d, want %d: %s", code, exitMaskNotSimulated, s5Tail(out))
	}
	s5Empty(t, scratch)
}

// R5-3 (kills S5c): a simulation that finished but whose copy could not be deleted is
// reported, never exit 0 with a copy of the data left behind unannounced.
func TestMaskS5ScratchNotDeletableIsNotSimulated(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("permissions do not stop root")
	}
	scratch := s5Scratch(t)
	dbPath, _ := seedNamed(t, filepath.Join(t.TempDir(), "repo"))
	var stuck string
	maskDryRunHook = func(cp string) {
		sub := filepath.Join(filepath.Dir(cp), "stuck")
		os.Mkdir(sub, 0o700)
		os.WriteFile(filepath.Join(sub, "f"), []byte("x"), 0o600)
		os.Chmod(sub, 0o500)
		stuck = sub
	}
	out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
	maskDryRunHook = nil
	if stuck != "" {
		os.Chmod(stuck, 0o700)
	}
	ents, _ := os.ReadDir(scratch)
	for _, e := range ents {
		maskRemoveScratch(filepath.Join(scratch, e.Name()), scratch)
	}
	if code != exitMaskNotSimulated || !strings.Contains(out, "could not be deleted") {
		t.Errorf("exit %d, want %d naming the copy that stayed: %s", code, exitMaskNotSimulated, s5Tail(out))
	}
}
