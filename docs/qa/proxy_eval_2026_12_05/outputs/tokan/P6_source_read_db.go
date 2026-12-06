//go:build ignore

// db.go — SQLite access layer for the workable-items single-source-of-truth.
//
// §11.4.93 / §11.4.95: the DB at docs/workable_items.db is the authoritative
// registry. This file owns schema application + item/segment persistence +
// read-back. CGO go-sqlite3 driver.
package main

import (
	"database/sql"
	_ "embed"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"time"

	_ "github.com/mattn/go-sqlite3"
)

// schemaSQL is the authoritative DDL, embedded so the binary is self-contained
// (no runtime dependency on the schema.sql file location).
//
//go:embed schema_embed.sql
var schemaSQL string

// openDB opens (creating if absent) the SQLite DB at path and applies the
// schema. The schema is idempotent (CREATE TABLE IF NOT EXISTS), so re-opening
// an existing DB is safe.
//
// HXC-201: a relative path is first anchored against the invoking shell's
// directory (see pathresolve.go) rather than trusted as relative to this
// process's actual cwd — every `--db` flag across every subcommand shares
// this single chokepoint, so the `go run -C` footgun documented in
// pathresolve.go is closed once, here, for the whole tool.
func openDB(path string) (*sql.DB, error) {
	path = resolveInvocationRelative(path)
	if dir := filepath.Dir(path); dir != "" && dir != "." {
		if err := os.MkdirAll(dir, 0o755); err != nil {
... [cdm: 1250 lines elided] ...
		var kind, atmID, rep, raw string
		if err := rows.Scan(&seq, &kind, &atmID, &rep, &raw); err != nil {
			return "", err
		}
		switch kind {
		case "raw":
			appendSegment(raw)
		case "item":
			if rep == "" {
				rep = "section"
			}
			body, ok := bodyByKey[atmID+"\x00"+rep]
			if !ok {
				return "", fmt.Errorf("segment references unknown item %q [%s]", atmID, rep)
			}
			appendSegment(body)
		}
	}
	return string(sb), rows.Err()
}