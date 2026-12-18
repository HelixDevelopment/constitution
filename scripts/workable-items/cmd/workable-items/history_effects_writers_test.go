package main

import (
	"database/sql"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// Review gm_s3 F5: the audit-row grammar of correct-history-evidence lived twice (engine and gate), and three
// writers (correct-history-evidence, restore-created-at, states import) were not driven against the shared table.
// This file drives all three through the real commands and records, for every row any writer wrote, the item's
// terminality before and after; tableProblems then checks a table against that trace. The real table has no problem;
// a mutant of EVERY field of the table has at least one (TestHistoryEffects_TableMutantsAreKilled).

type heTraceCall struct {
	name          string
	rows          [][2]string // event_type, reason ("" when NULL)
	before, after bool
	corrID        int64 // > 0: the call was a correct-history-evidence correction of row corrID
	corrEvent     string
}

func heCall(t *testing.T, db *sql.DB, id, name string, fn func() int) heTraceCall {
	t.Helper()
	var last int64
	if err := db.QueryRow(`SELECT COALESCE(MAX(id),0) FROM item_history`).Scan(&last); err != nil {
		t.Fatal(err)
	}
	c := heTraceCall{name: name, before: heStatusTerminal(t, db, id)}
	if rc := fn(); rc != exitOK {
		t.Fatalf("%s: exit %d", name, rc)
	}
	rows, err := db.Query(`SELECT event_type, COALESCE(reason,'') FROM item_history WHERE atm_id=? AND id>? ORDER BY id`, id, last)
	if err != nil {
		t.Fatal(err)
	}
	for rows.Next() {
		var ev, rs string
		if err := rows.Scan(&ev, &rs); err != nil {
			t.Fatal(err)
		}
		c.rows = append(c.rows, [2]string{ev, rs})
	}
	rows.Close()
	c.after = heStatusTerminal(t, db, id)
	return c
}

func heCollectTrace(t *testing.T) []heTraceCall {
	t.Helper()
	var trace []heTraceCall

	// 1. the status writers (reopen, update, block, move) on one item
	dbPath := newTestDB(t)
	const id = "WIT-911"
	seedFixedItemOfType(t, dbPath, id, "Bug", "fixed")
	db, err := openDB(dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	steps := []struct {
		name string
		fn   func() int
	}{
		{"reopen", func() int {
			return reopenCmd([]string{"--db", dbPath, "--id", id, "--why", "test-failed", "--who", "AI", "--when", "2026-07-20", "--incident", "docs/evidence/x.md"})
		}},
		{"update status", func() int { return updateCmd([]string{"--db", dbPath, "--id", id, "--status", "In progress"}) }},
		{"block", func() int {
			return blockCmd([]string{"--db", dbPath, "--id", id, "--details", "needs a decision", "--why", "y", "--unblock", "[A] a", "--who", "o"})
		}},
		{"update ends block", func() int { return updateCmd([]string{"--db", dbPath, "--id", id, "--status", "In progress"}) }},
		{"update states only", func() int {
			return updateCmd([]string{"--db", dbPath, "--id", id, "--investigation-state", "in-progress", "--states-updated-by", "AI"})
		}},
		{"move to Fixed", func() int {
			return moveCmd([]string{"--db", dbPath, "--id", id, "--to", "Fixed", "--status", "Fixed", "--why", "investigation continues"})
		}},
		{"move to Issues", func() int {
			return moveCmd([]string{"--db", dbPath, "--id", id, "--to", "Issues", "--status", "In progress", "--why", "resume"})
		}},
	}
	for _, st := range steps {
		trace = append(trace, heCall(t, db, id, st.name, st.fn))
	}

	// 1b. the closure writers (each writes its own closure event) and the corners the table must also get right
	for _, cl := range []struct{ typ, status string }{{"Bug", "fixed"}, {"Feature", "implemented"}, {"Task", "completed"}, {"Bug", "obsolete"}} {
		cid := fmt.Sprintf("WIT-9%02d", len(trace))
		db2 := newTestDB(t)
		if rc := addCmd([]string{"--db", db2, "--id", cid, "--title", "closure writer " + cl.status, "--description",
			"a sufficiently long description that clears the section 11.4.91 floor for the closure writers", cl.typ, "High"}); rc != exitOK {
			t.Fatalf("add %s: %d", cid, rc)
		}
		d2, err := openDB(db2)
		if err != nil {
			t.Fatal(err)
		}
		defer d2.Close()
		evp := materialiseEvidence(t, newEvidenceRoot(t), "docs/qa/"+cid+"/e.md")
		extra := []string{}
		trace = append(trace, heCall(t, d2, cid, "close --status "+cl.status, func() int {
			return closeCmd(append(append([]string{"--db", db2, "--status", cl.status, "--evidence", evp}, extra...), cid))
		}))
	}
	// an update that changes nothing writes a row with an empty reason; update of the states alone, one at a time and together
	db3 := newTestDB(t)
	const id3 = "WIT-951"
	seedOpenItem(t, db3, id3)
	d3, err := openDB(db3)
	if err != nil {
		t.Fatal(err)
	}
	defer d3.Close()
	trace = append(trace,
		heCall(t, d3, id3, "update with nothing changed", func() int { return updateCmd([]string{"--db", db3, "--id", id3, "--status", "Queued"}) }),
		heCall(t, d3, id3, "update reproduction state alone", func() int {
			return updateCmd([]string{"--db", db3, "--id", id3, "--reproduction-state", "UNREPRODUCED", "--reproduction-red-cmd", "bash x.sh", "--states-updated-by", "AI"})
		}),
		heCall(t, d3, id3, "update both states", func() int {
			return updateCmd([]string{"--db", db3, "--id", id3, "--reproduction-state", "blocked-no-device-with-recorded-blocker", "--reproduction-blocker", "needs D2", "--investigation-state", "root-cause-unconfirmed", "--states-updated-by", "AI"})
		}),
	)
	// a status row that names each terminal status (move to Fixed): the table's terminal set must hold every one
	for i, st := range []string{"Fixed (→ Fixed.md)", "Implemented (→ Fixed.md)", "Completed (→ Fixed.md)", "Obsolete (→ Fixed.md)"} {
		dbT := newTestDB(t)
		idT := fmt.Sprintf("WIT-96%d", i)
		seedOpenItem(t, dbT, idT)
		dT, err := openDB(dbT)
		if err != nil {
			t.Fatal(err)
		}
		defer dT.Close()
		trace = append(trace, heCall(t, dT, idT, "move to Fixed as "+st, func() int {
			return moveCmd([]string{"--db", dbT, "--id", idT, "--to", "Fixed", "--status", st, "--why", "reconcile"})
		}))
	}
	// block on an item that still carries a terminal status (only sync md-to-db writes that shape), then end the block with a terminal status
	db4 := newTestDB(t)
	const id4 = "WIT-952"
	seedOpenItem(t, db4, id4)
	d4, err := openDB(db4)
	if err != nil {
		t.Fatal(err)
	}
	defer d4.Close()
	if _, err := d4.Exec(`UPDATE items SET status='Completed (→ Fixed.md)' WHERE atm_id=?`, id4); err != nil {
		t.Fatal(err)
	}
	trace = append(trace, heCall(t, d4, id4, "block from a terminal base", func() int {
		return blockCmd([]string{"--db", db4, "--id", id4, "--details", "needs a decision", "--why", "y", "--unblock", "[A] a", "--who", "o"})
	}))
	trace = append(trace, heCall(t, d4, id4, "end block into a terminal status", func() int {
		return moveCmd([]string{"--db", db4, "--id", id4, "--to", "Fixed", "--status", "Completed (→ Fixed.md)", "--why", "done after the block"})
	}))

	// 2. correct-history-evidence, on a terminal item whose closure row cites a narrative
	cdb, cid, hid, _ := seedClosedItem(t)
	forceEvidenceNarrative(t, cdb, cid, hid, "narrative evidence of the defect shape")
	newEv := filepath.Join(t.TempDir(), "CORRECTED.md")
	if err := os.WriteFile(newEv, []byte("real evidence\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	cd, err := openDB(cdb)
	if err != nil {
		t.Fatal(err)
	}
	defer cd.Close()
	var ev string
	if err := cd.QueryRow(`SELECT event_type FROM item_history WHERE id=?`, hid).Scan(&ev); err != nil {
		t.Fatal(err)
	}
	c := heCall(t, cd, cid, "correct-history-evidence", func() int {
		return correctHistoryEvidenceCmd([]string{"--db", cdb, "--atm-id", cid, "--history-id", itoaInt64(hid), "--evidence-path", newEv, "--reason", "r"})
	})
	c.corrID, c.corrEvent = hid, ev
	trace = append(trace, c)

	// 3. restore-created-at
	f := rcaFixture(t)
	rcaExec(t, f.db, `UPDATE items SET status='Completed (→ Fixed.md)' WHERE atm_id='WIT-010'`)
	rdb, err := openDB(f.db)
	if err != nil {
		t.Fatal(err)
	}
	defer rdb.Close()
	trace = append(trace, heCall(t, rdb, "WIT-010", "restore-created-at", func() int {
		rc, _ := captureStdoutRun(t, func() int { return restoreCreatedAtCmd(f.args()) })
		return rc
	}))

	// 4. states import
	sdb := newTestDB(t)
	root := newEvidenceRoot(t)
	_ = root
	if rc := addBug(t, sdb, "WIT-941"); rc != exitOK {
		t.Fatalf("add: %d", rc)
	}
	tsv := writeTSV(t, tsvRow(map[string]string{"atm_id": "WIT-941", "location": "Issues", "reproduction_state": "UNREPRODUCED",
		"reproduction_red_cmd": "bash red.sh", "investigation_state": "in-progress"}))
	sd, err := openDB(sdb)
	if err != nil {
		t.Fatal(err)
	}
	defer sd.Close()
	trace = append(trace, heCall(t, sd, "WIT-941", "states import", func() int {
		rc, _ := captureStdoutRun(t, func() int {
			return statesCmd([]string{"import", "--db", sdb, "--tsv", tsv, "--by", "importer", "--at", statesAt})
		})
		return rc
	}))
	return trace
}

// tableProblems: what a table gets wrong about the trace (empty = consistent with every real writer).
func tableProblems(tb *historyEffectTable, trace []heTraceCall) []string {
	var p []string
	for _, c := range trace {
		if len(c.rows) == 0 {
			p = append(p, c.name+": the writer wrote no row")
			continue
		}
		cur := c.before
		for _, r := range c.rows {
			reason := r[1]
			var rp *string
			if reason != "" {
				rp = &reason
			}
			next, ok := tb.historyTerminalAfter(cur, r[0], rp)
			if !ok {
				p = append(p, fmt.Sprintf("%s: row (%s, %q) is not classified", c.name, r[0], reason))
				continue
			}
			cur = next
		}
		if cur != c.after {
			p = append(p, fmt.Sprintf("%s: the table predicts terminal=%v, the engine ends with %v", c.name, cur, c.after))
		}
		if c.corrID > 0 {
			want := fmt.Sprintf(tb.CorrectionPrefix, c.corrID, c.corrEvent) + `"`
			if !strings.HasPrefix(c.rows[len(c.rows)-1][1], want) {
				p = append(p, fmt.Sprintf("%s: the audit row %q does not start with the table's prefix %q", c.name, c.rows[len(c.rows)-1][1], want))
			}
		}
	}
	return p
}

func TestHistoryEffects_EveryWriterAgreesWithTable(t *testing.T) {
	tb, err := loadHistoryEffects()
	if err != nil {
		t.Fatal(err)
	}
	trace := heCollectTrace(t)
	if len(trace) < 10 {
		t.Fatalf("trace has only %d calls", len(trace))
	}
	for _, name := range []string{"correct-history-evidence", "restore-created-at", "states import"} {
		found := false
		for _, c := range trace {
			found = found || c.name == name
		}
		if !found {
			t.Errorf("the writer %q is not driven", name)
		}
	}
	if p := tableProblems(tb, trace); len(p) != 0 {
		t.Errorf("the shipped table disagrees with the real writers: %v", p)
	}
}

// mutants of EVERY field of the table. Each takes the shipped JSON text and returns a changed copy.
func TestHistoryEffects_TableMutantsAreKilled(t *testing.T) {
	trace := heCollectTrace(t)
	base := string(historyEffectsJSON)
	rep := func(old, new string) func(string) string {
		return func(s string) string {
			if strings.Count(s, old) < 1 {
				t.Fatalf("mutant needle %q is not in the table", old)
			}
			return strings.Replace(s, old, new, 1)
		}
	}
	mutants := map[string]func(string) string{
		"terminal drops Fixed":                rep(`"Fixed (\u2192 Fixed.md)",`, ``),
		"terminal drops Obsolete":             rep(`,
    "Obsolete (\u2192 Fixed.md)"`, ``),
		"terminal gains In progress":          rep(`"Completed (\u2192 Fixed.md)",`, `"Completed (\u2192 Fixed.md)", "In progress",`),
		"closure drops Fixed":                 rep(`"closure_events": ["Fixed", `, `"closure_events": [`),
		"closure drops Completed":             rep(`"Completed", "Obsolete"]`, `"Obsolete"]`),
		"closure gains Updated":               rep(`"closure_events": [`, `"closure_events": ["Updated", `),
		"reopen events empty":                 rep(`"reopen_events": ["Reopened"]`, `"reopen_events": []`),
		"reopen gains Updated":                rep(`"reopen_events": ["Reopened"]`, `"reopen_events": ["Reopened", "Updated"]`),
		"empty updated reason not none":       rep(`"empty_updated_reason": "none"`, `"empty_updated_reason": "unknown"`),
		"correction prefix old= to prev=":     rep(`event=%s old="`, `event=%s prev="`),
		"correction prefix swaps verbs":       rep(`history_id=%d event=%s`, `event=%s history_id=%d`),
		"correction prefix loses event":       rep(`history_id=%d event=%s old=`, `history_id=%d old=`),
		"correction prefix extra verb":        rep(`event=%s old="`, `event=%s %v old="`),
		"status row pattern broken":           rep(`"status: ([^>]*) -> (.*?)`, `"stat: ([^>]*) -> (.*?)`),
		"status row effect none":              rep(`"effect": "status-b"`, `"effect": "none"`),
		"block effect none":                   rep(`"effect": "set-nonterminal"`, `"effect": "none"`),
		"block pattern broken":                rep(`"pattern": "operator-blocked"}`, `"pattern": "operator-blockedX"}`),
		// EQUIVALENT, not a survivor to hide: operator-block-ended is only written while the item is Operator-blocked
		// (non-terminal), so `none` and `set-nonterminal` end in the same state for every writer that can write it
		// (the other half is the gate-side closable_at table test, which does take the table's effect field).
		// "block-ended effect set-nonterminal":  rep(`"writer": "endBlockInTx", "effect": "none"`, `"writer": "endBlockInTx", "effect": "set-nonterminal"`),
		"block-ended pattern broken":          rep(`"pattern": "operator-block-ended"}`, `"pattern": "operator-block-endedX"}`),
		"states-only pattern broken":          rep(`(?:reproduction [A-Za-z_-]+ -> `, `(?:reprod [A-Za-z_-]+ -> `),
		"states import pattern broken":        rep(`"states import [^:]*: .*"`, `"states-import [^:]*: .*"`),
		"restore pattern broken":              rep(`created-at-restored old=.*reason=.*`, `created-at-restored prev=.*reason=.*`),
		"restore effect set-nonterminal":      rep(`"writer": "restore-created-at", "effect": "none"`, `"writer": "restore-created-at", "effect": "set-nonterminal"`),
		"correction pattern broken":           rep(`evidence-corrected history_id=[0-9]+ event=[^ ]+ old=.*`, `evidence-corrected history_id=[0-9]+ event=[^ ]+ prev=.*`),
		"correction effect set-nonterminal":   rep(`"writer": "correct-history-evidence", "effect": "none"`, `"writer": "correct-history-evidence", "effect": "set-nonterminal"`),
		"a row removed (states import)":       rep(`    {"writer": "states import", "effect": "none",
     "pattern": "states import [^:]*: .*"},
`, ``),
		"a row removed (correction)":          rep(`,
    {"writer": "correct-history-evidence", "effect": "none",
     "pattern": "evidence-corrected history_id=[0-9]+ event=[^ ]+ old=.*"}`, ``),
	}
	if len(mutants) < 20 {
		t.Fatalf("only %d mutants", len(mutants))
	}
	// control: the unmutated text through the same parser has no problem
	tb0, err := parseHistoryEffects([]byte(base))
	if err != nil || len(tableProblems(tb0, trace)) != 0 {
		t.Fatalf("control: the shipped table is not clean: %v %v", err, tableProblems(tb0, trace))
	}
	for name, mut := range mutants {
		m := mut(base)
		if m == base {
			t.Errorf("%s: the mutant does not change the table", name)
			continue
		}
		tbm, err := parseHistoryEffects([]byte(m))
		if err != nil {
			continue // a table the loader refuses is killed
		}
		if len(tableProblems(tbm, trace)) == 0 {
			t.Errorf("mutant %q SURVIVED: the table still agrees with every real writer", name)
		}
	}
}
