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
	"regexp"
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
	args := []string{"--db", dbPath, "--account", fakeAccount, "--apply"}
	// A post-write residue has its own exit code, so a caller can tell it from a
	// refused run that wrote nothing.
	if code := maskAccountPathsCmd(args); code != wantResidueExit {
		t.Fatalf("first apply with a name in the schema exited %d, want %d", code, wantResidueExit)
	}
	// No cell is left to rewrite now: the second run must still not report success.
	if code := maskAccountPathsCmd(args); code != wantResidueExit {
		t.Fatalf("zero-cell apply with a name in the file exited %d, want %d", code, wantResidueExit)
	}
}

const wantResidueExit = 4

// --apply with nothing left to rewrite must still rebuild a file whose free
// pages hold the name.
func TestMaskAccountPathsZeroCellsStillCleansFreedPages(t *testing.T) {
	dbPath := newTestDB(t)
	long := strings.Repeat("see /home/"+fakeAccount+"/a/rather/long/directory/name/to/fill/pages\n", 2000)
	maskExec(t, dbPath, `INSERT OR REPLACE INTO meta(key,value) VALUES('mask_probe',?)`, long)
	maskExec(t, dbPath, `UPDATE meta SET value='clean' WHERE key='mask_probe'`)
	if !rawHoldsName(t, dbPath) {
		t.Fatal("BLIND: no freed page holds the seeded name")
	}
	if code := maskAccountPathsCmd([]string{"--db", dbPath, "--account", fakeAccount, "--apply"}); code != exitOK {
		t.Fatalf("apply exited %d", code)
	}
	if rawHoldsName(t, dbPath) {
		t.Fatal("exit 0 while the file still holds the name in freed pages")
	}
}

func TestMaskAccountPathsRefusesUnsafeRoot(t *testing.T) {
	dbPath, _ := seedNamed(t, "/nowhere")
	before, _ := os.ReadFile(dbPath)
	for _, bad := range []string{"", ".", "..", "./", "repo", "srv/co", "/", "//", "/srv/.."} {
		if code := maskAccountPathsCmd([]string{"--db", dbPath, "--account", fakeAccount,
			"--repo-root", bad, "--apply"}); code != exitUsage {
			t.Errorf("--repo-root %q accepted (exit %d)", bad, code)
		}
	}
	if after, _ := os.ReadFile(dbPath); !bytes.Equal(before, after) {
		t.Fatal("a refused root changed the database")
	}
}

func TestMaskValueStripsRootOnlyAtAPathStart(t *testing.T) {
	nameRE := regexp.MustCompile("(?i)" + fakeAccount)
	root := []string{"/srv/co/"}
	for _, c := range [][2]string{
		{"/srv/co/a", "a"},
		{"see /srv/co/docs/x.md", "see docs/x.md"},
		{"line\n/srv/co/a\t/srv/co/b", "line\na\tb"},
		{"x=/srv/co/a (/srv/co/b) `/srv/co/c` \"/srv/co/d\" '/srv/co/e'", "x=a (b) `c` \"d\" 'e'"},
		{"[/srv/co/a] {/srv/co/b} </srv/co/c> /srv/co/d,/srv/co/e;/srv/co/f|/srv/co/g", "[a] {b} <c> d,e;f|g"},
		{"/srv/co/a /srv/co/b", "a b"},
		// Not a path start.
		{"file:///srv/co/x/y", "file:///srv/co/x/y"},
		{"/mnt/bk/srv/co/z", "/mnt/bk/srv/co/z"},
		{"a./srv/co/z x-/srv/co/z ~/srv/co/z", "a./srv/co/z x-/srv/co/z ~/srv/co/z"},
		// A sibling that shares the root's spelling.
		{"/srv/co-old/x /srv/cox/y /srv/co.bak/z", "/srv/co-old/x /srv/cox/y /srv/co.bak/z"},
		// Stripping would leave nothing, or turn the rest into an absolute path.
		{"cd /srv/co/ && ls /srv/co/", "cd /srv/co/ && ls /srv/co/"},
		{"/srv/co//etc/passwd", "/srv/co//etc/passwd"},
		// The name is masked wherever it stays.
		{"file:///srv/co/" + fakeAccount + "/y", "file:///srv/co/USER/y"},
	} {
		if got := maskValue(c[0], nameRE, root); got != c[1] {
			t.Errorf("maskValue(%q) = %q, want %q", c[0], got, c[1])
		}
	}
}

func maskCapture(t *testing.T, args []string) (string, int) {
	t.Helper()
	f, err := os.CreateTemp(t.TempDir(), "out")
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	oldOut, oldErr := os.Stdout, os.Stderr
	os.Stdout, os.Stderr = f, f
	code := maskAccountPathsCmd(args)
	os.Stdout, os.Stderr = oldOut, oldErr
	b, err := os.ReadFile(f.Name())
	if err != nil {
		t.Fatal(err)
	}
	return string(b), code
}

// A dry run must show what each value becomes, without printing the name.
func TestMaskAccountPathsDryRunShowsEachChange(t *testing.T) {
	root := filepath.Join(t.TempDir(), "repo")
	dbPath, id := seedNamed(t, root)
	maskExec(t, dbPath, `UPDATE meta SET value=? WHERE key='mask_probe'`,
		"kept line\n/home/"+strings.ToUpper(fakeAccount)+"/m and "+root+"/docs/y.md")
	out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount, "--repo-root", root})
	if code != exitOK {
		t.Fatalf("dry run exited %d: %s", code, out)
	}
	if strings.Contains(strings.ToLower(out), fakeAccount) {
		t.Fatalf("dry run output holds the name:\n%s", out)
	}
	want := `"/home/<U>/m and ` + root + `/docs/y.md" -> "/home/USER/m and docs/y.md"`
	if !strings.Contains(out, want) || !strings.Contains(out, "meta.value") {
		t.Fatalf("dry run does not show the change %s:\n%s", want, out)
	}
	if !strings.Contains(out, id) || !strings.Contains(out, "item_history.reason") || strings.Contains(out, "kept line") {
		t.Fatalf("dry run must name the item and column and show changed lines only:\n%s", out)
	}
	// Error messages quote paths, which may hold the name.
	missing := filepath.Join(t.TempDir(), fakeAccount, "none.db")
	out, code = maskCapture(t, []string{"--db", missing, "--account", fakeAccount})
	if code == exitOK || strings.Contains(strings.ToLower(out), fakeAccount) {
		t.Fatalf("missing db: exit %d, output %q", code, out)
	}
}

func TestMaskAccountPathsRefusesMissingDB(t *testing.T) {
	dir := t.TempDir()
	missing := filepath.Join(dir, "sub", "typo.db")
	for _, extra := range [][]string{nil, {"--apply"}} {
		args := append([]string{"--db", missing, "--account", fakeAccount}, extra...)
		if code := maskAccountPathsCmd(args); code != exitUsage {
			t.Errorf("missing --db accepted (exit %d, %v)", code, extra)
		}
	}
	if _, err := os.Stat(filepath.Dir(missing)); !os.IsNotExist(err) {
		t.Fatalf("a mistyped --db path was created: %v", err)
	}
	if code := maskAccountPathsCmd([]string{"--db", dir, "--account", fakeAccount}); code != exitUsage {
		t.Errorf("a directory as --db accepted (exit %d)", code)
	}
}

func TestMaskAccountPathsBumpsModificationStamps(t *testing.T) {
	root := filepath.Join(t.TempDir(), "repo")
	dbPath, id := seedNamed(t, root)
	const old, oldAt = "2000-01-01 00:00:00", "2000-01-01T00:00:00Z"
	maskExec(t, dbPath, `UPDATE items SET last_modified=?, reproduction_state='UNREPRODUCED',
		reproduction_updated_at=?, reproduction_updated_by='User',
		investigation_state='not-started', investigation_updated_at=?, investigation_updated_by='User' WHERE atm_id=?`,
		old, oldAt, oldAt, id)
	maskExec(t, dbPath, `UPDATE meta SET last_modified=? WHERE key='mask_probe'`, old)
	if code := maskAccountPathsCmd([]string{"--db", dbPath, "--account", fakeAccount, "--repo-root", root, "--apply"}); code != exitOK {
		t.Fatalf("apply exited %d", code)
	}
	get := func(col string) string {
		return maskQuery(t, dbPath, `SELECT `+col+` FROM items WHERE atm_id=?`, id)
	}
	if got := get("CAST(last_modified AS TEXT)"); got == old {
		t.Error("items.last_modified not bumped")
	}
	if got := maskQuery(t, dbPath, `SELECT CAST(last_modified AS TEXT) FROM meta WHERE key='mask_probe'`); got == old {
		t.Error("meta.last_modified not bumped")
	}
	if at, by := get("reproduction_updated_at"), get("reproduction_updated_by"); at == oldAt || by != "AI" {
		t.Errorf("reproduction stamp not bumped: %q by %q", at, by)
	}
	// Investigation cells held no name, so their stamp stays.
	if at, by := get("investigation_updated_at"), get("investigation_updated_by"); at != oldAt || by != "User" {
		t.Errorf("investigation stamp changed: %q by %q", at, by)
	}
}

// item_history is append-only: a rewrite of its rows must be traceable.
func TestMaskAccountPathsAuditNamesHistoryRows(t *testing.T) {
	root := filepath.Join(t.TempDir(), "repo")
	dbPath, id := seedNamed(t, root)
	rows := maskQuery(t, dbPath, `SELECT group_concat(id, ',') FROM
		(SELECT id FROM item_history WHERE atm_id=? ORDER BY id)`, id)
	if code := maskAccountPathsCmd([]string{"--db", dbPath, "--account", fakeAccount, "--apply"}); code != exitOK {
		t.Fatalf("apply exited %d", code)
	}
	audit := maskQuery(t, dbPath, `SELECT reason FROM item_history WHERE atm_id=? ORDER BY id DESC LIMIT 1`, id)
	if !strings.Contains(audit, "item_history rows rewritten: "+rows) {
		t.Fatalf("audit row does not name history rows %q: %q", rows, audit)
	}
}
