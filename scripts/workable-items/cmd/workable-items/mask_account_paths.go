// mask_account_paths.go — the `mask-account-paths` subcommand (CON-584).
//
// A local operator account name that reached tracker cells cannot be removed by
// any other verb: they rewrite single fields through their own rules, none
// reaches history reasons or block details, and raw SQL is not allowed
// (§11.4.93). This verb rewrites every text cell of every table (the walk reads
// the schema, so a new column is covered without an edit here):
//
//   - a path under --repo-root becomes repo-relative, only where the root
//     begins a path: at the start of a value or after a delimiter;
//   - every other occurrence of the account name becomes USER.
//
// A rest that would read differently on its own (maskRestChangesMeaning, ".",
// "..") keeps its root; with nested roots the longest one decides.
//
// --repo-root must be an absolute path other than "/". Each affected item gets
// one `Updated` history row naming the columns (and the rewritten item_history
// rows), never the value that was there, and its last_modified moves. The
// reproduction/investigation stamps do not: they are part of the body record
// lines, and this verb rewrites text, not state. A rewrite after which
// `validate` reports something new is rolled back. Inside the same transaction
// every record is rebuilt from its declared columns and every index from its table
// (a field no declared column reads would otherwise be copied by VACUUM). The file
// is then VACUUMed, and the rebuilt pages are moved from the -wal into the main
// file (the file git stores) by a TRUNCATE checkpoint; when another connection
// stops that, the verb says so (exit 4). The main file is then checked: the
// decoded content, its raw bytes, and every b-tree payload read from the pages
// (overflow chains reassembled, every field of every record, index keys included),
// also when no cell needed a rewrite (the rebuild is unconditional under --apply).
// None of these checks proves the file free of the name in a structure nobody
// listed; they are the ones the verb was written and tested for. Without
// --apply the real file is never opened through SQLite: the dry run copies it into a private
// scratch directory and runs the whole --apply path on the copy; each changed line is listed old -> new with the
// name shown as <U>. A value it cannot rewrite (a blob or a text cell that holds the
// name in UTF-8 or UTF-16 beyond what a UTF-8 rewrite removes, a WITHOUT ROWID table,
// a result that still holds the name) refuses the whole run, and so does a database
// whose integrity check does not report ok.
//
// Exit: 0 done (or dry run); 1 refused, nothing written by the rewrite;
// 5 (dry run only) the simulation could not run, only the plan was made;
// 4 the rewrite is committed or was not needed, but the file may still hold the
// name.
package main

import (
	"crypto/sha256"
	"database/sql"
	"encoding/binary"
	"encoding/hex"
	"flag"
	"fmt"
	"io"
	"math"
	"net/url"
	"os"
	"os/signal"
	"os/user"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"unicode"
	"unicode/utf16"
	"unicode/utf8"
)

// exitMaskResidue: --apply ended with the name still (possibly) in the file.
const exitMaskResidue = 4

// genericAccounts are names too common to be told apart from ordinary text;
// the same list the path gate refuses.
var genericAccounts = map[string]bool{"root": true, "user": true, "admin": true, "runner": true, "build": true, "ubuntu": true}

type maskRoots []string

func (r *maskRoots) String() string     { return strings.Join(*r, ",") }
func (r *maskRoots) Set(v string) error { *r = append(*r, v); return nil }

type maskChange struct {
	table, column, atmID, old, value string
	rowid                            int64
	rid                              string // the row-id alias this table is read and written by
}

func runMaskAccountPaths(args []string) { os.Exit(maskAccountPathsCmd(args)) }

func maskAccountPathsCmd(args []string) int {
	fs := flag.NewFlagSet("mask-account-paths", flag.ContinueOnError)
	dbPath := fs.String("db", "", "path to the workable-items SQLite DB (required)")
	account := fs.String("account", os.Getenv("HELIX_LOCAL_USER"), "account name to mask (default: the running OS account)")
	apply := fs.Bool("apply", false, "write the changes (default: report only)")
	var roots maskRoots
	fs.Var(&roots, "repo-root", "checkout path to make repo-relative (repeatable)")
	if err := fs.Parse(args); err != nil {
		return exitUsage
	}
	var nameRE *regexp.Regexp // set below; messages quote paths, which may hold the name
	report := func(code int, format string, a ...any) int {
		msg := fmt.Sprintf(format, a...)
		if nameRE != nil {
			msg = nameRE.ReplaceAllLiteralString(msg, "<U>")
		}
		fmt.Fprintln(os.Stderr, "mask-account-paths: "+msg)
		return code
	}
	fail := func(format string, a ...any) int { return report(exitUsage, format, a...) }
	residue := func(format string, a ...any) int { return report(exitMaskResidue, format, a...) }
	if *dbPath == "" {
		return fail("--db is required")
	}
	name := *account
	if name == "" {
		u, err := user.Current()
		if err != nil {
			return fail("cannot read the account name; pass --account")
		}
		name = u.Username
	}
	if len(name) < 3 || genericAccounts[strings.ToLower(name)] {
		return fail("the account name is too short or too generic to mask safely")
	}
	if unusableText(name) {
		return fail("the account name holds a control character or invalid UTF-8")
	}
	nameRE = maskNameRE(name)
	if nameRE.MatchString(maskName) {
		return fail("the account name is part of the replacement %s", maskName)
	}
	for i, r := range roots {
		if !filepath.IsAbs(r) || filepath.Clean(r) == "/" || unusableText(r) {
			return fail("--repo-root %q must be an absolute path other than /, without control characters", r)
		}
		roots[i] = filepath.Clean(r)
	}
	// openDB creates what is missing; a mistyped --db must not. A "?" would cut
	// the path openDB builds its connection string from.
	abs := resolveInvocationRelative(*dbPath)
	if !filepath.IsAbs(abs) { // PWD unset or unusable: the working directory decides
		if a, err := filepath.Abs(abs); err == nil {
			abs = a
		}
	}
	if strings.Contains(abs, "?") {
		return fail("--db %s: a path holding \"?\" cannot be opened safely", *dbPath)
	}
	if st, err := os.Stat(abs); err != nil || !st.Mode().IsRegular() {
		return fail("--db %s is not an existing database file", *dbPath)
	}
	// Plan on a read-only handle: openDB creates schema and runs migrations, so
	// a dry run and a refused run must never reach it. This plan only reports
	// and decides whether there is anything to do; the plan that is WRITTEN is
	// made again inside the write transaction (see writeMask).
	// A dry run never opens the real file through SQLite at all (R5-1): even a
	// read-only open of a WAL database creates its -wal and -shm files beside it. It
	// copies the file (and its -wal) into a private scratch directory and plans and
	// simulates on the copy.
	dbFile := abs
	var scratchDone func() error
	if !*apply {
		cp, done, code, msg := maskDryCopy(abs)
		if code != exitOK {
			if code == exitMaskNotSimulated {
				return report(code, "dry run NOT simulated, nothing was checked: %s", msg)
			}
			return report(code, "%s", msg)
		}
		dbFile, scratchDone = cp, done
		defer done()
	}
	ro, err := sql.Open("sqlite3", (&url.URL{Scheme: "file", Path: dbFile}).String()+"?mode=ro")
	if err != nil {
		return fail("%v", err)
	}
	defer ro.Close()
	if *apply { // a dry run only reads, whatever the file is
		if err := requireTrackerSchema(ro); err != nil {
			return fail("--db %s: %v%s", *dbPath, err, maskHotJournalHint(abs, err))
		}
	}
	changes, err := planMask(ro, nameRE, roots)
	if err != nil {
		return fail("%v%s", err, maskHotJournalHint(abs, err))
	}
	perColumn, perItem := maskCounts(changes)
	fmt.Printf("mask-account-paths: %d cell(s) in %d item(s) hold the account name%s\n",
		len(changes), len(perItem), countList(perColumn))
	if !*apply {
		for _, c := range changes {
			printMaskChange(c, nameRE)
		}
		// The same verdict as --apply (S3-4 class, R4-5, R5-1): the WHOLE apply path
		// runs on the private copy, never on the file itself, so no SQLite behaviour
		// (cache spill, journal, lock, migration, VACUUM, checkpoint) can reach the real
		// file. Only for a tracker schema, the only one --apply accepts.
		code, msg := exitOK, ""
		if requireTrackerSchema(ro) == nil {
			ro.Close()
			code, msg = maskDryRun(dbFile, nameRE, roots, name, len(changes))
		}
		if derr := scratchDone(); derr != nil && code == exitOK {
			code, msg = exitMaskNotSimulated, "the scratch copy could not be deleted: "+derr.Error()
		}
		switch code {
		case exitOK:
			return exitOK
		case exitMaskNotSimulated:
			return report(code, "dry run NOT simulated, only the plan above was made: %s", msg)
		}
		return report(code, "dry run, the same would happen with --apply: %s", msg)
	}
	if err := ro.Close(); err != nil {
		return fail("close: %v", err)
	}
	return maskExecute(abs, name, nameRE, roots, len(changes), func(s string) { fmt.Println(s) }, fail, residue)
}

// maskExecute is the whole --apply path from the migrations to the last check.
// --apply runs it on the file, the dry run on a private copy, so both are the same
// code and cannot answer differently. out receives the progress lines, fail and
// residue the refusals (exit 1) and the after-commit findings (exit 4).
func maskExecute(abs, name string, nameRE *regexp.Regexp, roots []string, nChanges int,
	out func(string), fail, residue func(string, ...any) int) int {
	// One write handle for both cases. With nothing to rewrite there is no migration
	// (openDB would create what is missing); with cells to rewrite the migrations
	// run first and on their own handle, and whatever they move is read again inside
	// the write transaction. _txlock=immediate: the write lock is taken at BEGIN, so
	// nothing can commit between the plan inside the transaction and its write.
	if nChanges > 0 {
		mig, err := openDB(abs)
		if err == nil {
			err = mig.Close()
		}
		if err != nil {
			return fail("%v", err)
		}
	}
	db, err := sql.Open(maskDriver, abs+"?_foreign_keys=on&_txlock=immediate")
	if err != nil {
		return fail("%v", err)
	}
	defer db.Close()
	// ONE transaction, also when no cell needs a rewrite: the records are rebuilt
	// from their declared columns (S3-1) before the rebuild below, and a refusal
	// there leaves the file as it was.
	written, code := writeMask(db, abs, nameRE, roots, fail)
	if code != exitOK {
		return code
	}
	if written > 0 {
		out(fmt.Sprintf("mask-account-paths: %d cell(s) rewritten in one transaction", written))
	}
	// Everything from here on happens AFTER the commit: whatever goes wrong, the
	// rewrite is on disk, so the answer is exit 4 and never exit 1 (S3-3). The stages
	// run through ONE loop with ONE error site, so no stage can answer differently.
	// The file git stores is what is certified: the rebuild, then the checkpoint that
	// moves the rebuilt pages from the -wal into the main file (S3-2), then the
	// decoded content, then the main file's raw bytes and its b-tree payloads.
	for _, st := range []struct {
		name string
		run  func() (found string, err error)
	}{
		{"vacuum", func() (string, error) {
			_, err := db.Exec(`VACUUM`)
			if maskVacuumFault != nil {
				err = maskVacuumFault()
			}
			if err != nil {
				return "", fmt.Errorf("VACUUM failed, the file may still hold the name: %w", err)
			}
			return "", nil
		}},
		{"checkpoint", func() (string, error) { return maskCheckpoint(db) }},
		{"decoded-check", func() (string, error) {
			where, err := maskLogicalResidue(db, nameRE)
			if where != "" && err == nil {
				where = "the name is still present in " + where + ", which this verb does not rewrite"
			}
			return where, err
		}},
		{"close", func() (string, error) {
			if err := db.Close(); err != nil {
				return "", fmt.Errorf("close: %w", err)
			}
			return "", nil
		}},
		{"raw-search", func() (string, error) {
			if maskAfterRebuild != nil {
				maskAfterRebuild(abs)
			}
			held, err := maskResidue(abs, name)
			if held != "" && err == nil {
				held = "the name is still present in the bytes of " + held
			}
			return held, err
		}},
		{"btree-gate", func() (string, error) { return maskBtreeResidue(abs, nameRE) }},
	} {
		found, err := st.run()
		if err == nil && maskStageHook != nil {
			err = maskStageHook(st.name)
		}
		if err != nil {
			return residue("%s: %v", st.name, err)
		}
		if found != "" {
			return residue("%s: %s", st.name, found)
		}
	}
	out("mask-account-paths: masked, database rebuilt and checkpointed; no occurrence found in the schema text, in any decoded cell, in any b-tree payload of the main file (overflow chains reassembled, index keys included) or in its raw bytes (UTF-8 and UTF-16 either order at any offset, Unicode case folded)")
	return exitOK
}

// maskCounts groups a plan per column and per item.
func maskCounts(changes []maskChange) (map[string]int, map[string]map[string]int) {
	perColumn, perItem := map[string]int{}, map[string]map[string]int{}
	for _, c := range changes {
		col := c.table + "." + c.column
		perColumn[col]++
		if c.atmID != "" {
			if perItem[c.atmID] == nil {
				perItem[c.atmID] = map[string]int{}
			}
			perItem[c.atmID][col]++
		}
	}
	return perColumn, perItem
}

// requireTrackerSchema refuses a database that is not a workable-items tracker
// (an items table with the identity columns), before anything opens it for
// writing: openDB would otherwise create the tracker schema inside it.
func requireTrackerSchema(db *sql.DB) error {
	rows, err := db.Query(`SELECT name FROM pragma_table_info('items')`)
	if err != nil {
		return err
	}
	defer rows.Close()
	have := map[string]bool{}
	for rows.Next() {
		var n string
		if err := rows.Scan(&n); err != nil {
			return err
		}
		have[n] = true
	}
	if err := rows.Err(); err != nil {
		return err
	}
	for _, c := range []string{"atm_id", "type", "status", "title"} {
		if !have[c] {
			return fmt.Errorf("not a workable-items tracker database (no items table with column %s); refusing to touch it", c)
		}
	}
	return nil
}

// maskBeforeWrite is a test seam: called once, right before the write
// transaction begins, so a test can commit a concurrent edit in that window.
var maskBeforeWrite func()

// maskDuringPlan is a test seam: called at the end of every planMask, so a test
// can commit a concurrent edit inside the plan window itself.
var maskDuringPlan func()

// maskAfterPlan is a test seam: called once inside the write transaction, after
// the plan was read, so a test can prove no other writer gets in from here on.
var maskAfterPlan func()

// maskAfterCellWrites is a test seam: called inside the write transaction right
// after the planned cells were written, so a test can make an unplanned change
// the invariant must see.
var maskAfterCellWrites func(*sql.Tx)

// maskAfterStamps is a test seam: called inside the write transaction after the
// LAST write of the verb (cells, stamps, audit rows), so a test can change any
// cell, allowed or not, the way a late foreign-key action would.
var maskAfterStamps func(*sql.Tx)

// maskDriver is the database/sql driver name the write handle is opened with
// (a test registers a counting wrapper under another name).
var maskDriver = "sqlite3"

// maskAfterRebuild is a test seam: called once after the rebuild and the close,
// right before the raw search, so a test can leave the name in the raw bytes
// where the decoded content does not hold it.
var maskAfterRebuild func(path string)

// maskStageHook is a test seam: called after each stage that follows the commit
// (vacuum, checkpoint, decoded-check, close, raw-search, btree-gate) with its name;
// an error it returns is treated as that stage's own failure.
var maskStageHook func(stage string) error

// maskVacuumFault, when set, replaces the result of the VACUUM statement (a tests' seam:
// a VACUUM that really fails, as on a full disk, must end exit 4 as well).
var maskVacuumFault func() error

// maskBeforeCommit is a test seam: called once, right before the commit.
var maskBeforeCommit func()

// writeMask begins ONE transaction that holds the write lock from BEGIN (db
// must be opened with _txlock=immediate), hands it, and only it, to applyMask,
// and commits. applyMask has no *sql.DB, so plan and writes cannot be split
// over two transactions. It returns the number of cells rewritten (0: nothing
// to do, nothing written).
func writeMask(db *sql.DB, abs string, nameRE *regexp.Regexp, roots []string,
	fail func(string, ...any) int) (int, int) {
	if maskBeforeWrite != nil {
		maskBeforeWrite()
	}
	tx, err := db.Begin()
	if err != nil {
		return 0, fail("begin: %v", err)
	}
	defer tx.Rollback()
	n, err := applyMask(tx, abs, nameRE, roots)
	if err != nil {
		return 0, fail("%v", err)
	}
	if maskBeforeCommit != nil && n > 0 {
		maskBeforeCommit()
	}
	if err := tx.Commit(); err != nil {
		return 0, fail("commit: %v", err)
	}
	return n, exitOK
}

// maskHotJournalHint names the cause when a read fails with "readonly database"
// and a rollback journal is next to the file: a writer died before it finished and
// the journal must be played back by a writer (after a backup, §9.2) before this
// verb can read the file. It changes nothing.
func maskHotJournalHint(abs string, err error) string {
	if err == nil || !strings.Contains(err.Error(), "readonly database") {
		return ""
	}
	if st, e := os.Stat(abs + "-journal"); e == nil && st.Size() > 0 {
		return " (a rollback journal " + filepath.Base(abs) + "-journal is next to the file: an earlier writer did not finish; back the file up, then open it once with a writer so the journal is played back)"
	}
	return ""
}

// exitMaskNotSimulated: the dry run could not run the apply path on a copy (no
// room, the copy failed, a writer holds the file). Only the plan was made; this
// is never the same answer as "nothing to report" (R5-3).
const exitMaskNotSimulated = 5

// maskDryRunHook is a test seam: called once with the scratch copy's path after
// the copy is made and before the apply path runs on it.
var maskDryRunHook func(copyPath string)

// maskScratchPrefix names every scratch directory the dry run creates.
const maskScratchPrefix = "mask-dry-"

// maskScratchBase is where the copy is made: HELIX_MASK_SCRATCH, else the
// system temp directory.
func maskScratchBase() string {
	if d := os.Getenv("HELIX_MASK_SCRATCH"); d != "" {
		return d
	}
	return os.TempDir()
}

// maskFreeBytes is the free space of the volume holding dir (a seam for tests).
var maskFreeBytes = func(dir string) (uint64, error) {
	var st syscall.Statfs_t
	if err := syscall.Statfs(dir, &st); err != nil {
		return 0, err
	}
	return uint64(st.Bavail) * uint64(st.Bsize), nil
}

// maskRemoveScratch deletes a scratch directory this process made and nothing
// else: the path must be absolute, a direct child of the scratch base, and carry
// the scratch prefix; anything else is left alone (the same discipline as
// safe_rm_rf of the shell side, §11.4.287).
func maskRemoveScratch(dir, base string) error {
	if dir == "" || !filepath.IsAbs(dir) || filepath.Clean(dir) != dir {
		return fmt.Errorf("refusing to delete %q: not a clean absolute path", dir)
	}
	if filepath.Dir(dir) != filepath.Clean(base) || !strings.HasPrefix(filepath.Base(dir), maskScratchPrefix) {
		return fmt.Errorf("refusing to delete %q: not a scratch directory of this verb", dir)
	}
	return os.RemoveAll(dir)
}

// maskCopyFn is a test seam for the copy step.
var maskCopyFn = maskCopyFile

// maskCopyFile copies src to dst byte for byte.
func maskCopyFile(src, dst string) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()
	out, err := os.OpenFile(dst, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0o600)
	if err != nil {
		return err
	}
	if _, err := io.Copy(out, in); err != nil {
		out.Close()
		return err
	}
	return out.Close()
}

// maskDryCopy makes the private copy a dry run works on: the database file and its
// -wal, copied after the free space of the scratch volume was checked, into a
// 0700 directory made for this run. done deletes the directory (and stops the
// interrupt handler); an interrupted run (SIGINT, SIGTERM) deletes it too. A hot
// rollback journal is refused as before (exit 1, named); a file whose size or
// time changed while it was copied is not simulated.
func maskDryCopy(abs string) (cp string, done func() error, code int, msg string) {
	if st, err := os.Stat(abs + "-journal"); err == nil && st.Size() > 0 {
		return "", nil, exitUsage, "--db " + filepath.Base(abs) + ": " + strings.Trim(maskHotJournalHint(abs, fmt.Errorf("readonly database")), " ()")
	}
	base := maskScratchBase()
	stat := func() (string, int64) {
		var sig strings.Builder
		var need int64
		for _, sfx := range []string{"", "-wal"} {
			if st, err := os.Stat(abs + sfx); err == nil {
				fmt.Fprintf(&sig, "%s:%d:%d;", sfx, st.Size(), st.ModTime().UnixNano())
				need += st.Size()
			}
		}
		return sig.String(), need
	}
	sig0, size := stat()
	// the copy, VACUUM's temporary file and the rebuilt pages: three times the size, plus room
	need := size*3 + 64<<20
	free, err := maskFreeBytes(base)
	if err != nil {
		return "", nil, exitMaskNotSimulated, fmt.Sprintf("cannot read the free space of %s: %v", base, err)
	}
	if free < uint64(need) {
		return "", nil, exitMaskNotSimulated, fmt.Sprintf("%s has %d bytes free, the copy needs %d; set HELIX_MASK_SCRATCH to a volume with room", base, free, need)
	}
	dir, err := os.MkdirTemp(base, maskScratchPrefix)
	if err != nil {
		return "", nil, exitMaskNotSimulated, fmt.Sprintf("cannot make a scratch directory: %v", err)
	}
	stop := make(chan struct{})
	sig := make(chan os.Signal, 1)
	signal.Notify(sig, os.Interrupt, syscall.SIGTERM)
	go func() { // an interrupted dry run leaves no copy behind; the real file was never opened
		select {
		case <-sig:
			maskRemoveScratch(dir, base)
			os.Exit(130)
		case <-stop:
		}
	}()
	var once sync.Once
	done = func() (err error) {
		once.Do(func() {
			signal.Stop(sig)
			close(stop)
			err = maskRemoveScratch(dir, base)
		})
		return err
	}
	cp = filepath.Join(dir, filepath.Base(abs))
	if strings.Contains(cp, "?") {
		done()
		return "", nil, exitMaskNotSimulated, "the scratch path holds \"?\""
	}
	for _, sfx := range []string{"", "-wal"} {
		if _, err := os.Stat(abs + sfx); err != nil {
			continue
		}
		if err := maskCopyFn(abs+sfx, cp+sfx); err != nil {
			done()
			return "", nil, exitMaskNotSimulated, "copy of the database failed: " + err.Error()
		}
	}
	if sig1, _ := stat(); sig1 != sig0 {
		done()
		return "", nil, exitMaskNotSimulated, "the database changed while it was copied (another writer is active); run again when it is quiet"
	}
	return cp, done, exitOK, ""
}

// maskDryRun answers what --apply would answer: it runs the apply path on the private
// copy cp (made by maskDryCopy).
func maskDryRun(cp string, nameRE *regexp.Regexp, roots []string, name string, nChanges int) (int, string) {
	if maskDryRunHook != nil {
		maskDryRunHook(cp)
	}
	var out string
	set := func(c int) func(string, ...any) int {
		return func(format string, a ...any) int { out = fmt.Sprintf(format, a...); return c }
	}
	code := maskExecute(cp, name, nameRE, roots, nChanges, func(string) {}, set(exitUsage), set(exitMaskResidue))
	if code != exitOK {
		return code, strings.ReplaceAll(out, filepath.Dir(cp)+string(filepath.Separator), "")
	}
	return exitOK, ""
}

// applyMask plans, writes, audits and validates inside tx, which it neither
// commits nor replaces. Every value the rewrite is decided on is read here.
func applyMask(tx *sql.Tx, abs string, nameRE *regexp.Regexp, roots []string) (int, error) {
	changes, err := planMask(tx, nameRE, roots)
	if err != nil {
		return 0, fmt.Errorf("plan: %w", err)
	}
	if len(changes) == 0 {
		// No cell to rewrite: the records are still rebuilt from their declared
		// columns, and the cells must come out exactly as they went in.
		if err := requireForeignKeysOn(tx); err != nil {
			return 0, err
		}
		snap, err := snapshotCells(tx)
		if err != nil {
			return 0, fmt.Errorf("snapshot before the rebuild: %w", err)
		}
		if err := reencodeRecords(tx); err != nil {
			return 0, err
		}
		after, err := snapshotCells(tx)
		if err != nil {
			return 0, fmt.Errorf("snapshot after the rebuild: %w", err)
		}
		if err := verifyFinalState(snap, after); err != nil {
			return 0, err
		}
		if held, err := storedGeneratedHoldName(tx, nameRE); err != nil {
			return 0, err
		} else if held != "" {
			return 0, fmt.Errorf("refused, nothing written: stored generated column %s holds the name and no rewrite of a cell removes it", held)
		}
		return 0, nil
	}
	if maskAfterPlan != nil {
		maskAfterPlan()
	}
	// A stored generated value that is stale BEFORE the verb writes anything is
	// refused in every row, written or not (R5-2, R4-4): the records are rebuilt
	// once without any masking and every cell is compared with its value before;
	// whatever a stored generated column recomputes to differently is stale. Only
	// after that does the plan's own expectation free the generated columns of the
	// rows it writes, and what it frees is then known to be the plan's doing.
	if err := requireForeignKeysOn(tx); err != nil {
		return 0, err
	}
	preSnap, err := snapshotCells(tx)
	if err != nil {
		return 0, fmt.Errorf("snapshot before the no-op rebuild: %w", err)
	}
	if err := reencodeRecords(tx); err != nil {
		return 0, err
	}
	preAfter, err := snapshotCells(tx)
	if err != nil {
		return 0, fmt.Errorf("snapshot after the no-op rebuild: %w", err)
	}
	if err := verifyFinalState(preSnap, preAfter); err != nil {
		return 0, err
	}
	// The database features the verb cannot fully analyse were refused by
	// planMask (requireAnalysableDatabase): no foreign key, trigger, virtual or
	// shadow table, WITHOUT ROWID table or non-UTF-8 text. What is left is a set of
	// plain rowid tables, so every write below is a plain UPDATE or INSERT; the
	// verification does not trust that, it compares every cell (R6).
	_, perItem := maskCounts(changes)
	if err := requireForeignKeysOn(tx); err != nil {
		return 0, err
	}
	// Everything the verb itself writes must be known before the first write: the
	// rows its stamps touch, the history rows it adds, the sequence row of the
	// history table. A cell whose atm_id names no item would get an audit row for
	// something that is not an item (R4-4): refused here.
	stampRows, err := stampTargets(tx, perItem)
	if err != nil {
		return 0, err
	}
	hist, err := historyPlan(tx)
	if err != nil {
		return 0, err
	}
	_, before, _, err := validateViolations(tx, abs)
	if err != nil {
		return 0, fmt.Errorf("validate before the rewrite: %w", err)
	}
	var stamp string // one time for every stamp and audit row: the expectation names it
	if err := tx.QueryRow(`SELECT datetime('now')`).Scan(&stamp); err != nil || len(stamp) != 19 {
		return 0, fmt.Errorf("cannot read the time (%q): %v", stamp, err)
	}
	// Final-state verification (R3-1, R4-1, R5-1, R6): the expected final value of
	// EVERY cell of EVERY table is computed here, from the snapshot before the
	// first write and the plan, never from what the writes did; after the last
	// write every cell is compared with it. Allowed cells are checked for their
	// final value too. RowsAffected and a read-back right after a write cannot see
	// what a later write changed; a snapshot of the end state can.
	snapBefore, err := snapshotCells(tx)
	if err != nil {
		return 0, fmt.Errorf("snapshot before the rewrite: %w", err)
	}
	audits := make([]auditRow, 0, len(perItem))
	historyRows := map[string][]int64{}
	for _, c := range changes {
		if c.table == "item_history" {
			if ids := historyRows[c.atmID]; len(ids) == 0 || ids[len(ids)-1] != c.rowid {
				historyRows[c.atmID] = append(ids, c.rowid)
			}
		}
	}
	for i, id := range maskKeys(perItem) {
		reason := "local account paths masked by mask-account-paths" + countList(perItem[id])
		if ids := historyRows[id]; len(ids) > 0 {
			text := make([]string, len(ids))
			for i, n := range ids {
				text[i] = strconv.FormatInt(n, 10)
			}
			reason += "; item_history rows rewritten: " + strings.Join(text, ",")
		}
		audits = append(audits, auditRow{id: hist.nextID + int64(i), atmID: id, reason: reason})
	}
	expected, err := expectedFinalState(snapBefore, changes, stampRows, hist, audits, stamp)
	if err != nil {
		return 0, err
	}
	for _, c := range changes {
		if err := writeCell(tx, c); err != nil {
			return 0, err
		}
	}
	if maskAfterCellWrites != nil {
		maskAfterCellWrites(tx)
	}
	if held, err := storedGeneratedHoldName(tx, nameRE); err != nil {
		return 0, err
	} else if held != "" {
		return 0, fmt.Errorf("refused, nothing written: stored generated column %s would still hold the name", held)
	}
	for _, c := range changes {
		if c.table == "meta" {
			if err := expectOneRow(tx, `UPDATE OR ABORT meta SET last_modified=? WHERE `+c.rid+`=?`, stamp, c.rowid); err != nil {
				return 0, fmt.Errorf("stamp meta: %w", err)
			}
		}
	}
	for _, a := range audits {
		if err := stampItem(tx, a.atmID, len(stampRows[a.atmID]), stamp); err != nil {
			return 0, err
		}
		if err := writeAudit(tx, a, stamp); err != nil {
			return 0, err
		}
	}
	if maskAfterStamps != nil {
		maskAfterStamps(tx)
	}
	// The last write: every record is rebuilt from its declared columns and every
	// index from its table, BEFORE the final-state check, so what VACUUM copies is
	// what that check compared (S3-1).
	if err := reencodeRecords(tx); err != nil {
		return 0, err
	}
	snapAfter, err := snapshotCells(tx)
	if err != nil {
		return 0, fmt.Errorf("snapshot after the rewrite: %w", err)
	}
	if err := verifyFinalState(expected, snapAfter); err != nil {
		return 0, err
	}
	_, after, _, err := validateViolations(tx, abs)
	if err != nil {
		return 0, fmt.Errorf("validate after the rewrite: %w", err)
	}
	if added := newViolations(before, after, nameRE, roots); len(added) > 0 {
		return 0, fmt.Errorf("refused, nothing written: the rewrite would add %d validate violation(s):\n  %s",
			len(added), strings.Join(added, "\n  "))
	}
	return len(changes), nil
}

// stampItem moves last_modified of the items row(s) of one item to stamp; it
// must touch exactly the rows found beforehand.
func stampItem(tx *sql.Tx, id string, want int, stamp string) error {
	res, err := tx.Exec(`UPDATE OR ABORT items SET last_modified=? WHERE atm_id=?`, stamp, id)
	if err != nil {
		return fmt.Errorf("stamp %s: %w", id, err)
	}
	if n, err := res.RowsAffected(); err != nil || n != int64(want) {
		return fmt.Errorf("refused, nothing written: the stamp of %s touched %d row(s), expected %d (err %v)", id, n, want, err)
	}
	return nil
}

// auditRow is the one `Updated` history row of an affected item, fully decided
// before the first write (id included: the expectation names every cell).
type auditRow struct {
	id            int64
	atmID, reason string
}

// writeAudit adds the audit row. OR ABORT: a table's own ON CONFLICT REPLACE must
// not delete a history row to make room for it (R4-1). Every column is written
// explicitly, so the final state of the row is known.
func writeAudit(tx *sql.Tx, a auditRow, stamp string) error {
	if _, err := tx.Exec(`INSERT OR ABORT INTO item_history
		(id, atm_id, event_type, by, on_date, reason, evidence_path, occurred_at, occurred_at_source, created_at)
		VALUES (?,?,?,?,?,?,NULL,NULL,'UNKNOWN',?)`,
		a.id, a.atmID, "Updated", "AI", stamp[:10], a.reason, stamp); err != nil {
		return fmt.Errorf("audit history for %s: %w", a.atmID, err)
	}
	return nil
}

// expectOneRow runs an UPDATE and requires that it touched exactly one row.
func expectOneRow(tx *sql.Tx, q string, args ...any) error {
	res, err := tx.Exec(q, args...)
	if err != nil {
		return err
	}
	n, err := res.RowsAffected()
	if err != nil {
		return err
	}
	if n != 1 {
		return fmt.Errorf("refused, nothing written: the statement touched %d rows, not 1", n)
	}
	return nil
}

// writeCell writes one planned cell and reads it back. OR ABORT: a table's own
// ON CONFLICT REPLACE must not delete another row to make room (RowsAffected
// does not count such deletions); a collision refuses the run instead. It must touch exactly
// the one row it was read from, and come back as TEXT equal to the masked value.
// A column whose affinity converts the text (INT, REAL, NUMERIC, DATE...) would
// change the value or its storage class, so the whole run is refused.
func writeCell(tx *sql.Tx, c maskChange) error {
	t, col := quoteIdent(c.table), quoteIdent(c.column)
	if err := expectOneRow(tx, `UPDATE OR ABORT `+t+` SET `+col+`=? WHERE `+c.rid+`=?`, c.value, c.rowid); err != nil {
		return fmt.Errorf("update %s.%s: %w", c.table, c.column, err)
	}
	var kind string
	var got sql.NullString
	if err := tx.QueryRow(`SELECT typeof(`+col+`), CASE WHEN typeof(`+col+`)='text' THEN `+col+`||'' END FROM `+t+
		` WHERE `+c.rid+`=?`, c.rowid).Scan(&kind, &got); err != nil {
		return fmt.Errorf("read back %s.%s: %w", c.table, c.column, err)
	}
	if kind != "text" || !got.Valid || got.String != c.value {
		return fmt.Errorf("refused, nothing written: %s.%s would not keep the masked text (stored as %s): the column affinity converts it",
			c.table, c.column, kind)
	}
	return nil
}

// rowidAlias returns the first row-id name no declared column shadows.
func rowidAlias(names []string) (string, bool) {
	for _, a := range []string{"rowid", "_rowid_", "oid"} {
		taken := false
		for _, n := range names {
			if strings.EqualFold(n, a) {
				taken = true
			}
		}
		if !taken {
			return a, true
		}
	}
	return "", false
}

// evidenceViolationRE reads item id and history id from the closure-evidence
// violation of validateViolations (sync.go).
var evidenceViolationRE = regexp.MustCompile(`^(\S+): closure evidence_path does not resolve .* — history id=(\d+), event=`)

// newViolations returns what after holds that before did not. Both sides are
// compared with the name and the roots written the way the rewrite writes them,
// so an old violation that quotes a rewritten value is not counted as new.
func newViolations(before, after []string, nameRE *regexp.Regexp, roots []string) []string {
	// The same function the cell rewrite uses, so an unchanged violation reads
	// the same on both sides: a root is cut only where it begins a path.
	// A violation about a history row is the same violation whatever its quoted
	// path reads (a long path is cut at 120 bytes, a tab is printed as \t): it is
	// named by item and history id.
	plain := func(s string) string {
		if m := evidenceViolationRE.FindStringSubmatch(s); m != nil {
			return "closure evidence of " + maskValue(m[1], nameRE, roots) + " history id=" + m[2]
		}
		return maskValue(s, nameRE, roots)
	}
	old := map[string]int{}
	for _, v := range before {
		old[plain(v)]++
	}
	var added []string
	for _, v := range after {
		if k := plain(v); old[k] > 0 {
			old[k]--
		} else {
			added = append(added, firstLine(v))
		}
	}
	sort.Strings(added)
	return added
}

// maskNameRE is the one pattern every check of the verb uses: the name, any
// Unicode case (simple folding).
func maskNameRE(name string) *regexp.Regexp {
	return regexp.MustCompile("(?i)" + regexp.QuoteMeta(name))
}

// maskBytesHold reports whether b holds the name in any encoding the verb knows:
// UTF-8, and UTF-16 in either byte order read from EITHER byte offset (a name at
// an odd offset of a blob or a page is not 2-byte aligned), each time with
// Unicode case folding. Layout independent: it needs the name contiguous in b,
// and nothing about where b starts.
func maskBytesHold(b []byte, nameRE *regexp.Regexp) bool {
	if nameRE.Match(b) {
		return true
	}
	for off := 0; off < 2; off++ {
		if len(b)-off < 2 {
			break
		}
		for _, order := range []binary.ByteOrder{binary.LittleEndian, binary.BigEndian} {
			u := make([]uint16, (len(b)-off)/2)
			for i := range u {
				u[i] = order.Uint16(b[off+2*i:])
			}
			if nameRE.MatchString(string(utf16.Decode(u))) {
				return true
			}
		}
	}
	return false
}

// maskResidue names the database file (or sidecar) whose raw bytes still hold
// the name, "" when none does. The whole file is searched as UTF-8 and as UTF-16
// (both byte orders, both byte offsets) with Unicode case folding. After the
// VACUUM the file is compact, but a name that a b-tree splits across a page
// boundary is still NOT contiguous here; maskLogicalResidue reads the decoded
// content and is the check for that. Whether the name is split is a property of
// the page layout, which is why neither check is trusted alone.
func maskResidue(abs, name string) (string, error) {
	nameRE := maskNameRE(name)
	for _, f := range []string{abs, abs + "-wal", abs + "-journal"} {
		raw, err := os.ReadFile(f)
		if os.IsNotExist(err) && f != abs {
			continue
		}
		if err != nil {
			return "", fmt.Errorf("cannot re-read %s: %w", filepath.Base(f), err)
		}
		if maskBytesHold(raw, nameRE) {
			return filepath.Base(f), nil
		}
	}
	return "", nil
}

// maskLogicalResidue reads the DECODED content: every column of sqlite_master
// (the schema text) and every cell of every table, text and blobs (a blob also
// as UTF-16), and returns where the name still is, "" when nowhere. The raw
// file search cannot see a name a b-tree splits across a page boundary or an
// encoding it does not search for; this can (R5-3).
func maskLogicalResidue(db querier, nameRE *regexp.Regexp) (string, error) {
	holds := func(b []byte) bool { return maskBytesHold(b, nameRE) }
	scan := func(where, q string) (string, error) {
		rows, err := db.Query(q)
		if err != nil {
			return "", err
		}
		defer rows.Close()
		cols, err := rows.Columns()
		if err != nil {
			return "", err
		}
		for rows.Next() {
			vals, ptrs := make([][]byte, len(cols)), make([]any, len(cols))
			for i := range vals {
				ptrs[i] = &vals[i]
			}
			if err := rows.Scan(ptrs...); err != nil {
				return "", err
			}
			for i, v := range vals {
				if v != nil && holds(v) {
					return where + " column " + cols[i], nil
				}
			}
		}
		return "", rows.Err()
	}
	if w, err := scan("the schema text", `SELECT CAST(type AS BLOB), CAST(name AS BLOB), CAST(tbl_name AS BLOB), CAST(sql AS BLOB) FROM sqlite_master`); err != nil || w != "" {
		return w, err
	}
	tables, err := listTables(db)
	if err != nil {
		return "", err
	}
	for _, t := range tables {
		head, err := db.Query(`SELECT * FROM ` + quoteIdent(t.name) + ` LIMIT 0`)
		if err != nil {
			return "", err
		}
		names, err := head.Columns()
		head.Close()
		if err != nil {
			return "", err
		}
		sel := make([]string, len(names))
		for i, n := range names {
			q := quoteIdent(n)
			sel[i] = `CASE WHEN typeof(` + q + `) IN ('text','blob') THEN CAST(` + q + ` AS BLOB) END AS ` + q
		}
		if w, err := scan("table "+t.name, `SELECT `+strings.Join(sel, ",")+` FROM `+quoteIdent(t.name)); err != nil || w != "" {
			return w, err
		}
	}
	return "", nil
}

// printMaskChange lists each changed line of one cell, old -> new. Masking
// never adds or removes a line, so the lines pair up.
func printMaskChange(c maskChange, nameRE *regexp.Regexp) {
	hide := func(s string) string { return nameRE.ReplaceAllLiteralString(s, "<U>") }
	item := ""
	if c.atmID != "" {
		item = " " + hide(c.atmID)
	}
	old, neu := strings.Split(c.old, "\n"), strings.Split(c.value, "\n")
	for i := range old {
		if old[i] != neu[i] {
			fmt.Printf("  %s.%s rowid=%d%s line %d: %q -> %q\n",
				c.table, c.column, c.rowid, item, i+1, hide(old[i]), hide(neu[i]))
		}
	}
}

// maskTable is one table of the main schema.
type maskTable struct {
	name    string
	kind    string // table, virtual, shadow (pragma table_list)
	noRowid bool   // WITHOUT ROWID, as the schema says (not a text search)
}

// listTables returns the tables of the main schema, by name. WITHOUT ROWID and
// the table kind come from SQLite's own table list, not from the schema text,
// so a comment that says "WITHOUT ROWID" does not count.
func listTables(db querier) ([]maskTable, error) {
	rows, err := db.Query(`SELECT m.name, tl.type, tl.wr FROM sqlite_master m
		JOIN pragma_table_list tl ON tl.name=m.name AND tl.schema='main'
		WHERE m.type='table' ORDER BY m.name`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []maskTable
	for rows.Next() {
		var t maskTable
		var wr int
		if err := rows.Scan(&t.name, &t.kind, &wr); err != nil {
			return nil, err
		}
		t.noRowid = wr != 0
		out = append(out, t)
	}
	return out, rows.Err()
}

// generatedColumns names the generated columns of a table (hidden 2 = VIRTUAL,
// 3 = STORED); stored says which ones are written into the file.
func generatedColumns(db querier, table string) (map[string]bool, error) {
	rows, err := db.Query(`SELECT name, hidden FROM pragma_table_xinfo(?) WHERE hidden IN (2,3)`, table)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := map[string]bool{}
	for rows.Next() {
		var n string
		var h int
		if err := rows.Scan(&n, &h); err != nil {
			return nil, err
		}
		out[n] = h == 3
	}
	return out, rows.Err()
}

// trackerViews are the views the tracker schema itself declares; a view holds no
// data, and a write through one needs an INSTEAD OF trigger, which is refused.
func trackerViews() map[string]bool {
	out := map[string]bool{}
	for _, m := range regexp.MustCompile(`(?im)^\s*CREATE\s+VIEW\s+(?:IF\s+NOT\s+EXISTS\s+)?"?(\w+)"?`).FindAllStringSubmatch(schemaSQL, -1) {
		out[m[1]] = true
	}
	return out
}

var virtualTableSQL = regexp.MustCompile(`(?is)^\s*create\s+virtual\s+table\b`)

// requireAnalysableDatabase refuses a database that holds a feature the verb
// cannot fully analyse (R6: fail closed instead of reasoning about what it
// enumerated). Each feature is decided from sqlite_master and SQLite's own
// pragmas, by NAME and structure, never by a table type alone:
//   - a text encoding other than UTF-8;
//   - any trigger (it writes outside the plan);
//   - any view the tracker schema does not declare;
//   - any virtual table (rootpage 0 or CREATE VIRTUAL TABLE: its module owns the
//     shadow tables, a contentless one cannot be read) and any table SQLite
//     classifies as virtual or shadow, whatever its name;
//   - any WITHOUT ROWID table (its rows have no row id to address or track);
//   - a database whose integrity check does not report exactly "ok" (an index
//     inconsistent with its table can hold a key no cell holds, and VACUUM copies it);
//   - any expression index or partial index (its keys can hold a value no cell
//     holds even in a consistent database; the keys of a plain column index repeat
//     cell values only while the integrity check above reports ok);
//   - any foreign key (an action can change a cell the verb never named).
func requireAnalysableDatabase(db querier) error {
	var enc string
	if err := db.QueryRow(`PRAGMA encoding`).Scan(&enc); err != nil {
		return err
	}
	var problems []string
	// A plain column index repeats cell values only while it is consistent with its
	// table. VACUUM copies index records as they are and the decoded check does not
	// read index keys, so an orphan key holding the name would survive the run.
	// integrity_check compares every index with its table (quick_check does not):
	// anything but exactly one row "ok" refuses the run, on the dry run too.
	icRows, err := db.Query(`PRAGMA integrity_check`)
	if err != nil {
		return err
	}
	var icLines []string
	for icRows.Next() {
		var l string
		if err := icRows.Scan(&l); err != nil {
			icRows.Close()
			return err
		}
		icLines = append(icLines, l)
	}
	if err := icRows.Err(); err != nil {
		icRows.Close()
		return err
	}
	icRows.Close()
	if len(icLines) != 1 || icLines[0] != "ok" {
		problems = append(problems, "the integrity check does not report ok ("+strconv.Itoa(len(icLines))+" line(s)); a database inconsistent with its indexes can keep a key that holds the name")
	}
	if enc != "UTF-8" {
		problems = append(problems, "the text encoding is "+enc+"; only UTF-8 can be analysed")
	}
	rows, err := db.Query(`SELECT type, name, rootpage, coalesce(sql,'') FROM sqlite_master ORDER BY type, name`)
	if err != nil {
		return err
	}
	var triggers, views, virtuals, plain []string
	known := trackerViews()
	for rows.Next() {
		var typ, name, sqlText string
		var root int64
		if err := rows.Scan(&typ, &name, &root, &sqlText); err != nil {
			rows.Close()
			return err
		}
		switch typ {
		case "trigger":
			triggers = append(triggers, name)
		case "view":
			if !known[name] {
				views = append(views, name)
			}
		case "table":
			if root == 0 || virtualTableSQL.MatchString(sqlText) {
				virtuals = append(virtuals, name)
			} else {
				plain = append(plain, name)
			}
		}
	}
	if err := rows.Err(); err != nil {
		rows.Close()
		return err
	}
	rows.Close()
	// An index key can hold a value no cell and no schema text holds (an
	// expression builds it; a partial index stores a subset): refuse both. The
	// tracker's own indexes are plain column indexes; in a database whose integrity
	// check reports ok (required above) their keys are cell values the decoded
	// check reads. The decoded check does not read index keys itself.
	var oddIndexes []string
	irows, err := db.Query(`SELECT m.name FROM sqlite_master m WHERE m.type='index' AND m.sql IS NOT NULL
		AND (EXISTS (SELECT 1 FROM pragma_index_xinfo(m.name) x WHERE x.cid = -2)
		  OR EXISTS (SELECT 1 FROM pragma_index_list(m.tbl_name) il WHERE il.name = m.name AND il.partial <> 0))
		ORDER BY m.name`)
	if err != nil {
		return err
	}
	for irows.Next() {
		var n string
		if err := irows.Scan(&n); err != nil {
			irows.Close()
			return err
		}
		oddIndexes = append(oddIndexes, n)
	}
	if err := irows.Err(); err != nil {
		irows.Close()
		return err
	}
	irows.Close()
	var shadows, noRowid, withFK []string
	for _, name := range plain {
		var typ string
		var wr int
		if err := db.QueryRow(`SELECT type, wr FROM pragma_table_list WHERE name=? AND schema='main'`, name).Scan(&typ, &wr); err != nil {
			return fmt.Errorf("table %s cannot be classified: %w", name, err)
		}
		if typ != "table" {
			shadows = append(shadows, name)
		}
		if wr != 0 {
			noRowid = append(noRowid, name)
		}
		var fks int
		if err := db.QueryRow(`SELECT count(*) FROM pragma_foreign_key_list(?)`, name).Scan(&fks); err != nil {
			return err
		}
		if fks > 0 {
			withFK = append(withFK, name)
		}
	}
	add := func(list []string, what string) {
		if len(list) > 0 {
			problems = append(problems, what+" "+strings.Join(list, ", "))
		}
	}
	add(triggers, "trigger(s) (a trigger writes outside the plan):")
	add(views, "view(s) the tracker schema does not declare:")
	add(virtuals, "virtual table(s) (a full-text or other module table: its stored content and shadow tables cannot be compared, a contentless one cannot be read):")
	add(oddIndexes, "expression or partial index(es) (the keys can hold a value no cell holds):")
	add(shadows, "table(s) SQLite classifies as virtual or shadow tables:")
	add(noRowid, "WITHOUT ROWID table(s) (no row id to address or track):")
	add(withFK, "table(s) with a foreign key (a foreign-key action can change a cell the verb did not name):")
	if len(problems) > 0 {
		return fmt.Errorf("refused, nothing written: the database holds features the verb cannot fully analyse: %s", strings.Join(problems, "; "))
	}
	return nil
}

// cellKey names one cell: table, row id, column.
type cellKey struct{ table, row, col string }

func (k cellKey) String() string { return k.table + " row " + k.row + " column " + k.col }

// cellSnap holds the fingerprint of EVERY cell of every table (VIRTUAL generated
// columns excepted: they hold nothing in the file; STORED ones are included), the table list and a hash of the
// schema.
type cellSnap struct {
	cells  map[cellKey][32]byte
	tables []string
	schema [32]byte
	// stored lists the STORED generated columns per table: their values are in the
	// file, so they are in the snapshot (R4-4). free holds cells whose value follows
	// a base column the verb itself writes; they are not compared.
	stored map[string][]string
	free   map[cellKey]bool
}

func fpHash(s string) [32]byte { return sha256.Sum256([]byte(s)) }

// fpTextOf is the fingerprint cellFingerprint gives a TEXT value, computed in Go.
func fpTextOf(s string) [32]byte {
	return fpHash("text:" + strings.ToUpper(hex.EncodeToString([]byte(s))))
}

// fpIntOf is the fingerprint of an INTEGER value.
func fpIntOf(n int64) [32]byte { return fpHash("integer:" + strconv.FormatInt(n, 10)) }

var fpNull = fpHash("null:")

// snapshotCells fingerprints every cell of every table. A table it cannot key by
// row id (virtual, shadow, WITHOUT ROWID) is an error, never a skip.
func snapshotCells(db querier) (*cellSnap, error) {
	tables, err := listTables(db)
	if err != nil {
		return nil, err
	}
	snap := &cellSnap{cells: map[cellKey][32]byte{}, stored: map[string][]string{}}
	for _, t := range tables {
		if t.kind != "table" || t.noRowid {
			return nil, fmt.Errorf("table %s cannot be tracked (%s)", t.name, t.kind)
		}
		snap.tables = append(snap.tables, t.name)
		head, err := db.Query(`SELECT * FROM ` + quoteIdent(t.name) + ` LIMIT 0`)
		if err != nil {
			return nil, err
		}
		names, err := head.Columns()
		head.Close()
		if err != nil {
			return nil, err
		}
		gen, err := generatedColumns(db, t.name)
		if err != nil {
			return nil, err
		}
		rid, ok := rowidAlias(names)
		if !ok {
			return nil, fmt.Errorf("table %s: no usable row id", t.name)
		}
		sel, kept := []string{rid}, []string{}
		for _, n := range names {
			if stored, g := gen[n]; g {
				if !stored {
					continue
				}
				snap.stored[t.name] = append(snap.stored[t.name], n)
			}
			// Two expressions per column: the fingerprint, and the REAL itself, whose
			// bits carry what no SQL text shows (the sign of a zero, R5-4).
			sel = append(sel, cellFingerprint(quoteIdent(n)), `CASE typeof(`+quoteIdent(n)+`) WHEN 'real' THEN `+quoteIdent(n)+` END`)
			kept = append(kept, n)
		}
		if err := func() error {
			rows, err := db.Query(`SELECT ` + strings.Join(sel, ",") + ` FROM ` + quoteIdent(t.name))
			if err != nil {
				return err
			}
			defer rows.Close()
			for rows.Next() {
				row := sql.NullString{}
				fps, reals := make([]sql.NullString, len(kept)), make([]sql.NullFloat64, len(kept))
				ptrs := []any{&row}
				for i := range kept {
					ptrs = append(ptrs, &fps[i], &reals[i])
				}
				if err := rows.Scan(ptrs...); err != nil {
					return err
				}
				for i, n := range kept {
					fp := fps[i].String
					if reals[i].Valid {
						fp += ":" + strconv.FormatUint(math.Float64bits(reals[i].Float64), 16)
					}
					snap.cells[cellKey{t.name, row.String, n}] = fpHash(fp)
				}
			}
			return rows.Err()
		}(); err != nil {
			return nil, fmt.Errorf("table %s: %w", t.name, err)
		}
	}
	sort.Strings(snap.tables)
	var master []string
	rows, err := db.Query(`SELECT type||'|'||name||'|'||tbl_name||'|'||rootpage||'|'||hex(coalesce(sql,'')) FROM sqlite_master ORDER BY type, name`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var l string
		if err := rows.Scan(&l); err != nil {
			return nil, err
		}
		master = append(master, l)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	snap.schema = fpHash(strings.Join(master, "\n"))
	return snap, nil
}

// cellFingerprint is the SQL that fingerprints one column of a row: the storage
// class and the exact bytes. quote() cannot be used for text and blobs: it stops
// at an embedded NUL (R4-2); hex() sees every byte but loses the class, so both
// are hashed. A REAL goes through quote() here and snapshotCells adds the double's own bits: quote()
// prints -0.0 as 0.0.
func cellFingerprint(q string) string {
	return `typeof(` + q + `)||':'||CASE typeof(` + q + `) WHEN 'text' THEN hex(` + q + `) WHEN 'blob' THEN hex(` + q +
		`) WHEN 'null' THEN '' ELSE quote(` + q + `) END`
}

// requireForeignKeysOn refuses a handle on which foreign keys are not enforced
// or whose checks are deferred: both make a violation invisible until commit or
// forever. The verb opens its write handle with _foreign_keys=on; a PRAGMA
// cannot be changed inside a transaction, so a handle that is wrong is refused.
func requireForeignKeysOn(db querier) error {
	var fk, deferred int
	if err := db.QueryRow(`PRAGMA foreign_keys`).Scan(&fk); err != nil {
		return err
	}
	if err := db.QueryRow(`PRAGMA defer_foreign_keys`).Scan(&deferred); err != nil {
		return err
	}
	if fk != 1 || deferred != 0 {
		return fmt.Errorf("refused, nothing written: foreign keys are not enforced immediately on this connection (foreign_keys=%d, defer_foreign_keys=%d)", fk, deferred)
	}
	return nil
}

// stampTargets returns, per item the rewrite will stamp, the row ids of every
// items row with that atm_id. An id that names no item is refused: the audit row
// would describe something that is not an item (R4-4).
func stampTargets(db querier, perItem map[string]map[string]int) (map[string][]int64, error) {
	rid, err := tableRowAlias(db, "items")
	if err != nil {
		return nil, err
	}
	out := map[string][]int64{}
	for _, id := range maskKeys(perItem) {
		rows, err := db.Query(`SELECT `+rid+` FROM items WHERE atm_id=?`, id)
		if err != nil {
			return nil, err
		}
		for rows.Next() {
			var r int64
			if err := rows.Scan(&r); err != nil {
				rows.Close()
				return nil, err
			}
			out[id] = append(out[id], r)
		}
		err = rows.Err()
		rows.Close()
		if err != nil {
			return nil, err
		}
		if len(out[id]) == 0 {
			return nil, fmt.Errorf("refused, nothing written: a cell names item %s, which is not an item; no audit row can be written for it", id)
		}
	}
	return out, nil
}

// tableRowAlias returns the row-id name of an ordinary rowid table.
func tableRowAlias(db querier, table string) (string, error) {
	tables, err := listTables(db)
	if err != nil {
		return "", err
	}
	for _, t := range tables {
		if t.name != table {
			continue
		}
		if t.noRowid {
			return "", fmt.Errorf("table %s is WITHOUT ROWID; the verb cannot account for its rows", table)
		}
		head, err := db.Query(`SELECT * FROM ` + quoteIdent(table) + ` LIMIT 0`)
		if err != nil {
			return "", err
		}
		names, err := head.Columns()
		head.Close()
		if err != nil {
			return "", err
		}
		rid, ok := rowidAlias(names)
		if !ok {
			return "", fmt.Errorf("table %s: no usable row id", table)
		}
		return rid, nil
	}
	return "", fmt.Errorf("table %s does not exist", table)
}

// historyColumns are the columns of item_history the audit row writes, all of
// them: a table with another column is refused, so the expectation of the new
// row is complete.
var historyColumns = []string{"id", "atm_id", "event_type", "by", "on_date", "reason", "evidence_path", "occurred_at", "occurred_at_source", "created_at"}

// historyInfo is what the verb must know about item_history before it writes.
type historyInfo struct {
	rid       string // row-id alias
	max       int64  // highest row id
	nextID    int64  // id of the first audit row
	autoinc   bool
	seqRowid  int64 // row id of its sqlite_sequence row, 0 if none
	hasSeqTbl bool
}

// historyPlan reads item_history's columns, highest id and sequence row.
func historyPlan(db querier) (historyInfo, error) {
	var h historyInfo
	rid, err := tableRowAlias(db, "item_history")
	if err != nil {
		return h, err
	}
	h.rid = rid
	rows, err := db.Query(`SELECT name FROM pragma_table_info('item_history') ORDER BY cid`)
	if err != nil {
		return h, err
	}
	var cols []string
	for rows.Next() {
		var n string
		if err := rows.Scan(&n); err != nil {
			rows.Close()
			return h, err
		}
		cols = append(cols, n)
	}
	err = rows.Err()
	rows.Close()
	if err != nil {
		return h, err
	}
	if strings.Join(cols, ",") != strings.Join(historyColumns, ",") {
		return h, fmt.Errorf("refused, nothing written: item_history has columns (%s), not the ones the audit row writes (%s)",
			strings.Join(cols, ","), strings.Join(historyColumns, ","))
	}
	if err := db.QueryRow(`SELECT coalesce(max(` + rid + `),0) FROM item_history`).Scan(&h.max); err != nil {
		return h, err
	}
	var auto int
	if err := db.QueryRow(`SELECT instr(upper(sql),'AUTOINCREMENT') FROM sqlite_master WHERE type='table' AND name='item_history'`).Scan(&auto); err != nil {
		return h, err
	}
	h.autoinc = auto > 0
	h.nextID = h.max + 1
	if !h.autoinc {
		return h, nil
	}
	var n int
	if err := db.QueryRow(`SELECT count(*) FROM sqlite_master WHERE type='table' AND name='sqlite_sequence'`).Scan(&n); err != nil {
		return h, err
	}
	if n == 0 {
		return h, fmt.Errorf("refused, nothing written: item_history is AUTOINCREMENT but the database has no sqlite_sequence table")
	}
	h.hasSeqTbl = true
	seqRows, err := db.Query(`SELECT rowid, seq FROM sqlite_sequence WHERE name='item_history' ORDER BY rowid`)
	if err != nil {
		return h, err
	}
	defer seqRows.Close()
	var seq int64
	for seqRows.Next() {
		var r, s sql.NullInt64
		if err := seqRows.Scan(&r, &s); err != nil {
			return h, err
		}
		if h.seqRowid != 0 {
			return h, fmt.Errorf("refused, nothing written: sqlite_sequence has more than one row for item_history")
		}
		h.seqRowid, seq = r.Int64, s.Int64
	}
	if err := seqRows.Err(); err != nil {
		return h, err
	}
	if seq > h.max {
		h.nextID = seq + 1
	}
	return h, nil
}

// expectedFinalState computes the fingerprint every cell of every table must have
// once the verb is done, from the snapshot before the first write and the plan
// alone: the original value, except the planned cells (their masked text), the
// stamped last_modified cells (the stamp), the audit rows (every cell) and the
// item_history sequence row (the last audit id).
func expectedFinalState(before *cellSnap, changes []maskChange, stampRows map[string][]int64, hist historyInfo,
	audits []auditRow, stamp string) (*cellSnap, error) {
	exp := &cellSnap{cells: make(map[cellKey][32]byte, len(before.cells)), tables: before.tables, schema: before.schema,
		stored: before.stored, free: map[cellKey]bool{}}
	for k, v := range before.cells {
		exp.cells[k] = v
	}
	set := func(k cellKey, v [32]byte, mustExist bool) error {
		if _, ok := exp.cells[k]; ok != mustExist {
			return fmt.Errorf("refused, nothing written: cannot account for %s (present before: %v)", k, ok)
		}
		exp.cells[k] = v
		return nil
	}
	rowKey := func(n int64) string { return strconv.FormatInt(n, 10) }
	// A STORED generated column of a row the verb writes follows its base column; its
	// value is not predicted here, and storedGeneratedHoldName checks it separately.
	freeRow := func(table, row string) {
		for _, col := range before.stored[table] {
			exp.free[cellKey{table, row, col}] = true
		}
	}
	for _, c := range changes {
		freeRow(c.table, rowKey(c.rowid))
		if err := set(cellKey{c.table, rowKey(c.rowid), c.column}, fpTextOf(c.value), true); err != nil {
			return nil, err
		}
		if c.table == "meta" {
			if err := set(cellKey{"meta", rowKey(c.rowid), "last_modified"}, fpTextOf(stamp), true); err != nil {
				return nil, err
			}
		}
	}
	for _, a := range audits {
		for _, r := range stampRows[a.atmID] {
			freeRow("items", rowKey(r))
			if err := set(cellKey{"items", rowKey(r), "last_modified"}, fpTextOf(stamp), true); err != nil {
				return nil, err
			}
		}
		row := rowKey(a.id)
		freeRow("item_history", row)
		for col, v := range map[string][32]byte{"id": fpIntOf(a.id), "atm_id": fpTextOf(a.atmID), "event_type": fpTextOf("Updated"),
			"by": fpTextOf("AI"), "on_date": fpTextOf(stamp[:10]), "reason": fpTextOf(a.reason), "evidence_path": fpNull,
			"occurred_at": fpNull, "occurred_at_source": fpTextOf("UNKNOWN"), "created_at": fpTextOf(stamp)} {
			if err := set(cellKey{"item_history", row, col}, v, false); err != nil {
				return nil, err
			}
		}
	}
	if hist.autoinc && len(audits) > 0 {
		last := audits[len(audits)-1].id
		if hist.seqRowid != 0 {
			if err := set(cellKey{"sqlite_sequence", rowKey(hist.seqRowid), "seq"}, fpIntOf(last), true); err != nil {
				return nil, err
			}
		} else {
			var top int64
			for k := range before.cells {
				if k.table == "sqlite_sequence" {
					if n, err := strconv.ParseInt(k.row, 10, 64); err == nil && n > top {
						top = n
					}
				}
			}
			row := rowKey(top + 1)
			if err := set(cellKey{"sqlite_sequence", row, "name"}, fpTextOf("item_history"), false); err != nil {
				return nil, err
			}
			if err := set(cellKey{"sqlite_sequence", row, "seq"}, fpIntOf(last), false); err != nil {
				return nil, err
			}
		}
	}
	return exp, nil
}

// verifyFinalState compares the snapshot after the last write with the expected
// final state, cell by cell, the schema and the table list included. It names
// what differs, never its content.
func verifyFinalState(expected, after *cellSnap) error {
	var bad []string
	if expected.schema != after.schema {
		bad = append(bad, "the schema (sqlite_master) changed")
	}
	if strings.Join(expected.tables, "\x00") != strings.Join(after.tables, "\x00") {
		bad = append(bad, "the table list changed")
	}
	for k, v := range expected.cells {
		if expected.free[k] {
			continue
		}
		switch a, ok := after.cells[k]; {
		case !ok:
			bad = append(bad, k.String()+": deleted")
		case a != v:
			bad = append(bad, k.String()+": differs from its expected final value")
		}
	}
	for k := range after.cells {
		if _, ok := expected.cells[k]; !ok && !expected.free[k] {
			bad = append(bad, k.String()+": added")
		}
	}
	if len(bad) == 0 {
		return nil
	}
	sort.Strings(bad)
	more := ""
	if len(bad) > 20 {
		more = fmt.Sprintf("\n  ... and %d more", len(bad)-20)
		bad = bad[:20]
	}
	return fmt.Errorf("refused, nothing written: %d cell(s) do not hold their expected final value after the rewrite:\n  %s%s",
		len(bad), strings.Join(bad, "\n  "), more)
}

// storedGeneratedHoldName returns "table.column" of a STORED generated column
// whose value holds the name, "" when none does. The plan skips generated
// columns (the base column's rewrite recomputes them); this proves it did.
func storedGeneratedHoldName(db querier, nameRE *regexp.Regexp) (string, error) {
	tables, err := listTables(db)
	if err != nil {
		return "", err
	}
	for _, t := range tables {
		gen, err := generatedColumns(db, t.name)
		if err != nil {
			return "", err
		}
		for _, col := range maskKeys(gen) {
			if !gen[col] {
				continue
			}
			rows, err := db.Query(`SELECT CASE WHEN typeof(` + quoteIdent(col) + `)='text' THEN ` + quoteIdent(col) +
				`||'' END FROM ` + quoteIdent(t.name))
			if err != nil {
				return "", err
			}
			for rows.Next() {
				var v sql.NullString
				if err := rows.Scan(&v); err != nil {
					rows.Close()
					return "", err
				}
				if v.Valid && nameRE.MatchString(v.String) {
					rows.Close()
					return t.name + "." + col, nil
				}
			}
			err = rows.Err()
			rows.Close()
			if err != nil {
				return "", err
			}
		}
	}
	return "", nil
}

// planMask reads every text cell of every table and returns the rewrites.
func planMask(db querier, nameRE *regexp.Regexp, roots []string) ([]maskChange, error) {
	if err := requireAnalysableDatabase(db); err != nil {
		return nil, err
	}
	tables, err := listTables(db)
	if err != nil {
		return nil, err
	}
	var changes []maskChange
	for _, t := range tables {
		found, err := planTable(db, t, nameRE, roots)
		if err != nil {
			return nil, fmt.Errorf("table %s: %w", t.name, err)
		}
		changes = append(changes, found...)
	}
	if maskDuringPlan != nil {
		maskDuringPlan()
	}
	return changes, nil
}

func planTable(db querier, tb maskTable, nameRE *regexp.Regexp, roots []string) ([]maskChange, error) {
	table := tb.name
	// Read every column through an expression: a column declared DATE, DATETIME
	// or TIMESTAMP would otherwise come back as a time.Time and its text be
	// invisible. A text value stays text, a blob a blob, the rest unchanged.
	head, err := db.Query(`SELECT * FROM ` + quoteIdent(table) + ` LIMIT 0`)
	if err != nil {
		return nil, err
	}
	names, err := head.Columns()
	head.Close()
	if err != nil {
		return nil, err
	}
	gen, err := generatedColumns(db, table)
	if err != nil {
		return nil, err
	}
	rid, sel := "", []string{"0"}
	if !tb.noRowid {
		var ok bool
		if rid, ok = rowidAlias(names); !ok {
			return nil, fmt.Errorf("columns named rowid, _rowid_ and oid hide the row identity; its cells cannot be rewritten safely")
		}
		sel = []string{rid}
	}
	for _, n := range names {
		q := quoteIdent(n)
		sel = append(sel, `CASE WHEN typeof(`+q+`)='text' THEN `+q+`||'' ELSE `+q+` END AS `+q)
	}
	rows, err := db.Query(`SELECT ` + strings.Join(sel, ",") + ` FROM ` + quoteIdent(table))
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	cols, err := rows.Columns()
	if err != nil {
		return nil, err
	}
	var changes []maskChange
	for rows.Next() {
		vals, ptrs := make([]any, len(cols)), make([]any, len(cols))
		for i := range vals {
			ptrs[i] = &vals[i]
		}
		if err := rows.Scan(ptrs...); err != nil {
			return nil, err
		}
		rowid, ok := vals[0].(int64)
		if !ok {
			return nil, fmt.Errorf("unreadable rowid")
		}
		atmID := ""
		for i := 1; i < len(cols); i++ {
			if cols[i] == "atm_id" {
				atmID, _ = vals[i].(string)
			}
		}
		for i := 1; i < len(cols); i++ {
			if _, g := gen[cols[i]]; g {
				continue // follows its base column; storedGeneratedHoldName checks the result
			}
			switch v := vals[i].(type) {
			case []byte:
				if maskBytesHold(v, nameRE) {
					return nil, fmt.Errorf("column %s holds the name in a blob (UTF-8 or UTF-16); this verb rewrites text only", cols[i])
				}
			case string:
				if !nameRE.MatchString(v) {
					// The bytes of a TEXT cell can hold the name in UTF-16 (S3-4): refused
					// on the dry run too, like a blob.
					if maskBytesHold([]byte(v), nameRE) {
						return nil, fmt.Errorf("column %s holds the name in UTF-16 inside a text cell; this verb rewrites UTF-8 text only", cols[i])
					}
					continue
				}
				if tb.noRowid {
					return nil, fmt.Errorf("table %s has no rowid; its cells cannot be rewritten", table)
				}
				masked := maskValue(v, nameRE, roots)
				if nameRE.MatchString(masked) {
					return nil, fmt.Errorf("column %s would still hold the name after the rewrite", cols[i])
				}
				if maskBytesHold([]byte(masked), nameRE) {
					return nil, fmt.Errorf("column %s holds the name in UTF-16 inside a text cell; this verb rewrites UTF-8 text only", cols[i])
				}
				changes = append(changes, maskChange{table, cols[i], atmID, v, masked, rowid, rid})
			}
		}
	}
	return changes, rows.Err()
}

// maskPathLead: a root that follows one of these (or starts the value) begins a
// path. Anything else, a "/" (file://, /mnt/bk/srv/co) or a letter, means the
// root is only the tail of another path, which must not be cut.
const maskPathLead = " \t\r\n\"'`=([{<>,;|"

// maskPathEnd: what cannot be the first character of the relative rest. With one
// of these after "<root>/" the cut would leave nothing, or an absolute path.
const maskPathEnd = maskPathLead + ")]}/&"

// maskRestChangesMeaning: a relative path starting with one of these reads as
// something else (home, comment, option, variable, pathspec, glob).
const maskRestChangesMeaning = "~#-$!:+*?%^"

// maskName is what the account name is replaced with.
const maskName = "USER"

// unusableText: an argument that would break the line-by-line listing or the
// name pattern.
func unusableText(s string) bool {
	return !utf8.ValidString(s) || strings.IndexFunc(s, unicode.IsControl) >= 0
}

func maskValue(v string, nameRE *regexp.Regexp, roots []string) string {
	return nameRE.ReplaceAllLiteralString(stripRoots(v, roots), maskName)
}

// longestFirst returns the roots without trailing slashes, longest first.
func longestFirst(roots []string) []string {
	var out []string
	for _, r := range roots {
		if r = strings.TrimRight(r, "/"); r != "" {
			out = append(out, r)
		}
	}
	sort.SliceStable(out, func(i, j int) bool { return len(out[i]) > len(out[j]) })
	return out
}

// stripRoots makes a path below a root relative. At each position only the
// longest matching root decides: when it keeps the path, a shorter one does too.
func stripRoots(v string, roots []string) string {
	sorted := longestFirst(roots)
	var out strings.Builder
	from := 0
	for i := 0; i < len(v); i++ {
		if i < from {
			continue
		}
		for _, r := range sorted {
			if !strings.HasPrefix(v[i:], r+"/") {
				continue
			}
			end := i + len(r) + 1
			if (i == 0 || strings.ContainsRune(maskPathLead, rune(v[i-1]))) && restStandsAlone(v[end:]) {
				out.WriteString(v[from:i])
				from = end
			}
			break
		}
	}
	out.WriteString(v[from:])
	return out.String()
}

// restStandsAlone: rest still names the same thing without its root.
func restStandsAlone(rest string) bool {
	if rest == "" || strings.ContainsRune(maskPathEnd+maskRestChangesMeaning, rune(rest[0])) {
		return false
	}
	if i := strings.IndexAny(rest, maskPathEnd); i >= 0 {
		rest = rest[:i]
	}
	return strings.Trim(rest, ".") != "" // ".", "..", "..."
}

func quoteIdent(s string) string { return `"` + strings.ReplaceAll(s, `"`, `""`) + `"` }

func maskKeys[V any](m map[string]V) []string {
	out := make([]string, 0, len(m))
	for k := range m {
		out = append(out, k)
	}
	sort.Strings(out)
	return out
}

// countList renders " (items.body_md=2, item_history.reason=1)".
func countList(m map[string]int) string {
	if len(m) == 0 {
		return ""
	}
	parts := make([]string, 0, len(m))
	for _, k := range maskKeys(m) {
		parts = append(parts, fmt.Sprintf("%s=%d", k, m[k]))
	}
	return " (" + strings.Join(parts, ", ") + ")"
}

// reencodeRecords rebuilds every record of every table from its declared columns
// and every index from its table. SQLite's VACUUM copies table and index records
// as they are, so a record field that no declared column reads (a declaration
// narrowed or changed to VIRTUAL after the row was written) would be carried into
// the rebuilt file, where neither the integrity check nor any decoded check sees
// it (S3-1). An UPDATE of a column to itself makes SQLite build the whole record
// again from the declared columns and keeps the row id; REINDEX does the same for
// every index entry. It runs inside the caller's transaction and writes nothing a
// cell compare can see. A trigger would fire on the UPDATE: refused.
func reencodeRecords(tx *sql.Tx) error {
	var triggers int
	if err := tx.QueryRow(`SELECT count(*) FROM sqlite_master WHERE type='trigger'`).Scan(&triggers); err != nil {
		return fmt.Errorf("refused, nothing written: %w", err)
	}
	if triggers > 0 {
		return fmt.Errorf("refused, nothing written: the database holds %d trigger(s); rebuilding the records would fire them", triggers)
	}
	tables, err := listTables(tx)
	if err != nil {
		return fmt.Errorf("refused, nothing written: %w", err)
	}
	for _, t := range tables {
		if t.kind != "table" || t.noRowid {
			return fmt.Errorf("refused, nothing written: table %s (%s) cannot be rebuilt record by record", t.name, t.kind)
		}
		var col string
		if err := tx.QueryRow(`SELECT name FROM pragma_table_xinfo(?) WHERE hidden=0 ORDER BY cid LIMIT 1`, t.name).Scan(&col); err != nil {
			return fmt.Errorf("refused, nothing written: table %s has no column to rebuild its records through: %w", t.name, err)
		}
		if _, err := tx.Exec(`UPDATE OR ABORT ` + quoteIdent(t.name) + ` SET ` + quoteIdent(col) + `=` + quoteIdent(col)); err != nil {
			return fmt.Errorf("refused, nothing written: rebuilding the records of %s: %w", t.name, err)
		}
	}
	if _, err := tx.Exec(`REINDEX`); err != nil {
		return fmt.Errorf("refused, nothing written: rebuilding the indexes: %w", err)
	}
	return nil
}

// maskCheckpoint moves the rebuilt pages from the -wal into the main file, the
// only file git stores (S3-2). In WAL mode a connection that is not the last one
// cannot checkpoint when it closes, so with another connection open the rebuild
// would stay in the -wal and the main file would keep every page it had. TRUNCATE
// either completes (busy 0, log back to 0) or says it could not; any other answer
// is reported as the name possibly still being in the file. A database that is not
// in WAL mode answers 0, -1, -1.
func maskCheckpoint(db *sql.DB) (string, error) {
	var busy, logFrames, done int
	if err := db.QueryRow(`PRAGMA wal_checkpoint(TRUNCATE)`).Scan(&busy, &logFrames, &done); err != nil {
		return "", fmt.Errorf("checkpoint failed, the main file may still hold pages from before the rebuild: %w", err)
	}
	return checkpointVerdict(busy, logFrames, done), nil
}

// checkpointVerdict is "" when the checkpoint completed (busy 0 and every frame of the
// log moved), otherwise the reason it did not, saying whether frames remain.
func checkpointVerdict(busy, logFrames, done int) string {
	if busy == 0 && (logFrames <= 0 || logFrames == done) {
		return ""
	}
	rest := "every frame was checkpointed, but another connection still blocks the end of the checkpoint"
	if logFrames > 0 && logFrames != done {
		rest = "the main file still holds pages from before the rebuild"
	}
	return fmt.Sprintf("another connection holds the database open; %s (checkpoint busy=%d, log=%d, checkpointed=%d)", rest, busy, logFrames, done)
}
