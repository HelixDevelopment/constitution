// mask_account_paths_test.go — `mask-account-paths`, the engine correction verb
// for CON-584: a local account name stored in tracker cells is replaced without
// raw SQL, with audit rows that never copy the value they replaced, and leaves
// no old bytes behind in the database file.
package main

import (
	"bytes"
	"database/sql"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const fakeAccount = "alicewonder"

func maskExec(t *testing.T, dbPath, q string, args ...any) {
	t.Helper()
	db, err := openDB(dbPath)
	if err != nil {
		t.Fatalf("openDB: %v", err)
	}
	defer db.Close()
	if _, err := db.Exec(q, args...); err != nil {
		t.Fatalf("exec %s: %v", q, err)
	}
}

func maskQuery(t *testing.T, dbPath, q string, args ...any) string {
	t.Helper()
	db, err := openDB(dbPath)
	if err != nil {
		t.Fatalf("openDB: %v", err)
	}
	defer db.Close()
	var v sql.NullString
	if err := db.QueryRow(q, args...).Scan(&v); err != nil {
		t.Fatalf("query %s: %v", q, err)
	}
	return v.String
}

func rawHoldsName(t *testing.T, dbPath string) bool {
	t.Helper()
	b, err := os.ReadFile(dbPath)
	if err != nil {
		t.Fatalf("read db: %v", err)
	}
	return bytes.Contains(bytes.ToLower(b), []byte(fakeAccount))
}

// seedNamed stores the fake name in every shape the live tracker held it in,
// plus a table with no item id (meta) so the walk cannot be a fixed column list.
func seedNamed(t *testing.T, root string) (string, string) {
	t.Helper()
	dbPath := newTestDB(t)
	const id = "WIT-902"
	if code := addCmd([]string{"--db", dbPath, "--id", id, "--title", "mask seed item",
		"--description", "a sufficiently long description that clears the floor", "Task", "Low"}); code != exitOK {
		t.Fatalf("seed add exited %d", code)
	}
	home := "/home/" + fakeAccount
	maskExec(t, dbPath, `UPDATE items SET body_md = body_md || ?, reproduction_env=? WHERE atm_id=?`,
		"\nsee "+root+"/docs/x.md and "+home+"/.cache/y user:"+strings.ToUpper(fakeAccount)+",\n",
		"tmp/claude-1000/-home-"+fakeAccount+"-Projects-z", id)
	maskExec(t, dbPath, `UPDATE item_history SET reason=?, evidence_path=? WHERE atm_id=?`,
		"ran in "+home+"/Projects/z", home+"/.claude/settings", id)
	maskExec(t, dbPath, `INSERT INTO operator_block_details(atm_id,what,why_exhausted_alternatives,unblock_condition) VALUES(?,?,?,?)`,
		id, home+"/a", "none", home+"/b")
	maskExec(t, dbPath, `INSERT OR REPLACE INTO meta(key,value) VALUES('mask_probe',?)`, home+"/m")
	return dbPath, id
}

func TestMaskAccountPaths(t *testing.T) {
	root := filepath.Join(t.TempDir(), "repo")
	dbPath, id := seedNamed(t, root)
	args := []string{"--db", dbPath, "--account", fakeAccount, "--repo-root", root}
	histCount := `SELECT COUNT(*) FROM item_history WHERE atm_id=?`

	before, _ := os.ReadFile(dbPath)
	if code := maskAccountPathsCmd(args); code != exitOK {
		t.Fatalf("dry run exited %d", code)
	}
	if after, _ := os.ReadFile(dbPath); !bytes.Equal(before, after) {
		t.Fatal("dry run changed the database")
	}

	n := maskQuery(t, dbPath, histCount, id)
	if code := maskAccountPathsCmd(append(args, "--apply")); code != exitOK {
		t.Fatalf("apply exited %d", code)
	}
	if rawHoldsName(t, dbPath) {
		t.Fatal("database file still holds the name (cell, audit row or free page)")
	}
	body := maskQuery(t, dbPath, `SELECT body_md FROM items WHERE atm_id=?`, id)
	for _, want := range []string{"see docs/x.md and /home/USER/.cache/y user:USER,"} {
		if !strings.Contains(body, want) {
			t.Fatalf("body not masked as %q: %q", want, body)
		}
	}
	if got := maskQuery(t, dbPath, `SELECT value FROM meta WHERE key='mask_probe'`); got != "/home/USER/m" {
		t.Fatalf("meta value = %q", got)
	}
	if got := maskQuery(t, dbPath, histCount, id); got == n {
		t.Fatal("no audit history row appended")
	}
	audit := maskQuery(t, dbPath, `SELECT reason FROM item_history WHERE atm_id=? ORDER BY id DESC LIMIT 1`, id)
	for _, want := range []string{"items.body_md", "item_history.reason", "operator_block_details.what"} {
		if !strings.Contains(audit, want) {
			t.Fatalf("audit row does not name %s: %q", want, audit)
		}
	}

	n = maskQuery(t, dbPath, histCount, id)
	if code := maskAccountPathsCmd(append(args, "--apply")); code != exitOK {
		t.Fatalf("second apply exited %d", code)
	}
	if got := maskQuery(t, dbPath, histCount, id); got != n {
		t.Fatalf("second apply added history rows (%s -> %s)", n, got)
	}
}

func TestMaskAccountPathsRefuses(t *testing.T) {
	dbPath, id := seedNamed(t, "/nowhere")
	for _, bad := range []string{"ab", "root"} {
		if code := maskAccountPathsCmd([]string{"--db", dbPath, "--account", bad, "--apply"}); code != exitUsage {
			t.Fatalf("account %q accepted (exit %d)", bad, code)
		}
	}
	// A value this verb cannot rewrite must stop it before anything is written.
	maskExec(t, dbPath, `UPDATE items SET reproduction_env=? WHERE atm_id=?`,
		[]byte("/home/"+fakeAccount+"/blob"), id)
	before, _ := os.ReadFile(dbPath)
	if code := maskAccountPathsCmd([]string{"--db", dbPath, "--account", fakeAccount, "--apply"}); code != exitUsage {
		t.Fatalf("blob holding the name accepted (exit %d)", code)
	}
	if after, _ := os.ReadFile(dbPath); !bytes.Equal(before, after) {
		t.Fatal("refused run changed the database")
	}
}

// A long value that shrinks frees overflow pages, and freed pages keep their old
// bytes until the file is rebuilt.
func TestMaskAccountPathsRebuildsFreedPages(t *testing.T) {
	root := t.TempDir()
	dbPath, id := seedNamed(t, root)
	long := strings.Repeat("see /home/"+fakeAccount+"/a/rather/long/directory/name/to/fill/pages\n", 2000)
	maskExec(t, dbPath, `UPDATE items SET body_md=? WHERE atm_id=?`, long, id)
	if !rawHoldsName(t, dbPath) {
		t.Fatal("BLIND: the seeded name is not visible in the file")
	}
	if code := maskAccountPathsCmd([]string{"--db", dbPath, "--account", fakeAccount, "--repo-root", root, "--apply"}); code != exitOK {
		t.Fatalf("apply exited %d", code)
	}
	if rawHoldsName(t, dbPath) {
		t.Fatal("the file still holds the name after apply")
	}
}

// The verb rewrites table cells only. A name it cannot reach, here in the schema
// text, must make it fail and not report a clean file.
func TestMaskAccountPathsFailsWhenBytesRemain(t *testing.T) {
	dbPath, _ := seedNamed(t, t.TempDir())
	maskExec(t, dbPath, `CREATE VIEW leak AS SELECT '/home/`+fakeAccount+`/in-schema' AS p`)
	if code := maskAccountPathsCmd([]string{"--db", dbPath, "--account", fakeAccount, "--apply"}); code == exitOK {
		t.Fatal("reported success while the file still holds the name")
	}
}
