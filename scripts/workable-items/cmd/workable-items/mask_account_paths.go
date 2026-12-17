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
// --repo-root must be an absolute directory other than "/". Each affected item
// gets one `Updated` history row naming the columns (and the rewritten
// item_history rows), never the value that was there, and its modification
// stamps move. The file is then VACUUMed so no freed page keeps the old bytes,
// and the raw file is checked, also when no cell needed a rewrite. Without
// --apply nothing is written; each changed line is listed old -> new with the
// name shown as <U>. A value it cannot rewrite (a blob, a WITHOUT ROWID table)
// refuses the whole run.
//
// Exit: 0 done (or dry run); 1 refused, nothing written by the rewrite;
// 4 the rewrite is committed or was not needed, but the file may still hold the
// name.
package main

import (
	"bytes"
	"database/sql"
	"flag"
	"fmt"
	"os"
	"os/user"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"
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
	nameRE = regexp.MustCompile("(?i)" + regexp.QuoteMeta(name))
	for i, r := range roots {
		if !filepath.IsAbs(r) || filepath.Clean(r) == "/" {
			return fail("--repo-root %q must be an absolute directory other than /", r)
		}
		roots[i] = filepath.Clean(r)
	}
	// openDB creates what is missing; a mistyped --db must not.
	abs := resolveInvocationRelative(*dbPath)
	if st, err := os.Stat(abs); err != nil || !st.Mode().IsRegular() {
		return fail("--db %s is not an existing database file", *dbPath)
	}
	db, err := openDB(*dbPath)
	if err != nil {
		return fail("%v", err)
	}
	defer db.Close()

	changes, err := planMask(db, nameRE, roots)
	if err != nil {
		return fail("%v", err)
	}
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
	fmt.Printf("mask-account-paths: %d cell(s) in %d item(s) hold the account name%s\n",
		len(changes), len(perItem), countList(perColumn))
	if !*apply {
		for _, c := range changes {
			printMaskChange(c, nameRE)
		}
		return exitOK
	}
	if len(changes) == 0 {
		// No cell to rewrite, yet freed pages may still hold the name.
		held, err := maskResidue(abs, nameRE)
		if err != nil {
			return residue("%v", err)
		}
		if held == "" {
			return exitOK
		}
	} else if code := writeMask(db, changes, perItem, fail); code != exitOK {
		return code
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

// writeMask applies the rewrites, their audit rows and the modification stamps
// in one transaction.
func writeMask(db *sql.DB, changes []maskChange, perItem map[string]map[string]int,
	fail func(string, ...any) int) int {
	tx, err := db.Begin()
	if err != nil {
		return fail("begin: %v", err)
	}
	defer tx.Rollback()
	historyRows := map[string][]int64{}
	stamps := map[string]bool{}
	for _, c := range changes {
		if _, err := tx.Exec(`UPDATE `+quoteIdent(c.table)+` SET `+quoteIdent(c.column)+`=? WHERE rowid=?`,
			c.value, c.rowid); err != nil {
			return fail("update %s.%s: %v", c.table, c.column, err)
		}
		switch {
		case c.table == "item_history":
			if ids := historyRows[c.atmID]; len(ids) == 0 || ids[len(ids)-1] != c.rowid {
				historyRows[c.atmID] = append(ids, c.rowid)
			}
		case c.table == "meta":
			if _, err := tx.Exec(`UPDATE meta SET last_modified=datetime('now') WHERE rowid=?`, c.rowid); err != nil {
				return fail("stamp meta: %v", err)
			}
		case c.table == "items":
			for _, block := range []string{"reproduction", "investigation"} {
				if strings.HasPrefix(c.column, block+"_") {
					stamps[block+"\x00"+c.atmID] = true
				}
			}
		}
	}
	at := recordStatesTimestamp(time.Now())
	for _, key := range maskKeys(stamps) {
		block, id, _ := strings.Cut(key, "\x00")
		if _, err := tx.Exec(`UPDATE items SET `+block+`_updated_at=?, `+block+`_updated_by='AI'
			WHERE atm_id=? AND `+block+`_state NOT IN ('', ?)`, at, id, stateUnset); err != nil {
			return fail("stamp %s of %s: %v", block, id, err)
		}
	}
	for _, id := range maskKeys(perItem) {
		if _, err := tx.Exec(`UPDATE items SET last_modified=datetime('now') WHERE atm_id=?`, id); err != nil {
			return fail("stamp %s: %v", id, err)
		}
		reason := "local account paths masked by mask-account-paths" + countList(perItem[id])
		if ids := historyRows[id]; len(ids) > 0 {
			text := make([]string, len(ids))
			for i, n := range ids {
				text[i] = strconv.FormatInt(n, 10)
			}
			reason += "; item_history rows rewritten: " + strings.Join(text, ",")
		}
		if err := recordHistory(tx, id, "Updated", "AI", reason, ""); err != nil {
			return fail("audit history for %s: %v", id, err)
		}
	}
	if err := tx.Commit(); err != nil {
		return fail("commit: %v", err)
	}
	return exitOK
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
	old, neu := strings.Split(c.old, "\n"), strings.Split(c.value, "\n")
	for i := range old {
		if old[i] != neu[i] {
			fmt.Printf("  %s.%s rowid=%d %s line %d: %q -> %q\n",
				c.table, c.column, c.rowid, hide(c.atmID), i+1, hide(old[i]), hide(neu[i]))
		}
	}
}

// planMask reads every text cell of every table and returns the rewrites.
func planMask(db *sql.DB, nameRE *regexp.Regexp, roots []string) ([]maskChange, error) {
	tables := map[string]string{}
	rows, err := db.Query(`SELECT name, COALESCE(sql,'') FROM sqlite_master WHERE type='table'`)
	if err != nil {
		return nil, err
	}
	for rows.Next() {
		var n, s string
		if err := rows.Scan(&n, &s); err != nil {
			rows.Close()
			return nil, err
		}
		tables[n] = s
	}
	rows.Close()
	if err := rows.Err(); err != nil {
		return nil, err
	}
	var changes []maskChange
	for _, t := range maskKeys(tables) {
		if strings.Contains(strings.ToUpper(tables[t]), "WITHOUT ROWID") {
			return nil, fmt.Errorf("table %s has no rowid; its cells cannot be rewritten", t)
		}
		found, err := planTable(db, t, nameRE, roots)
		if err != nil {
			return nil, fmt.Errorf("table %s: %w", t, err)
		}
		changes = append(changes, found...)
	}
	return changes, nil
}

func planTable(db *sql.DB, table string, nameRE *regexp.Regexp, roots []string) ([]maskChange, error) {
	rows, err := db.Query(`SELECT rowid, * FROM ` + quoteIdent(table))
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
			switch v := vals[i].(type) {
			case []byte:
				if nameRE.Match(bytes.ToValidUTF8(v, []byte{0})) {
					return nil, fmt.Errorf("column %s holds the name in a blob; this verb rewrites text only", cols[i])
				}
			case string:
				if !nameRE.MatchString(v) {
					continue
				}
				changes = append(changes, maskChange{table, cols[i], atmID, v, maskValue(v, nameRE, roots), rowid})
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

func maskValue(v string, nameRE *regexp.Regexp, roots []string) string {
	for _, r := range roots {
		if r = strings.TrimRight(r, "/"); r != "" {
			v = stripRoot(v, r+"/")
		}
	}
	return nameRE.ReplaceAllLiteralString(v, "USER")
}

func stripRoot(v, prefix string) string {
	var out strings.Builder
	from := 0
	for at := 0; ; {
		i := strings.Index(v[at:], prefix)
		if i < 0 {
			break
		}
		i += at
		end := i + len(prefix)
		at = i + 1
		if i < from || (i > 0 && !strings.ContainsRune(maskPathLead, rune(v[i-1]))) ||
			end == len(v) || strings.ContainsRune(maskPathEnd, rune(v[end])) {
			continue
		}
		out.WriteString(v[from:i])
		from, at = end, end
	}
	out.WriteString(v[from:])
	return out.String()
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
