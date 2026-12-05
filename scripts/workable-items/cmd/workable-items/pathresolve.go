// pathresolve.go — anchors relative --db / --out-dir / --out-issues /
// --out-fixed paths against the invoking shell's directory, not this
// process's actual working directory (HXC-201).
//
// # THE DEFECT THIS CLOSES
//
// Building and running this tool from a consuming project requires
// `go run -C <path-to-this-directory> ./cmd/workable-items ...` — the -C flag
// is not optional: a plain `go run ./constitution/scripts/workable-items/...`
// from a consumer's repo root fails outright ("main module ... does not
// contain package ...") because this tool is a separate Go module nested
// inside the consumer's tree. Measured directly (HXC-201 investigation): `go
// run -C <dir>` changes the CHILD PROCESS's actual working directory to
// <dir> — a minimal probe (`os.Getwd()` inside the built child) confirms this;
// it is not merely a build-time chdir that gets undone before the binary
// runs.
//
// Every documented invocation of this tool passes RELATIVE --db / --out-dir
// values (e.g. `--db docs/workable_items.db --out-dir docs`), written the way
// a human types a command: relative to the directory they are standing in.
// After `-C` silently relocates the process, those same relative paths
// resolve against THIS TOOL'S OWN source directory instead — an export that
// prints success-looking "wrote docs/Issues.md" lines while writing nothing
// useful to the caller's real docs/ tree, and (because --db also resolves
// there and does not exist yet) silently materialising a fresh, empty-schema,
// zero-row database inside this tool's own tree. That is the exact defect
// HXC-201 reports, reproduced byte-for-byte in this fix's commit evidence.
//
// # THE FIX, AND WHY IT STAYS DECOUPLED
//
// This tool is a project-agnostic constitution-submodule utility (§11.4.28 /
// §11.4.51): it must never hardcode any particular consumer's directory
// layout. The fix below does not — it leans on a plain POSIX shell
// convention instead. The PWD environment variable is set by the invoking
// shell to "the directory the user is standing in" and is inherited
// unchanged by every child process regardless of that child's own
// os.Chdir/os.Getwd calls — a process changing its OWN working directory
// never rewrites its parent-inherited environment. So PWD survives `go run
// -C`'s internal chdir intact and still names the directory the human or
// script actually invoked the command from, for the overwhelming majority of
// real invocations (any interactive shell, any script run via `bash
// script.sh`, any Makefile recipe — all POSIX shells maintain PWD on `cd`).
//
// When PWD is absent, relative, or stale (binary invoked with a stripped
// environment, or through some non-shell exec path), resolution falls back
// to today's behavior unchanged — this is a strict improvement, never a
// regression: it only repairs the specific case `go run -C` breaks, and an
// always-absolute path (the belt-and-suspenders fix landed in the same
// change, across every documented invocation of this tool) is unaffected by
// any of this either way.
package main

import (
	"os"
	"path/filepath"
)

// evidenceRootEnv names the declared override for the directory that DB-STORED
// relative paths are anchored against. Same seam pattern as
// WORKABLE_ITEMS_FORMATS_LIB: a test hook and an escape hatch for a consumer
// whose database lives outside the conventional <repo>/docs/ layout, never a
// project literal compiled into this tool (§11.4.28).
const evidenceRootEnv = "WORKABLE_ITEMS_EVIDENCE_ROOT"

// evidenceRootFor returns the directory that paths STORED IN THE DATABASE
// resolve against — the repository root that owns the database, derived from
// the database's OWN location.
//
// # THE DEFECT THIS CLOSES (CON-696)
//
// Evidence paths are recorded REPO-ROOT-RELATIVE (`docs/qa/<run-id>/…`, the
// shape the schema documents for group_paths and the shape 604 of the 616
// evidence rows in this repo actually carry). They were nonetheless resolved
// through resolveInvocationRelative, i.e. against the INVOKING SHELL's $PWD.
// Resolution was therefore a function of where the operator happened to stand:
//
//	validate from the repo root  → "OK — 616 items"                        (exit 0)
//	validate from /tmp           → "173 violation(s)", every one a
//	                               `docs/qa/…` path re-anchored at /tmp/…  (exit 1)
//
// Identical DB, identical binary, opposite verdicts. That is a §11.4.201(1)
// FALSE-POSITIVE REFUSAL GENERATOR — it blocks work while the condition it
// claims to detect is absent — and it buries any GENUINE finding under 173
// fabricated ones.
//
// # WHY $PWD IS THE WRONG ANCHOR *FOR STORED PATHS*, BUT THE RIGHT ONE FOR FLAGS
//
// The two path classes are not the same fact and must not share an anchor:
//
//   - CLI FLAG values (--db, --out-dir, --out-issues, --out-fixed) are typed by
//     a human at a shell, relative to where they stand. resolveInvocationRelative
//     is EXACTLY right for those and is unchanged.
//   - STORED values (evidence_path, reproduction_evidence,
//     investigation_evidence, group_paths globs) were written once, by whoever
//     recorded them, and are read back later by a process that may be running
//     anywhere. Their only stable referent is the repository that owns the
//     database — the root the recorder was standing in when the tool's own
//     documented invocation anchored them. Resolving them against a LATER
//     reader's $PWD makes the meaning of already-recorded data depend on who is
//     reading it.
//
// # HOW THE ROOT IS DERIVED — decidable, not guessed (§11.4.6)
//
// In precedence order:
//
//  1. WORKABLE_ITEMS_EVIDENCE_ROOT, when set to an existing absolute directory.
//     A DECLARED override: the consumer states its root as data (§11.4.35). Also
//     the test seam, so the evidence fixtures do not have to depend on ambient
//     $PWD either.
//  2. Derived from the database's own path: the database is documented to live
//     at <root>/docs/workable_items.db, so when its parent directory is named
//     `docs` the root is that directory's parent; otherwise the database sits at
//     the root and the root is the database's own directory.
//  3. "" — nothing decidable (an empty or in-memory --db). Callers fall back to
//     resolveInvocationRelative so behaviour is never WORSE than before; see
//     resolveStoredPath.
//
// The database path itself is still passed through resolveInvocationRelative
// first: a relative --db is a FLAG, correctly anchored at the invoking shell.
func evidenceRootFor(dbPath string) string {
	if override := os.Getenv(evidenceRootEnv); override != "" && filepath.IsAbs(override) {
		if fi, err := os.Stat(override); err == nil && fi.IsDir() {
			return filepath.Clean(override)
		}
	}
	if dbPath == "" || dbPath == ":memory:" {
		return ""
	}
	dir := filepath.Dir(resolveInvocationRelative(dbPath))
	if !filepath.IsAbs(dir) {
		// A relative fall-through cannot be a stable referent: deriving a root
		// from it would just re-introduce a cwd-relative anchor.
		return ""
	}
	if filepath.Base(dir) == "docs" {
		return filepath.Dir(dir)
	}
	return dir
}

// resolveStoredPath anchors a path READ FROM THE DATABASE against the
// database's root (evidenceRootFor), never against the process cwd or the
// invoking shell's $PWD.
//
//   - An already-absolute path is returned unchanged (12 of the live evidence
//     rows are absolute; they are self-anchoring and must stay so).
//   - An empty path is returned unchanged.
//   - With a known root, the path is joined onto it.
//   - With NO known root (in-memory or empty --db) it falls back to
//     resolveInvocationRelative — the previous behaviour, unchanged, so this is
//     a strict improvement and never a regression.
func resolveStoredPath(root, path string) string {
	if path == "" || filepath.IsAbs(path) {
		return path
	}
	if root == "" {
		return resolveInvocationRelative(path)
	}
	return filepath.Join(root, path)
}

// resolveInvocationRelative anchors a possibly-relative path against the
// invoking shell's directory ($PWD) instead of the process's actual current
// working directory.
//
//   - An already-absolute path is returned unchanged.
//   - An empty path (flag left at its zero value) is returned unchanged.
//   - Otherwise, when $PWD is set, absolute, and names a directory that
//     actually exists, the path is joined onto it.
//   - Otherwise (PWD unset / relative / stale / non-existent) the path is
//     returned unchanged — today's process-cwd-relative behavior.
func resolveInvocationRelative(path string) string {
	if path == "" || filepath.IsAbs(path) {
		return path
	}
	pwd := os.Getenv("PWD")
	if pwd == "" || !filepath.IsAbs(pwd) {
		return path
	}
	fi, err := os.Stat(pwd)
	if err != nil || !fi.IsDir() {
		return path
	}
	return filepath.Join(pwd, path)
}
