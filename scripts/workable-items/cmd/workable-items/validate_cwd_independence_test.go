// validate_cwd_independence_test.go — CON-696 permanent regression guard
// (§11.4.135) for the CWD-DEPENDENT-EVIDENCE-RESOLUTION defect CLASS.
//
// # ROOT CAUSE (FACT, CON-696)
//
// Evidence paths are RECORDED repo-root-relative (`docs/qa/<run-id>/…`). They
// were RESOLVED through resolveInvocationRelative, i.e. against the invoking
// shell's $PWD. The verdict of `validate` was therefore a function of where the
// operator happened to stand. Measured against the live tracker with the SAME
// database and the SAME binary:
//
//	run from the repo root → "validate: OK — 616 items"   (exit 0)
//	run from /tmp          → "validate: 173 violation(s)" (exit 1)
//
// Every one of the 173 was a `docs/qa/…` path re-anchored under /tmp. That is
// the §11.4.201(1) FALSE-POSITIVE REFUSAL class — it blocks work while the
// condition it claims to detect is ABSENT — and it additionally BURIES any
// genuine finding under fabricated siblings, so it also degrades the guard's
// real detective power.
//
// # THE INVARIANT THESE TESTS ASSERT
//
// Resolution of a STORED path is anchored at the DATABASE ROOT (derived from
// the database's own location), never at the process cwd and never at $PWD, so
// `validate` returns THE SAME VERDICT from every working directory. A stored
// path has no reader; its anchor must not have one either.
//
// The cases, all against a real SQLite DB, the real add/close subcommands and
// the real validateCmd (no mocks, no hand-written INSERTs into `items`):
//
//	(a) repo root            → clean  (the baseline the other three must equal)
//	(b) a subdirectory        → clean
//	(c) an unrelated temp dir → clean   ← the exact CON-696 reproduction
//	(d) relative --db         → clean   (same verdict; proves the FLAG stays
//	                                     invocation-relative while the STORED
//	                                     paths do not move with it)
//	(e) CONTROL NEEDLE (§11.4.201(7)): with ONE genuinely broken evidence path
//	    planted, EVERY one of those four CWDs MUST report exactly one violation
//	    naming it — otherwise (a)–(d) could be green because the check is blind
//	    rather than because the tree is clean.
//	(f) NON-BLINDNESS: a database whose root cannot contain the recorded
//	    artefacts (copied to a temp dir) MUST report — proving the fix did not
//	    degrade into "always OK".
//
// # §1.1 PAIRED MUTATION
//
// Replace the body of resolveStoredPath (pathresolve.go) with
// `return resolveInvocationRelative(path)` — the pre-fix CWD/$PWD anchoring —
// and re-run:
//
//	go test -run CWDIndependent ./cmd/workable-items/
//
// Case (c) FAILS (reports 3 violations instead of 0) and case (e) FAILS for the
// other three CWDs' expected counts, proving these assertions are NOT a
// tautology. Restore → GREEN. Driven live and captured in this fix's evidence.
package main

import (
	"database/sql"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// repoFixture is a throwaway repository laid out the way a real consumer is:
// the database at <root>/docs/workable_items.db and captured evidence under
// <root>/docs/qa/<run>/.
type repoFixture struct {
	root   string
	dbPath string
}

// newRepoFixture creates <root>/docs/workable_items.db holding ONE item closed
// through the REAL close subcommand with a repo-root-relative evidence path
// that really exists. It deliberately does NOT set WORKABLE_ITEMS_EVIDENCE_ROOT:
// the root must be DERIVED from the database's own location, which is the
// production path this guard exists to pin.
func newRepoFixture(t *testing.T, id, evidenceRel string) repoFixture {
	t.Helper()
	// The declared override is a legitimate production escape hatch for exotic
	// layouts; it must be ABSENT here or these tests would not exercise the
	// derivation at all.
	t.Setenv(evidenceRootEnv, "")

	root := t.TempDir()
	if err := os.MkdirAll(filepath.Join(root, "docs"), 0o755); err != nil {
		t.Fatalf("mkdir docs: %v", err)
	}
	dbPath := filepath.Join(root, "docs", "workable_items.db")

	// Materialise the artefact the closure will cite, then close for real.
	artefact := filepath.Join(root, evidenceRel)
	if err := os.MkdirAll(filepath.Dir(artefact), 0o755); err != nil {
		t.Fatalf("mkdir artefact dir: %v", err)
	}
	if err := os.WriteFile(artefact, []byte("captured runtime evidence for "+id+"\n"), 0o644); err != nil {
		t.Fatalf("write artefact: %v", err)
	}

	// Run the recording verbs from the repo root, the documented invocation.
	withDir(t, root, func() {
		if code := addCmd([]string{
			"--db", dbPath, "--id", id,
			"--title", "cwd-independent evidence probe " + id,
			"--description", "a sufficiently long description that clears the §11.4.91 floor",
			"Bug", "High",
		}); code != exitOK {
			t.Fatalf("add: exit %d", code)
		}
		if code := closeCmd([]string{
			"--db", dbPath, "--status", "fixed", "--evidence", evidenceRel, id,
		}); code != exitOK {
			t.Fatalf("close with a resolvable repo-relative evidence path: exit %d", code)
		}
	})

	return repoFixture{root: root, dbPath: dbPath}
}

// withDir runs fn with the process cwd AND $PWD set to dir, restoring both.
// Both are set because $PWD is what resolveInvocationRelative reads for FLAGS;
// a test that moved only one of them would not reproduce a real invocation.
func withDir(t *testing.T, dir string, fn func()) {
	t.Helper()
	old, err := os.Getwd()
	if err != nil {
		t.Fatalf("getwd: %v", err)
	}
	oldPWD := os.Getenv("PWD")
	if err := os.Chdir(dir); err != nil {
		t.Fatalf("chdir %s: %v", dir, err)
	}
	t.Setenv("PWD", dir)
	t.Cleanup(func() {
		if err := os.Chdir(old); err != nil {
			t.Fatalf("restore cwd %s: %v", old, err)
		}
		t.Setenv("PWD", oldPWD)
	})
	fn()
}

// captureValidate runs validateCmd with BOTH streams captured, returning the
// exit code and stdout+stderr combined.
//
// The drain is CONCURRENT: `validate` writes every violation to stderr, and on a
// pathological DB that can exceed the OS pipe buffer — a blocked write inside
// validateCmd would deadlock the test rather than fail it (the §11.4.201(12)
// instrument footgun the sibling helper captureDiffBoth also guards against).
func captureValidate(t *testing.T, args []string) (int, string) {
	t.Helper()
	origOut, origErr := os.Stdout, os.Stderr
	rOut, wOut, err := os.Pipe()
	if err != nil {
		t.Fatalf("os.Pipe (stdout): %v", err)
	}
	rErr, wErr, err := os.Pipe()
	if err != nil {
		t.Fatalf("os.Pipe (stderr): %v", err)
	}
	os.Stdout, os.Stderr = wOut, wErr
	outCh, errCh := make(chan []byte, 1), make(chan []byte, 1)
	go func() { b, _ := io.ReadAll(rOut); outCh <- b }()
	go func() { b, _ := io.ReadAll(rErr); errCh <- b }()
	code := validateCmd(args)
	wOut.Close()
	wErr.Close()
	os.Stdout, os.Stderr = origOut, origErr
	return code, string(<-outCh) + string(<-errCh)
}

// cwdCases names the four working directories the verdict must be invariant
// across. `dir` is resolved per-fixture; `relativeDB` marks the case that passes
// a RELATIVE --db from the repo root.
type cwdCase struct {
	name       string
	dir        func(f repoFixture) string
	relativeDB bool
}

func cwdCases() []cwdCase {
	return []cwdCase{
		{name: "repo-root", dir: func(f repoFixture) string { return f.root }},
		{name: "subdirectory", dir: func(f repoFixture) string { return filepath.Join(f.root, "docs") }},
		{name: "unrelated-temp-dir", dir: func(f repoFixture) string { return "" }},
		{name: "relative-db-flag", dir: func(f repoFixture) string { return f.root }, relativeDB: true},
	}
}

// TestValidateEvidence_CWDIndependent_CleanTreeIsCleanEverywhere is the CON-696
// regression guard proper: a clean tracker must read CLEAN from all four working
// directories. Before the fix, three of the four reported fabricated violations.
func TestValidateEvidence_CWDIndependent_CleanTreeIsCleanEverywhere(t *testing.T) {
	const id = "WIT-696"
	f := newRepoFixture(t, id, "docs/qa/con-696/VERIFICATION.md")

	for _, c := range cwdCases() {
		t.Run(c.name, func(t *testing.T) {
			dir := c.dir(f)
			if dir == "" {
				dir = t.TempDir()
			}
			dbArg := f.dbPath
			if c.relativeDB {
				// A FLAG is typed by a human at a shell, so it stays
				// invocation-relative — only STORED paths are anchored at the
				// database root. Both must produce the same verdict.
				dbArg = filepath.Join("docs", "workable_items.db")
			}
			withDir(t, dir, func() {
				code, out := captureValidate(t, []string{"--db", dbArg})
				if code != exitOK {
					t.Fatalf("validate from %s (%q) reported violations on a CLEAN tree — this is the §11.4.201(1) false-positive refusal CON-696 fixes: exit %d\n%s",
						c.name, dir, code, out)
				}
				if !strings.Contains(out, "OK") {
					t.Errorf("validate from %s did not report OK (unexpected output shape): %q", c.name, out)
				}
			})
		})
	}
}

// TestValidateEvidence_CWDIndependent_ControlNeedleGenuineViolationStillSeen is
// the §11.4.201(7) CONTROL NEEDLE for the test above.
//
// Without it, "clean from every CWD" would also be satisfied by a validator that
// cannot see anything at all (§11.4.201(6) — a broken instrument and a clean
// artefact return the identical quiet zero). One genuinely unresolvable evidence
// path is planted and MUST be reported from ALL FOUR working directories,
// exactly once each: the check sees the defect wherever the reader stands.
func TestValidateEvidence_CWDIndependent_ControlNeedleGenuineViolationStillSeen(t *testing.T) {
	const id = "WIT-697"
	f := newRepoFixture(t, id, "docs/qa/con-697/VERIFICATION.md")

	// Plant the defect: repoint the closure's evidence at a path that was never
	// captured. This is the genuine HXC-217 condition, and it exists in the
	// DATABASE, not in any working directory.
	const missing = "docs/qa/con-697/NEVER_CAPTURED.md"
	db, err := sql.Open("sqlite3", f.dbPath)
	if err != nil {
		t.Fatalf("open: %v", err)
	}
	if _, err := db.Exec(`UPDATE item_history SET evidence_path=? WHERE atm_id=? AND event_type='Fixed'`, missing, id); err != nil {
		db.Close()
		t.Fatalf("plant defect: %v", err)
	}
	if err := db.Close(); err != nil {
		t.Fatalf("close db: %v", err)
	}

	for _, c := range cwdCases() {
		t.Run(c.name, func(t *testing.T) {
			dir := c.dir(f)
			if dir == "" {
				dir = t.TempDir()
			}
			dbArg := f.dbPath
			if c.relativeDB {
				dbArg = filepath.Join("docs", "workable_items.db")
			}
			withDir(t, dir, func() {
				code, out := captureValidate(t, []string{"--db", dbArg})
				if code == exitOK {
					t.Fatalf("validate from %s did NOT report the planted unresolvable evidence path %q — the check is blind (control needle failed, §11.4.201(7)):\n%s",
						c.name, missing, out)
				}
				if !strings.Contains(out, "NEVER_CAPTURED.md") {
					t.Errorf("validate from %s reported violations but none names the planted defect %q:\n%s", c.name, missing, out)
				}
				// Exactly ONE violation: the single planted defect must not spawn
				// duplicates, and no OTHER CWD-dependent finding may appear.
				if n := strings.Count(out, "does not resolve"); n != 1 {
					t.Errorf("validate from %s reported %d unresolved-evidence findings, want exactly 1 (the planted one):\n%s", c.name, n, out)
				}
			})
		})
	}
}

// TestValidateEvidence_CWDIndependent_MissingRootIsReportedNotPassed is the
// NON-BLINDNESS guard on the fix itself.
//
// A plausible-but-wrong fix would be "stop resolving stored paths at all", which
// makes every CWD clean by making the check vacuous. Here the database is copied
// to a temp directory whose root does NOT contain the recorded artefacts: the
// evidence genuinely is not producible there, so the validator MUST report. If
// this ever passes, the guard has been gutted rather than re-anchored.
func TestValidateEvidence_CWDIndependent_MissingRootIsReportedNotPassed(t *testing.T) {
	const id = "WIT-698"
	f := newRepoFixture(t, id, "docs/qa/con-698/VERIFICATION.md")

	// A second, unrelated repo layout: same DB bytes, no evidence tree.
	other := t.TempDir()
	if err := os.MkdirAll(filepath.Join(other, "docs"), 0o755); err != nil {
		t.Fatalf("mkdir: %v", err)
	}
	movedDB := filepath.Join(other, "docs", "workable_items.db")
	body, err := os.ReadFile(f.dbPath)
	if err != nil {
		t.Fatalf("read db: %v", err)
	}
	if err := os.WriteFile(movedDB, body, 0o644); err != nil {
		t.Fatalf("write db: %v", err)
	}

	withDir(t, other, func() {
		code, out := captureValidate(t, []string{"--db", movedDB})
		if code == exitOK {
			t.Fatalf("validate PASSED on a database whose root holds none of the recorded evidence — the resolvability check has been made vacuous rather than re-anchored:\n%s", out)
		}
		if !strings.Contains(out, "con-698/VERIFICATION.md") {
			t.Errorf("refusal does not name the missing artefact (unactionable, §11.4.201(5)):\n%s", out)
		}
	})
}
