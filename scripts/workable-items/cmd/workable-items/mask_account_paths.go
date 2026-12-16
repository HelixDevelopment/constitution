// mask_account_paths.go — the `mask-account-paths` subcommand (CON-584).
//
// A local operator account name that reached tracker cells cannot be removed by
// any other verb: they rewrite single fields through their own rules, none
// reaches history reasons or block details, and raw SQL is not allowed
// (§11.4.93). This verb rewrites every text cell of every table (the walk reads
// the schema, so a new column is covered without an edit here):
//
//   - a path under --repo-root becomes repo-relative;
//   - every other occurrence of the account name becomes USER.
//
// Each affected item gets one `Updated` history row naming the columns and
// never the value that was there. The file is then VACUUMed so no freed page
// keeps the old bytes, and the raw file is checked. Without --apply nothing is
// written. A value it cannot rewrite (a blob, a WITHOUT ROWID table) refuses
// the whole run.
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
	"strings"
)

// genericAccounts are names too common to be told apart from ordinary text;
// the same list the path gate refuses.
var genericAccounts = map[string]bool{"root": true, "user": true, "admin": true, "runner": true, "build": true, "ubuntu": true}

type maskRoots []string

func (r *maskRoots) String() string     { return strings.Join(*r, ",") }
func (r *maskRoots) Set(v string) error { *r = append(*r, v); return nil }

type maskChange struct {
	table, column, atmID, value string
	rowid                       int64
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
	fail := func(format string, a ...any) int {
		fmt.Fprintf(os.Stderr, "mask-account-paths: "+format+"\n", a...)
		return exitUsage
	}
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
	db, err := openDB(*dbPath)
	if err != nil {
		return fail("%v", err)
	}
	defer db.Close()

	nameRE := regexp.MustCompile("(?i)" + regexp.QuoteMeta(name))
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
	if !*apply || len(changes) == 0 {
		return exitOK
	}

	tx, err := db.Begin()
	if err != nil {
		return fail("begin: %v", err)
	}
	defer tx.Rollback()
	for _, c := range changes {
		if _, err := tx.Exec(`UPDATE `+quoteIdent(c.table)+` SET `+quoteIdent(c.column)+`=? WHERE rowid=?`,
			c.value, c.rowid); err != nil {
			return fail("update %s.%s: %v", c.table, c.column, err)
		}
	}
	for _, id := range maskKeys(perItem) {
		reason := "local account paths masked by mask-account-paths" + countList(perItem[id])
		if err := recordHistory(tx, id, "Updated", "AI", reason, ""); err != nil {
			return fail("audit history for %s: %v", id, err)
		}
	}
	if err := tx.Commit(); err != nil {
		return fail("commit: %v", err)
	}
	// Freed pages and record slack still hold the old bytes until a rebuild.
	if _, err := db.Exec(`VACUUM`); err != nil {
		return fail("cells are masked but VACUUM failed, the file may still hold the name: %v", err)
	}
	if err := db.Close(); err != nil {
		return fail("close: %v", err)
	}
	abs := resolveInvocationRelative(*dbPath)
	for _, f := range []string{abs, abs + "-wal", abs + "-journal"} {
		raw, err := os.ReadFile(f)
		if os.IsNotExist(err) && f != abs {
			continue
		}
		if err != nil {
			return fail("cannot re-read %s: %v", filepath.Base(f), err)
		}
		if nameRE.Match(bytes.ToValidUTF8(raw, []byte{0})) {
			return fail("the name is still present in the bytes of %s", filepath.Base(f))
		}
	}
	fmt.Println("mask-account-paths: masked, database rebuilt, raw file holds no occurrence")
	return exitOK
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
				changes = append(changes, maskChange{table, cols[i], atmID, maskValue(v, nameRE, roots), rowid})
			}
		}
	}
	return changes, rows.Err()
}

func maskValue(v string, nameRE *regexp.Regexp, roots []string) string {
	for _, r := range roots {
		if r = strings.TrimRight(r, "/"); r != "" {
			v = strings.ReplaceAll(v, r+"/", "")
		}
	}
	return nameRE.ReplaceAllLiteralString(v, "USER")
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
