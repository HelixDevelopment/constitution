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
// `validate` reports something new is rolled back. The file is then VACUUMed so no freed page keeps the old bytes,
// and the raw file is checked, also when no cell needed a rewrite. Without
// --apply the file is opened read-only; each changed line is listed old -> new with the
// name shown as <U>. A value it cannot rewrite (a blob, a WITHOUT ROWID table,
// a result that still holds the name) refuses the whole run.
//
// Exit: 0 done (or dry run); 1 refused, nothing written by the rewrite;
// 4 the rewrite is committed or was not needed, but the file may still hold the
// name.
package main

import (
	"bytes"
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"flag"
	"fmt"
	"net/url"
	"os"
	"os/user"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"unicode"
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
	nameRE = regexp.MustCompile("(?i)" + regexp.QuoteMeta(name))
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
	ro, err := sql.Open("sqlite3", (&url.URL{Scheme: "file", Path: abs}).String()+"?mode=ro")
	if err != nil {
		return fail("%v", err)
	}
	defer ro.Close()
	if *apply { // a dry run only reads, whatever the file is
		if err := requireTrackerSchema(ro); err != nil {
			return fail("--db %s: %v", *dbPath, err)
		}
	}
	changes, err := planMask(ro, nameRE, roots)
	if err != nil {
		return fail("%v", err)
	}
	perColumn, perItem := maskCounts(changes)
	fmt.Printf("mask-account-paths: %d cell(s) in %d item(s) hold the account name%s\n",
		len(changes), len(perItem), countList(perColumn))
	if !*apply {
		for _, c := range changes {
			printMaskChange(c, nameRE)
		}
		return exitOK
	}
	if err := ro.Close(); err != nil {
		return fail("close: %v", err)
	}
	var db *sql.DB
	if len(changes) == 0 {
		// Nothing to rewrite: a plain handle, so VACUUM is the only write. A
		// name that appears after this read is caught by the residue check.
		db, err = sql.Open(maskDriver, abs)
	} else {
		// Migrations run first and on their own handle; whatever they move is
		// read again inside the write transaction.
		var mig *sql.DB
		if mig, err = openDB(abs); err == nil {
			err = mig.Close()
		}
		if err == nil {
			// _txlock=immediate: the write lock is taken at BEGIN, so nothing
			// can commit between the plan inside the transaction and its write.
			db, err = sql.Open(maskDriver, abs+"?_foreign_keys=on&_txlock=immediate")
		}
	}
	if err != nil {
		return fail("%v", err)
	}
	defer db.Close()
	written := 0
	if len(changes) > 0 {
		var code int
		if written, code = writeMask(db, abs, nameRE, roots, fail); code != exitOK {
			return code
		}
		if written > 0 {
			fmt.Printf("mask-account-paths: %d cell(s) rewritten in one transaction\n", written)
		}
	}
	if written == 0 {
		// No cell to rewrite, yet freed pages may still hold the name.
		held, err := maskResidue(abs, nameRE)
		if err != nil {
			return residue("%v", err)
		}
		if held == "" {
			return exitOK
		}
	}
	// Freed pages and record slack still hold the old bytes until a rebuild.
	if _, err := db.Exec(`VACUUM`); err != nil {
		return residue("VACUUM failed, the file may still hold the name: %v", err)
	}
	if err := db.Close(); err != nil {
		return residue("close: %v", err)
	}
	held, err := maskResidue(abs, nameRE)
	if err != nil {
		return residue("%v", err)
	}
	if held != "" {
		return residue("the name is still present in the bytes of %s", held)
	}
	fmt.Println("mask-account-paths: masked, database rebuilt, raw file holds no occurrence")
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

// maskDriver is the database/sql driver name the write handle is opened with
// (a test registers a counting wrapper under another name).
var maskDriver = "sqlite3"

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
	if n == 0 {
		return 0, exitOK
	}
	if maskBeforeCommit != nil {
		maskBeforeCommit()
	}
	if err := tx.Commit(); err != nil {
		return 0, fail("commit: %v", err)
	}
	return n, exitOK
}

// applyMask plans, writes, audits and validates inside tx, which it neither
// commits nor replaces. Every value the rewrite is decided on is read here.
func applyMask(tx *sql.Tx, abs string, nameRE *regexp.Regexp, roots []string) (int, error) {
	changes, err := planMask(tx, nameRE, roots)
	if err != nil {
		return 0, fmt.Errorf("plan: %w", err)
	}
	if len(changes) == 0 {
		return 0, nil
	}
	if maskAfterPlan != nil {
		maskAfterPlan()
	}
	// A trigger writes outside the plan: it can overwrite what the plan then
	// writes over, or copy the old value somewhere the plan never names. The
	// tracker has none; a database that does is refused, not guessed at.
	if err := requireNoTriggers(tx); err != nil {
		return 0, err
	}
	_, perItem := maskCounts(changes)
	// Everything the verb itself writes must be known before the first write: the
	// rows its stamps touch, the history rows it adds, the sequence row of the
	// history table. A cell whose atm_id names no item would get an audit row for
	// something that is not an item (R4-4): refused here.
	if err := requireForeignKeysOn(tx); err != nil {
		return 0, err
	}
	stampRows, err := stampTargets(tx, perItem)
	if err != nil {
		return 0, err
	}
	histRid, histMax, err := historyBase(tx)
	if err != nil {
		return 0, err
	}
	seqRowid, seqBefore, err := sequenceRow(tx)
	if err != nil {
		return 0, err
	}
	_, before, _, err := validateViolations(tx, abs)
	if err != nil {
		return 0, fmt.Errorf("validate before the rewrite: %w", err)
	}
	// Whole-database invariant (R3-1, R4-1): outside an enumerated allowed set,
	// nothing in any table may differ once EVERY write of the verb has run. The
	// allowed set is: the planned cells, the last_modified of the stamped items
	// and meta rows, the new history rows and the history table's sequence row
	// (both checked separately below). RowsAffected cannot see a row that
	// conflict resolution or a foreign-key action deleted or changed, a snapshot can.
	allowed := plannedCells(changes)
	for _, rowids := range stampRows {
		for _, r := range rowids {
			allowed["items\x00"+strconv.FormatInt(r, 10)+"\x00last_modified"] = true
		}
	}
	for _, c := range changes {
		if c.table == "meta" {
			allowed["meta\x00"+strconv.FormatInt(c.rowid, 10)+"\x00last_modified"] = true
		}
	}
	snapBefore, err := snapshotRows(tx, allowed)
	if err != nil {
		return 0, fmt.Errorf("snapshot before the rewrite: %w", err)
	}
	historyRows := map[string][]int64{}
	for _, c := range changes {
		if err := writeCell(tx, c); err != nil {
			return 0, err
		}
		if c.table == "item_history" {
			if ids := historyRows[c.atmID]; len(ids) == 0 || ids[len(ids)-1] != c.rowid {
				historyRows[c.atmID] = append(ids, c.rowid)
			}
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
			if err := expectOneRow(tx, `UPDATE OR ABORT meta SET last_modified=datetime('now') WHERE `+c.rid+`=?`, c.rowid); err != nil {
				return 0, fmt.Errorf("stamp meta: %w", err)
			}
		}
	}
	for _, id := range maskKeys(perItem) {
		if err := stampItem(tx, id, len(stampRows[id])); err != nil {
			return 0, err
		}
		reason := "local account paths masked by mask-account-paths" + countList(perItem[id])
		if ids := historyRows[id]; len(ids) > 0 {
			text := make([]string, len(ids))
			for i, n := range ids {
				text[i] = strconv.FormatInt(n, 10)
			}
			reason += "; item_history rows rewritten: " + strings.Join(text, ",")
		}
		if err := writeAudit(tx, id, reason); err != nil {
			return 0, err
		}
	}
	snapAfter, err := snapshotRows(tx, allowed)
	if err != nil {
		return 0, fmt.Errorf("snapshot after the rewrite: %w", err)
	}
	if err := checkAllowedDiff(tx, snapBefore, snapAfter, perItem, histRid, histMax, seqRowid, seqBefore); err != nil {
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

// stampItem moves last_modified of the items row(s) of one item; it must touch
// exactly the rows found beforehand.
func stampItem(tx *sql.Tx, id string, want int) error {
	res, err := tx.Exec(`UPDATE OR ABORT items SET last_modified=datetime('now') WHERE atm_id=?`, id)
	if err != nil {
		return fmt.Errorf("stamp %s: %w", id, err)
	}
	if n, err := res.RowsAffected(); err != nil || n != int64(want) {
		return fmt.Errorf("refused, nothing written: the stamp of %s touched %d row(s), expected %d (err %v)", id, n, want, err)
	}
	return nil
}

// writeAudit adds the one `Updated` history row of an affected item. OR ABORT: a
// table's own ON CONFLICT REPLACE must not delete a history row to make room for
// the audit row (R4-1).
func writeAudit(tx *sql.Tx, id, reason string) error {
	if _, err := tx.Exec(`INSERT OR ABORT INTO item_history
		(atm_id, event_type, by, on_date, reason, evidence_path, occurred_at, occurred_at_source)
		VALUES (?,?,?,date('now'),?,NULL,NULL,'UNKNOWN')`, id, "Updated", "AI", reason); err != nil {
		return fmt.Errorf("audit history for %s: %w", id, err)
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

// maskResidue names the database file (or sidecar) whose raw bytes still hold
// the name, "" when none does.
func maskResidue(abs string, nameRE *regexp.Regexp) (string, error) {
	for _, f := range []string{abs, abs + "-wal", abs + "-journal"} {
		raw, err := os.ReadFile(f)
		if os.IsNotExist(err) && f != abs {
			continue
		}
		if err != nil {
			return "", fmt.Errorf("cannot re-read %s: %w", filepath.Base(f), err)
		}
		if nameRE.Match(bytes.ToValidUTF8(raw, []byte{0})) {
			return filepath.Base(f), nil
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

// requireNoTriggers refuses a database that holds a trigger.
func requireNoTriggers(db querier) error {
	rows, err := db.Query(`SELECT name FROM sqlite_master WHERE type='trigger' ORDER BY name`)
	if err != nil {
		return err
	}
	defer rows.Close()
	var names []string
	for rows.Next() {
		var n string
		if err := rows.Scan(&n); err != nil {
			return err
		}
		names = append(names, n)
	}
	if err := rows.Err(); err != nil {
		return err
	}
	if len(names) > 0 {
		return fmt.Errorf("refused, nothing written: the database holds trigger(s) %s; a trigger writes outside the plan",
			strings.Join(names, ", "))
	}
	return nil
}

// plannedCells keys the cells the rewrite is allowed to change.
func plannedCells(changes []maskChange) map[string]bool {
	out := map[string]bool{}
	for _, c := range changes {
		out[c.table+"\x00"+strconv.FormatInt(c.rowid, 10)+"\x00"+c.column] = true
	}
	return out
}

// snapshotRows returns, for every ordinary table, a hash per row over every
// stored column except the planned cells of that row. Virtual tables and their
// shadow tables are left out: the module owns what it stores there; the planned
// cells in them are still written and read back like any other.
func snapshotRows(db querier, planned map[string]bool) (map[string]string, error) {
	tables, err := listTables(db)
	if err != nil {
		return nil, err
	}
	snap := map[string]string{}
	for _, t := range tables {
		if t.kind != "table" {
			continue
		}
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
		sel, kept := []string{"0"}, []string{}
		if !t.noRowid {
			rid, ok := rowidAlias(names)
			if !ok {
				return nil, fmt.Errorf("table %s: no usable row id", t.name)
			}
			sel = []string{rid}
		}
		for _, n := range names {
			if _, g := gen[n]; g {
				continue
			}
			sel = append(sel, cellFingerprint(quoteIdent(n)))
			kept = append(kept, n)
		}
		if err := func() error {
			rows, err := db.Query(`SELECT ` + strings.Join(sel, ",") + ` FROM ` + quoteIdent(t.name))
			if err != nil {
				return err
			}
			defer rows.Close()
			ordinal := int64(0)
			for rows.Next() {
				vals, ptrs := make([]sql.NullString, len(sel)), make([]any, len(sel))
				for i := range vals {
					ptrs[i] = &vals[i]
				}
				if err := rows.Scan(ptrs...); err != nil {
					return err
				}
				key := vals[0].String
				if t.noRowid {
					ordinal++
					key = strconv.FormatInt(ordinal, 10)
				}
				h := sha256.New()
				for i, n := range kept {
					if planned[t.name+"\x00"+key+"\x00"+n] {
						continue
					}
					fmt.Fprintf(h, "%d:%s\n", len(vals[i+1].String), vals[i+1].String)
				}
				snap[t.name+"\x00"+key] = hex.EncodeToString(h.Sum(nil))
			}
			return rows.Err()
		}(); err != nil {
			return nil, fmt.Errorf("table %s: %w", t.name, err)
		}
	}
	return snap, nil
}

// snapDiff is one row that differs: kind is deleted, changed or added.
type snapDiff struct{ table, key, kind string }

func (d snapDiff) String() string { return d.table + " row " + d.key + ": " + d.kind }

// diffSnapshotRows lists the rows that differ, never their content.
func diffSnapshotRows(before, after map[string]string) []snapDiff {
	var out []snapDiff
	split := func(k string) (string, string) {
		i := strings.Index(k, "\x00")
		return k[:i], k[i+1:]
	}
	for k, h := range before {
		t, key := split(k)
		switch a, ok := after[k]; {
		case !ok:
			out = append(out, snapDiff{t, key, "deleted"})
		case a != h:
			out = append(out, snapDiff{t, key, "changed"})
		}
	}
	for k := range after {
		if _, ok := before[k]; !ok {
			t, key := split(k)
			out = append(out, snapDiff{t, key, "added"})
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].String() < out[j].String() })
	return out
}

// diffSnapshots names the rows that differ, never their content.
func diffSnapshots(before, after map[string]string) []string {
	var out []string
	for _, d := range diffSnapshotRows(before, after) {
		out = append(out, d.String())
	}
	return out
}

// cellFingerprint is the SQL that fingerprints one column of a row: the storage
// class and the exact bytes. quote() cannot be used for text and blobs: it stops
// at an embedded NUL (R4-2); hex() sees every byte but loses the class, so both
// are hashed. A REAL goes through quote(), which round-trips the double.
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

// historyBase returns the row-id alias of item_history and its highest row id
// before the rewrite; every row above it is the verb's own.
func historyBase(db querier) (string, int64, error) {
	rid, err := tableRowAlias(db, "item_history")
	if err != nil {
		return "", 0, err
	}
	var max int64
	if err := db.QueryRow(`SELECT coalesce(max(` + rid + `),0) FROM item_history`).Scan(&max); err != nil {
		return "", 0, err
	}
	return rid, max, nil
}

// sequenceRow returns the rowid and seq of item_history's sqlite_sequence row,
// 0, 0 if none.
func sequenceRow(db querier) (int64, int64, error) {
	var n int
	if err := db.QueryRow(`SELECT count(*) FROM sqlite_master WHERE type='table' AND name='sqlite_sequence'`).Scan(&n); err != nil {
		return 0, 0, err
	}
	if n == 0 {
		return 0, 0, nil
	}
	var r, seq sql.NullInt64
	if err := db.QueryRow(`SELECT rowid, seq FROM sqlite_sequence WHERE name='item_history' ORDER BY rowid LIMIT 1`).Scan(&r, &seq); err != nil && err != sql.ErrNoRows {
		return 0, 0, err
	}
	return r.Int64, seq.Int64, nil
}

// checkAllowedDiff compares the snapshots taken before the first write and after
// the last one. What may differ: the new item_history rows (exactly one
// `Updated` row per stamped item, above the previous maximum, nothing else added)
// and an added sqlite_sequence row for item_history. Any other deleted, changed
// or added row refuses the run.
func checkAllowedDiff(db querier, before, after map[string]string, perItem map[string]map[string]int,
	histRid string, histMax int64, seqRowid, seqBefore int64) error {
	var bad []string
	added := map[string]bool{}
	for _, d := range diffSnapshotRows(before, after) {
		switch {
		case d.kind == "added" && d.table == "item_history":
			added[d.key] = true
		case d.table == "sqlite_sequence" && (d.kind == "added" && seqRowid == 0 || d.kind == "changed" && d.key == strconv.FormatInt(seqRowid, 10)):
			// The audit INSERTs move the sequence of item_history, and only that:
			// the row is item_history's and its seq rose by exactly one per audit row
			// (and is the highest new row id).
			var name string
			var seq, top int64
			if err := db.QueryRow(`SELECT name, seq FROM sqlite_sequence WHERE rowid=?`, d.key).Scan(&name, &seq); err != nil || name != "item_history" ||
				db.QueryRow(`SELECT coalesce(max(`+histRid+`),0) FROM item_history`).Scan(&top) != nil || seq != top ||
				seq != seqBefore+int64(len(perItem)) {
				bad = append(bad, d.String())
			}
		default:
			bad = append(bad, d.String())
		}
	}
	if len(bad) > 0 {
		return fmt.Errorf("refused, nothing written: the rewrite changed %d row(s) outside the plan:\n  %s",
			len(bad), strings.Join(bad, "\n  "))
	}
	rows, err := db.Query(`SELECT `+histRid+`, atm_id, event_type FROM item_history WHERE `+histRid+` > ?`, histMax)
	if err != nil {
		return err
	}
	defer rows.Close()
	seen := map[string]bool{}
	for rows.Next() {
		var r int64
		var id, ev string
		if err := rows.Scan(&r, &id, &ev); err != nil {
			return err
		}
		_, planned := perItem[id]
		if !planned || ev != "Updated" || seen[id] || !added[strconv.FormatInt(r, 10)] {
			return fmt.Errorf("refused, nothing written: unexpected new item_history row %d", r)
		}
		seen[id] = true
		delete(added, strconv.FormatInt(r, 10))
	}
	if err := rows.Err(); err != nil {
		return err
	}
	if len(seen) != len(perItem) || len(added) != 0 {
		return fmt.Errorf("refused, nothing written: %d audit row(s) written for %d item(s), %d unexplained new row(s)",
			len(seen), len(perItem), len(added))
	}
	return nil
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
				if nameRE.Match(bytes.ToValidUTF8(v, []byte{0})) {
					return nil, fmt.Errorf("column %s holds the name in a blob; this verb rewrites text only", cols[i])
				}
			case string:
				if !nameRE.MatchString(v) {
					continue
				}
				if tb.noRowid {
					return nil, fmt.Errorf("table %s has no rowid; its cells cannot be rewritten", table)
				}
				masked := maskValue(v, nameRE, roots)
				if nameRE.MatchString(masked) {
					return nil, fmt.Errorf("column %s would still hold the name after the rewrite", cols[i])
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
