// mask_account_paths_test.go — `mask-account-paths`, the engine correction verb
// for CON-584: a local account name stored in tracker cells is replaced without
// raw SQL, with audit rows that never copy the value they replaced, and leaves
// no old bytes behind in the database file.
package main

import (
	"bytes"
	"database/sql"
	"errors"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"sync/atomic"
	"testing"

	sqlite3 "github.com/mattn/go-sqlite3"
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
	// The verb rewrites text, not state: a state block's stamps are part of its
	// body record line, so moving them would desync the two (§11.4.294).
	if at, by := get("reproduction_updated_at"), get("reproduction_updated_by"); at != oldAt || by != "User" {
		t.Errorf("reproduction stamp changed: %q by %q", at, by)
	}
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

// seedEveryFamily writes the name, through the engine's own verbs, into every
// column family the masking verb can rewrite.
func seedEveryFamily(t *testing.T, evDir string) string {
	t.Helper()
	dbPath := newTestDB(t)
	dir := filepath.Dir(dbPath)
	for _, f := range []string{"ev/red.txt", evDir + "/red.txt"} {
		p := filepath.Join(dir, f)
		if err := os.MkdirAll(filepath.Dir(p), 0o700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(p, []byte("captured\n"), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	at := "/home/" + fakeAccount + "/w"
	run := func(what string, code int) {
		t.Helper()
		if code != exitOK {
			t.Fatalf("seed %s exited %d", what, code)
		}
	}
	for _, id := range []string{"WIT-911", "WIT-912", "WIT-913", "WIT-914"} {
		run("add "+id, addCmd([]string{"--db", dbPath, "--id", id, "--title", "probe under " + at,
			"--description", "a sufficiently long description naming " + at + " for the floor",
			"--created-by", fakeAccount, "--assigned-to", fakeAccount, "Bug", "Low"}))
	}
	run("states", updateCmd([]string{"--db", dbPath, "--id", "WIT-911", "--states-updated-by", "AI",
		"--reproduction-state", "reproduced-live", "--reproduction-surface", "live-target",
		"--reproduction-evidence", evDir + "/red.txt", "--reproduction-red-cmd", "cat " + at,
		"--reproduction-green-cmd", "ls " + at, "--reproduction-env", "host of " + fakeAccount,
		"--reproduction-signature", at + " appears", "--investigation-state", "root-cause-found-with-evidence",
		"--investigation-root-cause", "the path " + at + " is stored", "--investigation-evidence", evDir + "/red.txt"}))
	run("blocked repro", updateCmd([]string{"--db", dbPath, "--id", "WIT-912", "--states-updated-by", "AI",
		"--reproduction-state", reproBlocked, "--reproduction-blocker", "no access to " + at}))
	run("block", blockCmd([]string{"--db", dbPath, "--id", "WIT-913", "--details", "run " + at,
		"--why", "only " + fakeAccount + " holds the key", "--unblock", "[A] " + at + " is readable; [B] a new key", "--who", fakeAccount}))
	run("close", closeCmd([]string{"--db", dbPath, "--status", "obsolete", "--evidence", "ev/red.txt", "WIT-914"}))
	run("obsolete details", obsoleteDetailsCmd([]string{"--db", dbPath, "--since", "2026-01-01",
		"--reason", "superseded-by-design-change", "--superseding", "the copy under " + at,
		"--evidence", "ev/red.txt", "WIT-914"}))
	maskExec(t, dbPath, `INSERT OR REPLACE INTO meta(key,value) VALUES('mask_probe',?)`, at)
	maskExec(t, dbPath, `UPDATE item_history SET reason = COALESCE(reason,'') || ?`, " in "+at)
	maskExec(t, dbPath, `INSERT INTO doc_segments(document,seq,kind,raw) VALUES('Issues',9000,'raw',?)`, "prose "+at+"\n")
	return dbPath
}

// What validate accepted before the rewrite it must accept after it.
func TestMaskAccountPathsKeepsValidateClean(t *testing.T) {
	dbPath := seedEveryFamily(t, "ev")
	if code := validateCmd([]string{"--db", dbPath}); code != exitOK {
		t.Fatalf("BLIND: the seed does not validate (exit %d)", code)
	}
	for _, f := range [][2]string{{"items", "title"}, {"items", "description"}, {"items", "body_md"},
		{"items", "created_by"}, {"items", "assigned_to"}, {"items", "reproduction_red_cmd"},
		{"items", "reproduction_green_cmd"}, {"items", "reproduction_env"}, {"items", "reproduction_signature"},
		{"items", "reproduction_blocker"}, {"items", "investigation_root_cause"},
		{"operator_block_details", "what"}, {"operator_block_details", "unblock_condition"},
		{"meta", "value"}, {"doc_segments", "raw"}, {"obsolete_details", "superseding_item"},
		{"item_history", "reason"}} {
		q := `SELECT COUNT(*) FROM ` + f[0] + ` WHERE instr(lower(` + f[1] + `), ?) > 0`
		if maskQuery(t, dbPath, q, fakeAccount) == "0" {
			t.Errorf("BLIND: %s.%s holds no name", f[0], f[1])
		}
	}
	out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount, "--apply"})
	if code != exitOK {
		t.Fatalf("apply exited %d: %s", code, out)
	}
	if code := validateCmd([]string{"--db", dbPath}); code != exitOK {
		t.Fatalf("validate exits %d after the rewrite", code)
	}
}

// A rewrite that would break an invariant validate checks (here an evidence path
// below a directory named after the account) is refused, nothing written.
func TestMaskAccountPathsRefusesToBreakValidate(t *testing.T) {
	dbPath := seedEveryFamily(t, "ev/"+fakeAccount)
	if code := validateCmd([]string{"--db", dbPath}); code != exitOK {
		t.Fatalf("BLIND: the seed does not validate (exit %d)", code)
	}
	before, _ := os.ReadFile(dbPath)
	out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount, "--apply"})
	if code != exitUsage {
		t.Fatalf("apply exited %d: %s", code, out)
	}
	if strings.Contains(strings.ToLower(out), fakeAccount) || !strings.Contains(out, "WIT-911") {
		t.Fatalf("refusal must name the item and hide the name: %s", out)
	}
	if after, _ := os.ReadFile(dbPath); !bytes.Equal(before, after) {
		t.Fatal("refused run changed the database")
	}
}

// Each delimiter is spelled out here, not read from the constants under test.
func TestMaskValueDelimiters(t *testing.T) {
	nameRE := regexp.MustCompile("(?i)" + fakeAccount)
	for _, lead := range []string{" ", "\t", "\r", "\n", "\"", "'", "`", "=", "(", "[", "{", "<", ">", ",", ";", "|"} {
		if got := maskValue("k"+lead+"/srv/co/a", nameRE, []string{"/srv/co"}); got != "k"+lead+"a" {
			t.Errorf("lead %q: %q", lead, got)
		}
	}
	for _, end := range []string{" ", "\t", "\r", "\n", "\"", "'", "`", "=", "(", "[", "{", "<", ">", ",", ";", "|",
		")", "]", "}", "/", "&"} {
		v := "cd /srv/co/" + end + "z"
		if got := maskValue(v, nameRE, []string{"/srv/co"}); got != v {
			t.Errorf("end %q: %q", end, got)
		}
	}
}

// A rest that means something else without the root keeps the root.
func TestMaskValueKeepsRootWhenTheRestChangesMeaning(t *testing.T) {
	nameRE := regexp.MustCompile("(?i)" + fakeAccount)
	root := []string{"/srv/co"}
	for _, rest := range []string{"~x", "~/x", "#x", "-rf", "$HOME", "!x", ":x", "+x", "*", ".", "./x", "..", "../x", "...", ".)", ".. b"} {
		v := "see /srv/co/" + rest
		if got := maskValue(v, nameRE, root); got != v {
			t.Errorf("maskValue(%q) = %q", v, got)
		}
	}
	for _, rest := range []string{".claude/x", "..hidden", "a~", "a#b", "x-y"} {
		if got := maskValue("/srv/co/"+rest, nameRE, root); got != rest {
			t.Errorf("maskValue(/srv/co/%s) = %q", rest, got)
		}
	}
}

// The order of --repo-root arguments must not change the result.
func TestMaskValueNestedRootsLongestWins(t *testing.T) {
	nameRE := regexp.MustCompile("(?i)" + fakeAccount)
	for _, roots := range [][]string{{"/srv/co", "/srv/co/sub"}, {"/srv/co/sub", "/srv/co/"}} {
		for _, c := range [][2]string{
			{"/srv/co/sub/x /srv/co/y", "x y"},
			{"/srv/co/sub/ /srv/co/sub", "/srv/co/sub/ sub"},
		} {
			if got := maskValue(c[0], nameRE, roots); got != c[1] {
				t.Errorf("roots %v: maskValue(%q) = %q, want %q", roots, c[0], got, c[1])
			}
		}
	}
}

func TestMaskResidueReadsSidecars(t *testing.T) {
	nameRE := regexp.MustCompile("(?i)" + fakeAccount)
	for _, suffix := range []string{"", "-wal", "-journal"} {
		db := filepath.Join(t.TempDir(), "x.db")
		for _, s := range []string{"", suffix} {
			body := "clean"
			if s == suffix {
				body = "/home/" + fakeAccount
			}
			if err := os.WriteFile(db+s, []byte(body), 0o600); err != nil {
				t.Fatal(err)
			}
		}
		if held, err := maskResidue(db, nameRE); err != nil || held != "x.db"+suffix {
			t.Errorf("name in %q: held=%q err=%v", "x.db"+suffix, held, err)
		}
	}
}

func TestMaskAccountPathsDryRunWritesNothing(t *testing.T) {
	empty := filepath.Join(t.TempDir(), "empty.db")
	if err := os.WriteFile(empty, nil, 0o600); err != nil {
		t.Fatal(err)
	}
	foreign := filepath.Join(t.TempDir(), "foreign.db")
	db, err := sql.Open("sqlite3", foreign)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := db.Exec(`CREATE TABLE only_mine(v TEXT); INSERT INTO only_mine VALUES('/home/` + fakeAccount + `')`); err != nil {
		t.Fatal(err)
	}
	db.Close()
	for _, p := range []string{empty, foreign} {
		before, _ := os.ReadFile(p)
		if out, code := maskCapture(t, []string{"--db", p, "--account", fakeAccount}); code != exitOK {
			t.Errorf("dry run on %s exited %d: %s", filepath.Base(p), code, out)
		}
		if after, _ := os.ReadFile(p); !bytes.Equal(before, after) {
			t.Errorf("dry run wrote into %s (%d -> %d bytes)", filepath.Base(p), len(before), len(after))
		}
	}
}

// Arguments that cannot be handled are refused, never a panic.
func TestMaskAccountPathsRefusesUnusableArguments(t *testing.T) {
	dbPath, _ := seedNamed(t, "/nowhere")
	before, _ := os.ReadFile(dbPath)
	for _, extra := range [][]string{
		{"--account", "ali\nce"}, {"--account", "ali\tce"}, {"--account", "ali\xffce"},
		// The replacement USER would itself hold these names.
		{"--account", "use"}, {"--account", "SER"},
		{"--account", fakeAccount, "--repo-root", "/srv/co\nx"},
		{"--account", fakeAccount, "--repo-root", "/srv/co\rx"},
		{"--account", fakeAccount, "--repo-root", "/srv/co\xff"},
	} {
		for _, mode := range [][]string{nil, {"--apply"}} {
			args := append(append([]string{"--db", dbPath}, extra...), mode...)
			if _, code := maskCapture(t, args); code != exitUsage {
				t.Errorf("%q accepted (exit %d)", args[2:], code)
			}
		}
	}
	if after, _ := os.ReadFile(dbPath); !bytes.Equal(before, after) {
		t.Fatal("a refused argument changed the database")
	}
	// Refused up front, not only when the database happens to hold the name.
	empty := newTestDB(t)
	created, err := openDB(empty)
	if err != nil {
		t.Fatal(err)
	}
	created.Close()
	if _, code := maskCapture(t, []string{"--db", empty, "--account", fakeAccount}); code != exitOK {
		t.Fatalf("control: the empty database is refused for any name (exit %d)", code)
	}
	for _, name := range []string{"use", "SER"} {
		if out, code := maskCapture(t, []string{"--db", empty, "--account", name}); code != exitUsage {
			t.Errorf("%q accepted on a database without it (exit %d): %s", name, code, out)
		}
	}
}

// A row with no item id is listed without an empty field.
func TestMaskAccountPathsDryRunLineWithoutItem(t *testing.T) {
	dbPath := newTestDB(t)
	maskExec(t, dbPath, `INSERT INTO meta(key,value) VALUES('mask_probe',?)`, "/home/"+fakeAccount)
	out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
	if code != exitOK || !strings.Contains(out, " line 1: ") || strings.Contains(out, "  line 1") {
		t.Fatalf("exit %d, output %q", code, out)
	}
}

// A "?" in --db would cut the connection string short and open another file.
func TestMaskAccountPathsRefusesQueryMarkInDBPath(t *testing.T) {
	dbPath, _ := seedNamed(t, "/nowhere")
	b, err := os.ReadFile(dbPath)
	if err != nil {
		t.Fatal(err)
	}
	dir := t.TempDir()
	odd := filepath.Join(dir, "a?b.db")
	if err := os.WriteFile(odd, b, 0o600); err != nil {
		t.Fatal(err)
	}
	if out, code := maskCapture(t, []string{"--db", odd, "--account", fakeAccount, "--apply"}); code != exitUsage {
		t.Errorf("accepted (exit %d): %s", code, out)
	}
	if _, err := os.Stat(filepath.Join(dir, "a")); !os.IsNotExist(err) {
		t.Errorf("another file was created: %v", err)
	}
}

// CON-584 round 6 (structural v2): every read the rewrite decides on happens in
// the transaction that writes.

// A concurrent edit committed between the first plan and the write must survive.
func TestMaskAccountPathsKeepsAConcurrentEdit(t *testing.T) {
	root := filepath.Join(t.TempDir(), "repo")
	dbPath, id := seedNamed(t, root)
	maskBeforeWrite = func() {
		maskBeforeWrite = nil
		maskExec(t, dbPath, `UPDATE items SET body_md = body_md || ? WHERE atm_id=?`, "\nCONCURRENT-EDIT\n", id)
	}
	defer func() { maskBeforeWrite = nil }()
	if code := maskAccountPathsCmd([]string{"--db", dbPath, "--account", fakeAccount, "--repo-root", root, "--apply"}); code != exitOK {
		t.Fatalf("apply exited %d", code)
	}
	body := maskQuery(t, dbPath, `SELECT body_md FROM items WHERE atm_id=?`, id)
	if !strings.Contains(body, "CONCURRENT-EDIT") {
		t.Fatalf("lost update: the concurrent edit is gone: %q", body)
	}
}

// A concurrent edit that ADDS the name between plan and write is masked too.
func TestMaskAccountPathsMasksNameAddedConcurrently(t *testing.T) {
	root := filepath.Join(t.TempDir(), "repo")
	dbPath, id := seedNamed(t, root)
	maskBeforeWrite = func() {
		maskBeforeWrite = nil
		maskExec(t, dbPath, `UPDATE items SET title = title || ? WHERE atm_id=?`, " /home/"+fakeAccount+"/late", id)
	}
	defer func() { maskBeforeWrite = nil }()
	if code := maskAccountPathsCmd([]string{"--db", dbPath, "--account", fakeAccount, "--apply"}); code != exitOK {
		t.Fatalf("apply exited %d", code)
	}
	if rawHoldsName(t, dbPath) {
		t.Fatalf("the name added in the window is still in the file")
	}
}

// A legacy database (pre-representation items table, rowid gap that the
// migration compacts) must not be rewritten with rowids planned before it.
func TestMaskAccountPathsLegacyRowidGap(t *testing.T) {
	dbPath := filepath.Join(t.TempDir(), "legacy.db")
	raw, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	_, err = raw.Exec(`CREATE TABLE items (atm_id TEXT NOT NULL, type TEXT NOT NULL, status TEXT NOT NULL,
		severity TEXT, title TEXT NOT NULL, description TEXT NOT NULL, forensic_anchor TEXT,
		closure_criteria TEXT, composes_with TEXT, current_location TEXT NOT NULL DEFAULT 'Issues',
		body_md TEXT, created_at TEXT NOT NULL DEFAULT (datetime('now')),
		last_modified TEXT NOT NULL DEFAULT (datetime('now')), PRIMARY KEY (atm_id, current_location));
	INSERT INTO items(atm_id,type,status,severity,title,description,body_md) VALUES
	 ('WIT-001','Task','Queued','Low','a','a desc','body of A'),
	 ('WIT-002','Task','Queued','Low','b','b desc','body of B'),
	 ('WIT-003','Task','Queued','Low','c','c desc','body of C ran in /home/` + fakeAccount + `/x'),
	 ('WIT-004','Task','Queued','Low','d','d desc','body of D');
	DELETE FROM items WHERE atm_id='WIT-002';`)
	raw.Close()
	if err != nil {
		t.Fatal(err)
	}
	if code := maskAccountPathsCmd([]string{"--db", dbPath, "--account", fakeAccount, "--apply"}); code != exitOK {
		t.Fatalf("apply exited %d", code)
	}
	if got := maskQuery(t, dbPath, `SELECT body_md FROM items WHERE atm_id='WIT-004'`); got != "body of D" {
		t.Errorf("WIT-004 body overwritten: %q", got)
	}
	if got := maskQuery(t, dbPath, `SELECT body_md FROM items WHERE atm_id='WIT-001'`); got != "body of A" {
		t.Errorf("WIT-001 body overwritten: %q", got)
	}
	if got := maskQuery(t, dbPath, `SELECT body_md FROM items WHERE atm_id='WIT-003'`); strings.Contains(got, fakeAccount) || !strings.Contains(got, "USER") {
		t.Errorf("WIT-003 not masked: %q", got)
	}
}

// A violation that exists before the rewrite and quotes a path below
// --repo-root is not new after it.
func TestMaskAccountPathsPreexistingViolationUnderRoot(t *testing.T) {
	dbPath := seedEveryFamily(t, "ev")
	root := "/home/" + fakeAccount + "/co"
	maskExec(t, dbPath, `UPDATE item_history SET evidence_path=? WHERE atm_id='WIT-914' AND event_type='Obsolete'`, root+"/docs/missing.txt")
	if code := validateCmd([]string{"--db", dbPath}); code == exitOK {
		t.Fatalf("BLIND: the seeded violation is not reported")
	}
	out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount, "--apply", "--repo-root", root})
	if code != exitOK {
		t.Fatalf("pre-existing violation made the run refuse (exit %d): %s", code, out)
	}
}

// A database that is not a tracker is refused before anything touches it.
func TestMaskAccountPathsRefusesNonTrackerDB(t *testing.T) {
	dbPath := filepath.Join(t.TempDir(), "other.db")
	raw, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	_, err = raw.Exec(`CREATE TABLE notes (t TEXT); INSERT INTO notes VALUES ('/home/` + fakeAccount + `/x')`)
	raw.Close()
	if err != nil {
		t.Fatal(err)
	}
	before, _ := os.ReadFile(dbPath)
	_, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount, "--apply"})
	if code != exitUsage {
		t.Fatalf("exit %d, want %d", code, exitUsage)
	}
	if after, _ := os.ReadFile(dbPath); !bytes.Equal(before, after) {
		t.Fatalf("a non-tracker database was modified")
	}
	rawdb, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer rawdb.Close()
	var tables string
	if err := rawdb.QueryRow(`SELECT group_concat(name) FROM sqlite_master WHERE type='table'`).Scan(&tables); err != nil {
		t.Fatal(err)
	}
	if tables != "notes" {
		t.Fatalf("tracker schema injected: %s", tables)
	}
}

// From the plan on, no other writer can commit until the rewrite does.
func TestMaskAccountPathsHoldsTheWriteLockFromThePlan(t *testing.T) {
	root := filepath.Join(t.TempDir(), "repo")
	dbPath, id := seedNamed(t, root)
	var werr error
	maskAfterPlan = func() {
		maskAfterPlan = nil
		other, err := sql.Open("sqlite3", dbPath+"?_busy_timeout=0")
		if err != nil {
			werr = err
			return
		}
		defer other.Close()
		_, werr = other.Exec(`UPDATE items SET body_md = body_md || 'X' WHERE atm_id=?`, id)
	}
	defer func() { maskAfterPlan = nil }()
	if code := maskAccountPathsCmd([]string{"--db", dbPath, "--account", fakeAccount, "--repo-root", root, "--apply"}); code != exitOK {
		t.Fatalf("apply exited %d", code)
	}
	requireBusy(t, werr, "another writer between the plan and the rewrite")
}

// Round 1 of v2 review (R1-1): nothing may commit while the WRITTEN plan is read.
// Armed from maskBeforeWrite, so only the plan made for the write is watched.
func TestMaskAccountPathsPlanWindowIsClosed(t *testing.T) {
	root := filepath.Join(t.TempDir(), "repo")
	dbPath, id := seedNamed(t, root)
	var werr error
	maskBeforeWrite = func() {
		maskBeforeWrite = nil
		maskDuringPlan = func() {
			maskDuringPlan = nil
			other, err := sql.Open("sqlite3", dbPath+"?_busy_timeout=0")
			if err != nil {
				werr = err
				return
			}
			defer other.Close()
			_, werr = other.Exec(`UPDATE items SET body_md = body_md || ? WHERE atm_id=?`, "\nDURING-PLAN-EDIT\n", id)
		}
	}
	defer func() { maskBeforeWrite, maskDuringPlan = nil, nil }()
	if code := maskAccountPathsCmd([]string{"--db", dbPath, "--account", fakeAccount, "--repo-root", root, "--apply"}); code != exitOK {
		t.Fatalf("apply exited %d", code)
	}
	body := maskQuery(t, dbPath, `SELECT body_md FROM items WHERE atm_id=?`, id)
	if werr == nil && !strings.Contains(body, "DURING-PLAN-EDIT") {
		t.Fatalf("lost update: an edit committed during the written plan is gone")
	}
	requireBusy(t, werr, "a writer during the written plan")
}

// R1-2: every column the schema check requires is pinned, bytes unchanged.
func TestMaskAccountPathsRefusesItemsTableMissingAColumn(t *testing.T) {
	all := []string{"atm_id", "type", "status", "title"}
	for _, missing := range all {
		var cols []string
		for _, c := range all {
			if c != missing {
				cols = append(cols, c+" TEXT")
			}
		}
		dbPath := filepath.Join(t.TempDir(), "partial.db")
		raw, err := sql.Open("sqlite3", dbPath)
		if err != nil {
			t.Fatal(err)
		}
		_, err = raw.Exec(`CREATE TABLE items (` + strings.Join(cols, ",") + `, note TEXT); INSERT INTO items(note) VALUES ('/home/` + fakeAccount + `/x')`)
		raw.Close()
		if err != nil {
			t.Fatal(err)
		}
		before, _ := os.ReadFile(dbPath)
		_, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount, "--apply"})
		if code != exitUsage {
			t.Errorf("missing %s: exit %d, want %d", missing, code, exitUsage)
		}
		if after, _ := os.ReadFile(dbPath); !bytes.Equal(before, after) {
			t.Errorf("missing %s: the file was modified", missing)
		}
	}
}

// R1-3: a violation that exists before the rewrite is never counted as new,
// whatever form its path takes relative to the root.
func TestMaskAccountPathsPreexistingViolationForms(t *testing.T) {
	root := "/home/" + fakeAccount + "/co"
	for name, ev := range map[string]string{
		"sibling-of-root": "/home/" + fakeAccount + "/co2/docs/missing.txt",
		"file-uri":        "file://" + root + "/docs/missing.txt",
		"under-root":      root + "/docs/missing.txt",
		"after-delimiter": "see " + root + "/docs/missing.txt",
	} {
		dbPath := seedEveryFamily(t, "ev")
		maskExec(t, dbPath, `UPDATE item_history SET evidence_path=? WHERE atm_id='WIT-914' AND event_type='Obsolete'`, ev)
		if code := validateCmd([]string{"--db", dbPath}); code == exitOK {
			t.Fatalf("%s: BLIND, the seeded violation is not reported", name)
		}
		out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount, "--apply", "--repo-root", root})
		if code != exitOK {
			t.Errorf("%s: pre-existing violation made the run refuse (exit %d): %s", name, code, out)
		}
	}
}

// R1-4: a column declared DATE/DATETIME/TIMESTAMP is read as text; dry run and
// apply agree.
func TestMaskAccountPathsSeesDateDeclaredColumns(t *testing.T) {
	root := filepath.Join(t.TempDir(), "repo")
	dbPath, _ := seedNamed(t, root)
	maskExec(t, dbPath, `CREATE TABLE extra(d DATETIME, e DATE, f TIMESTAMP)`)
	maskExec(t, dbPath, `INSERT INTO extra VALUES (?,?,?)`, "/home/"+fakeAccount+"/d", "/home/"+fakeAccount+"/e", "/home/"+fakeAccount+"/f")
	out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount})
	if code != exitOK || !strings.Contains(out, "extra.d") || !strings.Contains(out, "extra.e") || !strings.Contains(out, "extra.f") {
		t.Fatalf("dry run misses the date-declared columns (exit %d): %s", code, out)
	}
	if code := maskAccountPathsCmd([]string{"--db", dbPath, "--account", fakeAccount, "--apply"}); code != exitOK {
		t.Fatalf("apply exited %d", code)
	}
	if rawHoldsName(t, dbPath) {
		t.Fatalf("the name is still in the file")
	}
	if got := maskQuery(t, dbPath, `SELECT CAST(d AS TEXT) FROM extra`); got != "/home/USER/d" {
		t.Fatalf("extra.d = %q", got)
	}
}

// R1-10: a relative --db with PWD unset works (the read-only URI is absolute).
func TestMaskAccountPathsRelativeDBWithoutPWD(t *testing.T) {
	root := filepath.Join(t.TempDir(), "repo")
	dbPath, _ := seedNamed(t, root)
	wd, _ := os.Getwd()
	if err := os.Chdir(filepath.Dir(dbPath)); err != nil {
		t.Fatal(err)
	}
	defer os.Chdir(wd)
	t.Setenv("PWD", "")
	rel := filepath.Base(dbPath)
	if out, code := maskCapture(t, []string{"--db", rel, "--account", fakeAccount}); code != exitOK {
		t.Fatalf("dry run exited %d: %s", code, out)
	}
	if code := maskAccountPathsCmd([]string{"--db", rel, "--account", fakeAccount, "--apply"}); code != exitOK {
		t.Fatalf("apply exited %d", code)
	}
	if rawHoldsName(t, dbPath) {
		t.Fatalf("the name is still in the file")
	}
}

// CON-584 round 2 of v2 review (structural round): the rewrite writes back
// exactly the value it planned, into exactly the row it read.

// R2-2: a column named rowid / oid / _rowid_ must not hide the row identity.
func TestMaskAccountPathsColumnNamedLikeRowid(t *testing.T) {
	for _, shadow := range []string{"rowid", "oid", "_rowid_", "ROWID"} {
		root := filepath.Join(t.TempDir(), "repo")
		dbPath, _ := seedNamed(t, root)
		maskExec(t, dbPath, `CREATE TABLE extra3("`+shadow+`" INTEGER, note TEXT)`)
		maskExec(t, dbPath, `INSERT INTO extra3 VALUES (7, ?)`, "/home/"+fakeAccount+"/n")
		maskExec(t, dbPath, `INSERT INTO extra3 VALUES (7, 'keep me')`)
		out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount, "--apply"})
		if code != exitOK {
			t.Fatalf("%s: exit %d: %s", shadow, code, out)
		}
		kept := maskQuery(t, dbPath, `SELECT count(*) FROM extra3 WHERE note='keep me'`)
		masked := maskQuery(t, dbPath, `SELECT count(*) FROM extra3 WHERE note='/home/USER/n'`)
		if kept != "1" || masked != "1" {
			t.Fatalf("%s: an unrelated row was overwritten (kept=%s masked=%s)", shadow, kept, masked)
		}
	}
}

// R2-2: all three aliases taken: the table is refused, bytes unchanged.
func TestMaskAccountPathsRefusesTableWithEveryRowidAliasTaken(t *testing.T) {
	root := filepath.Join(t.TempDir(), "repo")
	dbPath, _ := seedNamed(t, root)
	maskExec(t, dbPath, `CREATE TABLE extra4(rowid INTEGER, oid INTEGER, _rowid_ INTEGER, note TEXT)`)
	maskExec(t, dbPath, `INSERT INTO extra4 VALUES (1,1,1,?)`, "/home/"+fakeAccount+"/n")
	before, _ := os.ReadFile(dbPath)
	out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount, "--apply"})
	if code == exitOK {
		t.Fatalf("a table with no usable row id was rewritten: %s", out)
	}
	after, _ := os.ReadFile(dbPath)
	if !bytes.Equal(before, after) {
		t.Fatalf("refused run changed the file")
	}
}

// R2-3: masked text must come back as TEXT equal to what was planned; a column
// whose affinity would convert it makes the run refuse and roll back.
func TestMaskAccountPathsRefusesNumericAffinityConversion(t *testing.T) {
	for _, decl := range []string{"INT", "INTEGER", "REAL", "NUMERIC", "DATE", "DATETIME", "TIMESTAMP", "DECIMAL(5,2)"} {
		for _, tail := range []string{"/2026", "/007", "/1e3"} {
			root := "/home/" + fakeAccount + "/repo"
			dbPath, _ := seedNamed(t, root)
			maskExec(t, dbPath, `CREATE TABLE extra(n `+decl+`)`)
			maskExec(t, dbPath, `INSERT INTO extra VALUES (?)`, root+tail)
			before, _ := os.ReadFile(dbPath)
			out, code := maskCapture(t, []string{"--db", dbPath, "--account", fakeAccount, "--apply", "--repo-root", root})
			if code == exitOK {
				if got := maskQuery(t, dbPath, `SELECT typeof(n)||':'||CAST(n AS TEXT) FROM extra`); got != "text:"+tail[1:] {
					t.Errorf("%s %s: stored value changed to %q (exit 0)", decl, tail, got)
				}
				continue
			}
			after, _ := os.ReadFile(dbPath)
			if !bytes.Equal(before, after) {
				t.Errorf("%s %s: refused run changed the file: %s", decl, tail, out)
			}
		}
	}
}

// R2-5: the rival writer must be refused by the database lock, not fail some
// other way (open error, missing table...).
func requireBusy(t *testing.T, err error, what string) {
	t.Helper()
	var se sqlite3.Error
	if !errors.As(err, &se) || (se.Code != sqlite3.ErrBusy && se.Code != sqlite3.ErrLocked) {
		t.Fatalf("%s: expected the SQLite lock error (busy/locked), got %v", what, err)
	}
}

var maskCommits int64

func init() {
	sql.Register("sqlite3_mask_commitcount", &sqlite3.SQLiteDriver{ConnectHook: func(c *sqlite3.SQLiteConn) error {
		c.RegisterCommitHook(func() int { atomic.AddInt64(&maskCommits, 1); return 0 })
		return nil
	}})
}

// R2-1 (structural): plan and writes are ONE transaction. The write handle
// counts commits; none may have happened by the time of the final commit.
// (PRAGMA data_version was measured: it does not move inside an open
// transaction's snapshot, so it cannot witness a gap and is not used.)
func TestMaskAccountPathsPlanAndWriteAreOneTransaction(t *testing.T) {
	root := filepath.Join(t.TempDir(), "repo")
	dbPath, _ := seedNamed(t, root)
	maskDriver = "sqlite3_mask_commitcount"
	atomic.StoreInt64(&maskCommits, 0)
	var atCommit int64 = -1
	maskBeforeCommit = func() { atCommit = atomic.LoadInt64(&maskCommits) }
	defer func() { maskDriver, maskBeforeCommit = "sqlite3", nil }()
	if code := maskAccountPathsCmd([]string{"--db", dbPath, "--account", fakeAccount, "--repo-root", root, "--apply"}); code != exitOK {
		t.Fatalf("apply exited %d", code)
	}
	if atCommit != 0 {
		t.Fatalf("%d commit(s) on the write handle before the final commit: plan and write are not one transaction", atCommit)
	}
}

// R2-2: every cell update must touch exactly one row.
func TestMaskExpectOneRow(t *testing.T) {
	dbPath := newTestDB(t)
	maskExec(t, dbPath, `CREATE TABLE one(a TEXT)`)
	maskExec(t, dbPath, `INSERT INTO one VALUES ('x'),('x')`)
	db, err := openDB(dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	tx, err := db.Begin()
	if err != nil {
		t.Fatal(err)
	}
	defer tx.Rollback()
	if err := expectOneRow(tx, `UPDATE one SET a='y' WHERE rowid=1`); err != nil {
		t.Fatalf("one row refused: %v", err)
	}
	if err := expectOneRow(tx, `UPDATE one SET a='y' WHERE rowid=99`); err == nil {
		t.Fatalf("zero rows accepted")
	}
	if err := expectOneRow(tx, `UPDATE one SET a='z'`); err == nil {
		t.Fatalf("two rows accepted")
	}
}

// R2-1: a transaction that was overtaken (WAL lets a deferred one be) cannot
// write: SQLite refuses, the run errors, the other edit survives.
func TestMaskAccountPathsOvertakenTransactionCannotWrite(t *testing.T) {
	root := filepath.Join(t.TempDir(), "repo")
	dbPath, id := seedNamed(t, root)
	maskExec(t, dbPath, `PRAGMA journal_mode=WAL`)
	db, err := sql.Open("sqlite3", dbPath+"?_foreign_keys=on")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	nameRE := regexp.MustCompile("(?i)" + fakeAccount)
	maskAfterPlan = func() {
		maskAfterPlan = nil
		maskExec(t, dbPath, `UPDATE items SET body_md = body_md || 'GAP' WHERE atm_id=?`, id)
	}
	defer func() { maskAfterPlan = nil }()
	tx, err := db.Begin()
	if err != nil {
		t.Fatal(err)
	}
	defer tx.Rollback()
	if _, err = applyMask(tx, dbPath, nameRE, nil); err == nil {
		t.Fatalf("a transaction overtaken by another commit wrote")
	}
	tx.Rollback()
	if body := maskQuery(t, dbPath, `SELECT body_md FROM items WHERE atm_id=?`, id); !strings.HasSuffix(body, "GAP") {
		t.Fatalf("the other edit was lost")
	}
}
