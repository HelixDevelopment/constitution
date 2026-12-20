package main

import (
	"database/sql"
	"strings"
	"testing"
)

// The table of history_effects.json is the one source the gate reads. These tests tie it to the engine: it must
// carry the engine's own terminal statuses and closure events, and, for every REAL writer that changes an item's
// status, the terminality the table predicts from the rows must equal the terminality the engine really ends with
// (review gm_s2 R1/R2/R3: a gate-side table that disagreed with update and block).
func TestHistoryEffects_TableCarriesEngineSets(t *testing.T) {
	tb, err := loadHistoryEffects()
	if err != nil {
		t.Fatal(err)
	}
	got := map[string]bool{}
	for _, s := range tb.TerminalStatuses {
		got[s] = true
	}
	want := terminalStatuses()
	if len(got) != len(want) {
		t.Fatalf("terminal statuses: table %v, engine %v", got, want)
	}
	for s := range want {
		if !got[s] {
			t.Errorf("engine terminal status %q missing from history_effects.json", s)
		}
	}
	ev := map[string]bool{}
	for _, m := range closeStatusMap {
		ev[m.event] = true
	}
	if len(ev) != len(tb.ClosureEvents) {
		t.Errorf("closure events: table %v, engine %v", tb.ClosureEvents, ev)
	}
	for _, e := range tb.ClosureEvents {
		if !ev[e] {
			t.Errorf("table closure event %q is not an engine closure event", e)
		}
	}
}

func heStatusTerminal(t *testing.T, db *sql.DB, id string) bool {
	t.Helper()
	var st string
	if err := db.QueryRow(`SELECT status FROM items WHERE atm_id=? ORDER BY CASE current_location WHEN 'Fixed' THEN 0 ELSE 1 END LIMIT 1`, id).Scan(&st); err != nil {
		t.Fatalf("status read: %v", err)
	}
	return terminalStatuses()[strings.TrimSpace(st)]
}

func TestHistoryEffects_PredictionEqualsEngineForEveryStatusWriter(t *testing.T) {
	tb, err := loadHistoryEffects()
	if err != nil {
		t.Fatal(err)
	}
	dbPath := newTestDB(t)
	const id = "WIT-901"
	seedFixedItemOfType(t, dbPath, id, "Bug", "fixed")
	db, err := openDB(dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	predicted := heStatusTerminal(t, db, id)
	lastID := int64(0)
	if err := db.QueryRow(`SELECT COALESCE(MAX(id),0) FROM item_history WHERE atm_id=?`, id).Scan(&lastID); err != nil {
		t.Fatal(err)
	}
	// every row up to now is the seed: the closure event
	predicted = true
	steps := []struct {
		name string
		args func() int
	}{
		{"reopen", func() int {
			return reopenCmd([]string{"--db", dbPath, "--id", id, "--why", "test-failed", "--who", "AI", "--when", "2026-07-20", "--incident", "docs/evidence/x.md"})
		}},
		{"update status in Issues", func() int {
			return updateCmd([]string{"--db", dbPath, "--id", id, "--status", "In progress"})
		}},
		{"block", func() int {
			return blockCmd([]string{"--db", dbPath, "--id", id, "--details", "needs a decision", "--why", "y", "--unblock", "[A] a", "--who", "o"})
		}},
		{"update ends block", func() int {
			return updateCmd([]string{"--db", dbPath, "--id", id, "--status", "In progress"})
		}},
		{"update states only", func() int {
			return updateCmd([]string{"--db", dbPath, "--id", id, "--investigation-state", "in-progress", "--states-updated-by", "AI"})
		}},
		{"update status with a state riding along", func() int {
			return updateCmd([]string{"--db", dbPath, "--id", id, "--status", "Ready for testing", "--investigation-state", "root-cause-unconfirmed", "--states-updated-by", "AI"})
		}},
		{"move to Fixed", func() int {
			return moveCmd([]string{"--db", dbPath, "--id", id, "--to", "Fixed", "--status", "Fixed", "--why", "investigation continues"})
		}},
		{"reopen in place (location Fixed)", func() int {
			return reopenCmd([]string{"--db", dbPath, "--id", id, "--location", "Fixed", "--why", "test-failed", "--who", "AI", "--when", "2026-07-22", "--incident", "docs/evidence/z.md"})
		}},
		{"update terminal inside Fixed", func() int {
			return updateCmd([]string{"--db", dbPath, "--id", id, "--location", "Fixed", "--status", "fixed"})
		}},
		{"reopen again", func() int {
			return reopenCmd([]string{"--db", dbPath, "--id", id, "--why", "test-failed", "--who", "AI", "--when", "2026-07-21", "--incident", "docs/evidence/y.md"})
		}},
		{"move to Issues with a free why", func() int {
			return moveCmd([]string{"--db", dbPath, "--id", id, "--to", "Issues", "--status", "In progress", "--why", "reproduction UNSET -> x"})
		}},
	}
	for _, st := range steps {
		if rc := st.args(); rc != exitOK {
			t.Fatalf("%s: exit %d", st.name, rc)
		}
		rows, err := db.Query(`SELECT id, event_type, reason FROM item_history WHERE atm_id=? AND id>? ORDER BY id`, id, lastID)
		if err != nil {
			t.Fatal(err)
		}
		for rows.Next() {
			var rid int64
			var ev string
			var rs sql.NullString
			if err := rows.Scan(&rid, &ev, &rs); err != nil {
				t.Fatal(err)
			}
			var rp *string
			if rs.Valid {
				v := rs.String
				rp = &v
			}
			var ok bool
			predicted, ok = tb.historyTerminalAfter(predicted, ev, rp)
			if !ok {
				t.Errorf("%s: row %d (%s, %q) is not classified by history_effects.json", st.name, rid, ev, rs.String)
			}
			lastID = rid
		}
		rows.Close()
		if real := heStatusTerminal(t, db, id); real != predicted {
			t.Errorf("%s: the table predicts terminal=%v from the rows, the engine ends with terminal=%v", st.name, predicted, real)
		}
	}
}

// block always ends in Operator-blocked, whatever the status was: an Issues-located item that still carries a terminal
// status (only sync md-to-db writes that shape) must be read as non-terminal after the block row (review gm_s2 R2).
func TestHistoryEffects_BlockFromTerminalBase(t *testing.T) {
	tb, err := loadHistoryEffects()
	if err != nil {
		t.Fatal(err)
	}
	dbPath := newTestDB(t)
	const id = "WIT-902"
	seedOpenItem(t, dbPath, id)
	db, err := openDB(dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if _, err := db.Exec(`UPDATE items SET status='Completed (→ Fixed.md)' WHERE atm_id=?`, id); err != nil {
		t.Fatal(err)
	}
	if !heStatusTerminal(t, db, id) {
		t.Fatal("fixture: the item is not terminal")
	}
	if rc := blockCmd([]string{"--db", dbPath, "--id", id, "--details", "needs a decision", "--why", "y", "--unblock", "[A] a", "--who", "o"}); rc != exitOK {
		t.Fatalf("block: exit %d", rc)
	}
	var reason string
	if err := db.QueryRow(`SELECT reason FROM item_history WHERE atm_id=? AND event_type='Updated' ORDER BY id DESC LIMIT 1`, id).Scan(&reason); err != nil {
		t.Fatal(err)
	}
	after, ok := tb.historyTerminalAfter(true, "Updated", &reason)
	if !ok || after != heStatusTerminal(t, db, id) || after {
		t.Errorf("block row %q: table says terminal=%v ok=%v, engine terminal=%v", reason, after, ok, heStatusTerminal(t, db, id))
	}
}

// updateHistoryReason is the row `update` writes: a changed status is always a classifiable status row (R1), an
// unchanged one writes the states reason alone.
func TestUpdateHistoryReason(t *testing.T) {
	for _, c := range []struct{ old, new, states, want string }{
		{"A", "B", "", "status: A -> B"},
		{"A", "B", "reproduction UNSET -> x", "status: A -> B | why: reproduction UNSET -> x"},
		{"A", "A", "", ""},
		{"A", "A", "investigation UNSET -> y", "investigation UNSET -> y"},
	} {
		if got := updateHistoryReason(c.old, c.new, c.states); got != c.want {
			t.Errorf("updateHistoryReason(%q,%q,%q) = %q, want %q", c.old, c.new, c.states, got, c.want)
		}
	}
}
