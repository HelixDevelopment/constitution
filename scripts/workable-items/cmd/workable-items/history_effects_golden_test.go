package main

import (
	"encoding/json"
	"fmt"
	"sort"
	"strings"
	"testing"
)

// Review gm_s4 F5-T. Two defects of the earlier test design are closed here.
//
//  1. A mutation of the SHIPPED table file changes the table the writers read as well (both embed the same
//     history_effects.json), so "the table agrees with the real writers" cannot see it: writer and table move together.
//     The golden rows below are an oracle that does not come from the file: literal (item state, event, reason) ->
//     (state after) rows and literal audit-row texts, taken from rows the real tracked database already holds. The
//     grammar of rows already written cannot change without a migration, so pinning it is correct, not a copy.
//  2. The mutants were text needles in the JSON. A reformatted file broke them for the wrong reason. The property
//     mutants below are derived from the PARSED table (every field, every row, every verb), then re-serialised.

type goldenRow struct {
	before bool
	event  string
	reason string // "" = NULL
	after  bool
	known  bool
}

func goldenRows() []goldenRow {
	t, f := true, false
	rows := []goldenRow{
		{t, "Fixed", "", t, true}, {f, "Fixed", "", t, true}, {t, "Implemented", "", t, true}, {f, "Completed", "", t, true},
		{f, "Obsolete", "", t, true}, {t, "Reopened", "x", f, true}, {f, "Reopened", "", f, true},
		{t, "Opened", "", t, true}, {f, "Opened", "", f, true},
		{t, "Updated", "", t, true}, {f, "Updated", "", f, true}, // an empty reason leaves the status
		{f, "Updated", "status: Queued -> Fixed (→ Fixed.md)", t, true},
		{f, "Updated", "status: Queued -> Implemented (→ Fixed.md)", t, true},
		{f, "Updated", "status: Queued -> Completed (→ Fixed.md)", t, true},
		{f, "Updated", "status: Queued -> Obsolete (→ Fixed.md)", t, true},
		{t, "Updated", "status: Fixed (→ Fixed.md) -> In progress", f, true},
		{t, "Updated", "status: Fixed (→ Fixed.md) -> In progress | why: resume", f, true},
		{f, "Updated", "status: In progress -> Fixed (→ Fixed.md) | why: done", t, true},
		{t, "Updated", "status: Fixed (→ Fixed.md) -> Fixed", f, true}, // only the exact terminal status text is terminal
		{t, "Updated", "status: Fixed (→ Fixed.md) -> Queued", f, true}, {t, "Updated", "status: Fixed (→ Fixed.md) -> Ready for testing", f, true},
		{t, "Updated", "status: Fixed (→ Fixed.md) -> In testing", f, true}, {t, "Updated", "status: Fixed (→ Fixed.md) -> Operator-blocked", f, true},
		{t, "Updated", "status: Fixed (→ Fixed.md) -> Reopened", f, true},
		{t, "Updated", "operator-blocked", f, true}, {f, "Updated", "operator-blocked", f, true},
		{t, "Updated", "operator-block-ended", t, true}, {f, "Updated", "operator-block-ended", f, true},
		// the update command's states-only rows leave the status alone, on a terminal item as on an open one (T11)
		{t, "Updated", "investigation in-progress -> root-cause-found-with-evidence", t, true},
		{f, "Updated", "investigation in-progress -> root-cause-found-with-evidence", f, true},
		{t, "Updated", "reproduction UNREPRODUCED -> reproduced-live", t, true},
		{f, "Updated", "reproduction UNREPRODUCED -> reproduced-live", f, true},
		{t, "Updated", "reproduction UNREPRODUCED -> reproduced-live; investigation not-started -> in-progress", t, true},
		{f, "Updated", "reproduction UNREPRODUCED -> reproduced-live; investigation not-started -> in-progress", f, true},
		{t, "Updated", "states import 2026-01-01: reproduction x", t, true}, {f, "Updated", "states import 2026-01-01: reproduction x", f, true},
		{t, "Updated", `created-at-restored old="2026-01-01" reason=r`, t, true}, {f, "Updated", `created-at-restored old="2026-01-01" reason=r`, f, true},
		{t, "Updated", `evidence-corrected history_id=3 event=Fixed old="docs/qa/x.md"`, t, true},
		{f, "Updated", `evidence-corrected history_id=3 event=Fixed old="docs/qa/x.md"`, f, true},
		{t, "Updated", `evidence-corrected history_id=12 event=Obsolete old="a" reason=because`, t, true},
		// text that matches no row of the grammar is UNDECIDABLE, never guessed
		{t, "Updated", "free text of an older move", false, false}, {f, "Updated", `evidence-corrected history_id=3 event=Fixed previous="x"`, false, false},
		{t, "Updated", `evidence-corrected history_id=x event=Fixed old="x"`, false, false},
		{t, "Updated", `evidence-corrected history_id=3 event=Fixed  old="x"`, false, false},
		{t, "Updated", `evidence-corrected history_id=3 event=Fixed old=`, true, true}, // the prefix alone is a row of the grammar; the old value follows it
	}
	return rows
}

// goldenProblems: what a table gets wrong about the literal rows, and about the audit-row text the engine writes.
func goldenProblems(tb *historyEffectTable) []string {
	var p []string
	for _, g := range goldenRows() {
		var rp *string
		if g.reason != "" {
			r := g.reason
			rp = &r
		}
		after, ok := tb.historyTerminalAfter(g.before, g.event, rp)
		if ok != g.known || (g.known && after != g.after) {
			p = append(p, fmt.Sprintf("row (before=%v, %s, %q): got (%v, known=%v), want (%v, known=%v)", g.before, g.event, g.reason, after, ok, g.after, g.known))
		}
	}
	if got := fmt.Sprintf(tb.CorrectionPrefix, 7, "Fixed") + fmt.Sprintf("%q", "x"); got != `evidence-corrected history_id=7 event=Fixed old="x"` {
		p = append(p, fmt.Sprintf("the audit row the table's prefix gives is %q", got))
	}
	return p
}

func TestHistoryEffects_GoldenRowsAgreeWithShippedTable(t *testing.T) {
	tb, err := loadHistoryEffects()
	if err != nil {
		t.Fatal(err)
	}
	if p := goldenProblems(tb); len(p) != 0 {
		t.Errorf("the shipped table disagrees with the golden rows: %v", p)
	}
}

// the audit text the engine writes, byte for byte (kills a trailing space, a changed quote verb, a different grammar)
func TestHistoryEffects_CorrectionAuditExactText(t *testing.T) {
	for _, c := range []struct {
		id         int64
		ev, old, w string
	}{
		{7, "Fixed", "x", `evidence-corrected history_id=7 event=Fixed old="x"`},
		{12, "Obsolete", `a"b`, `evidence-corrected history_id=12 event=Obsolete old="a\"b"`},
		{1, "Completed", "", `evidence-corrected history_id=1 event=Completed old=""`},
		{3, "Implemented", "日 x", `evidence-corrected history_id=3 event=Implemented old="日 x"`},
	} {
		got, err := correctionAuditReason(c.id, c.ev, c.old)
		if err != nil || got != c.w {
			t.Errorf("correctionAuditReason(%d,%q,%q) = %q, %v; want %q", c.id, c.ev, c.old, got, err, c.w)
		}
	}
}

// the loader refuses every prefix that is not exactly one %d then one %s (kills GMv: validCorrectionPrefix always true)
func TestHistoryEffects_PrefixRefusals(t *testing.T) {
	mk := func(prefix string) []byte {
		var d map[string]any
		if err := json.Unmarshal(historyEffectsJSON, &d); err != nil {
			t.Fatal(err)
		}
		d["correction_audit_prefix"] = prefix
		b, _ := json.Marshal(d)
		return b
	}
	for _, bad := range []string{"", "x", "%d", "%s", "%s%d", "%d%d%s", "%d%s%s", "%d %s %v", "%d %s%%", "100%% %d %s", "%%ds%s", "%d%%s%s", "%d x %s %", "%x%d%s", "%d%s%d"} {
		if _, err := parseHistoryEffects(mk(bad)); err == nil {
			t.Errorf("prefix %q was accepted", bad)
		}
	}
	for _, good := range []string{"%d%s", "a%db%sc", "evidence-corrected history_id=%d event=%s old=", "x.%d(y)%s[z]"} {
		tb, err := parseHistoryEffects(mk(good))
		if err != nil {
			t.Errorf("prefix %q refused: %v", good, err)
			continue
		}
		// a prefix with regex metacharacters is matched literally by the updated_rows token
		r := fmt.Sprintf(good, 5, "Fixed") + `"q"`
		if _, ok := tb.historyTerminalAfter(false, "Updated", &r); !ok {
			t.Errorf("the audit row %q of prefix %q is not classified", r, good)
		}
	}
	// a metacharacter is literal: "x.%d..." must not match "xA5..."
	tb, _ := parseHistoryEffects(mk("x.%d(y)%s[z]"))
	r := "xA5(y)Fixed[z]"
	if _, ok := tb.historyTerminalAfter(false, "Updated", &r); ok {
		t.Errorf("a metacharacter of the prefix matched as a regex operator")
	}
}

// a status-b pattern must capture the old and the new status (kills GMg)
func TestHistoryEffects_StatusBNeedsTwoGroups(t *testing.T) {
	var d map[string]any
	if err := json.Unmarshal(historyEffectsJSON, &d); err != nil {
		t.Fatal(err)
	}
	for _, pat := range []string{"status: (.*)", "status: .* -> .*", ""} {
		rows := d["updated_rows"].([]any)
		first := rows[0].(map[string]any)
		old := first["pattern"]
		first["pattern"] = pat
		b, _ := json.Marshal(d)
		first["pattern"] = old
		if _, err := parseHistoryEffects(b); err == nil {
			t.Errorf("a status-b pattern %q with fewer than two groups was accepted", pat)
		}
	}
}

// Property mutants: every field, row and verb of the PARSED table, re-serialised. Each must change a golden row, a
// trace row of a real writer, or be refused by the loader; the equivalents are listed with their proof.
func TestHistoryEffects_PropertyMutantsAreKilled(t *testing.T) {
	trace := heCollectTrace(t)
	var base map[string]any
	if err := json.Unmarshal(historyEffectsJSON, &base); err != nil {
		t.Fatal(err)
	}
	clone := func() map[string]any {
		b, _ := json.Marshal(base)
		var d map[string]any
		_ = json.Unmarshal(b, &d)
		return d
	}
	type mut struct {
		name string
		fn   func(d map[string]any)
	}
	var muts []mut
	strs := func(d map[string]any, k string) []any { return d[k].([]any) }
	for _, k := range []string{"terminal_statuses", "closure_events", "reopen_events"} {
		k := k
		for i := range strs(base, k) {
			i := i
			muts = append(muts, mut{fmt.Sprintf("%s drops #%d", k, i), func(d map[string]any) {
				l := strs(d, k)
				d[k] = append(append([]any{}, l[:i]...), l[i+1:]...)
			}})
		}
		// the values a list could wrongly gain: every real event_type (the schema CHECK set) for the event lists, every real
		// status for the status list; a value that is not one of them (or is already in the list) cannot occur in a row and
		// is not a mutant (the equivalence is by construction of the closed sets)
		extras := []string{"Opened", "Updated", "Reopened", "Fixed", "Implemented", "Completed", "Obsolete"}
		if k == "terminal_statuses" {
			extras = []string{"Queued", "In progress", "Ready for testing", "In testing", "Operator-blocked", "Reopened"}
		}
		for _, extra := range extras {
			extra := extra
			present := false
			for _, e := range strs(base, k) {
				present = present || strings.HasPrefix(e.(string), extra)
			}
			if present {
				continue
			}
			muts = append(muts, mut{fmt.Sprintf("%s gains %s", k, extra), func(d map[string]any) {
				d[k] = append(append([]any{}, strs(d, k)...), extra)
			}})
		}
	}
	muts = append(muts, mut{"empty reason unknown", func(d map[string]any) { d["empty_updated_reason"] = "unknown" }})
	prefix := base["correction_audit_prefix"].(string)
	for name, np := range map[string]string{
		"prefix old= to prev=": strings.Replace(prefix, "old=", "prev=", 1), "prefix trailing space": prefix + " ", "prefix loses event": strings.Replace(prefix, " event=%s", "", 1),
		"prefix swaps verbs": "evidence-corrected event=%s history_id=%d old=", "prefix loses marker": strings.Replace(prefix, "evidence-corrected ", "", 1),
		"prefix upper case": strings.Replace(prefix, "evidence", "Evidence", 1), "prefix extra verb": prefix + "%v", "prefix leading space": " " + prefix,
		"prefix loses history_id": strings.Replace(prefix, "history_id=", "", 1),
	} {
		name, np := name, np
		muts = append(muts, mut{name, func(d map[string]any) { d["correction_audit_prefix"] = np }})
	}
	rows := base["updated_rows"].([]any)
	for i := range rows {
		i := i
		w := rows[i].(map[string]any)["writer"].(string)
		eff := rows[i].(map[string]any)["effect"].(string)
		pat := rows[i].(map[string]any)["pattern"].(string)
		muts = append(muts, mut{fmt.Sprintf("row %d (%s) removed", i, w), func(d map[string]any) {
			l := d["updated_rows"].([]any)
			d["updated_rows"] = append(append([]any{}, l[:i]...), l[i+1:]...)
		}})
		for _, e := range []string{"none", "set-nonterminal", "status-b"} {
			if e == eff {
				continue
			}
			e := e
			muts = append(muts, mut{fmt.Sprintf("row %d (%s) effect %s -> %s", i, w, eff, e), func(d map[string]any) {
				d["updated_rows"].([]any)[i].(map[string]any)["effect"] = e
			}})
		}
		for pn, np := range map[string]string{"never matches": "NOMATCH-" + pat, "matches all": ".*", "loses its tail": strings.TrimSuffix(strings.TrimSuffix(pat, ".*"), "(?: \\| why: .*)?"), "case folded": strings.ToUpper(pat)} {
			pn, np := pn, np
			if np == pat {
				continue
			}
			muts = append(muts, mut{fmt.Sprintf("row %d (%s) pattern %s", i, w, pn), func(d map[string]any) {
				d["updated_rows"].([]any)[i].(map[string]any)["pattern"] = np
			}})
		}
		if i+1 < len(rows) {
			muts = append(muts, mut{fmt.Sprintf("rows %d and %d swapped", i, i+1), func(d map[string]any) {
				l := d["updated_rows"].([]any)
				l[i], l[i+1] = l[i+1], l[i]
			}})
		}
	}
	// EQUIVALENT mutants, each with its proof; anything else that survives is a failure.
	equiv := map[string]string{}
	for i := 0; i+1 < len(rows); i++ {
		// the patterns are anchored at their first literal word and those words differ, so no reason matches two rows:
		// the order of the rows does not decide any reason (proved by the property check below, which tests disjointness)
		equiv[fmt.Sprintf("rows %d and %d swapped", i, i+1)] = "disjoint patterns: order is irrelevant"
	}
	for _, ev := range []string{"Fixed", "Implemented", "Completed", "Obsolete"} {
		// historyTerminalAfter (and the gate's closable_at) test the closure list FIRST, so an event in both lists is a
		// closure event: adding a closure event to reopen_events changes no classification.
		equiv["reopen_events gains "+ev] = "closure is tested before reopen"
	}
	if len(muts) < 60 {
		t.Fatalf("only %d property mutants", len(muts))
	}
	// the disjointness the swap-equivalence relies on: no golden reason matches two rows of the shipped table
	tb0, err := loadHistoryEffects()
	if err != nil {
		t.Fatal(err)
	}
	for _, g := range goldenRows() {
		n := 0
		for _, r := range tb0.UpdatedRows {
			if g.event == "Updated" && g.reason != "" && r.re.MatchString(g.reason) {
				n++
			}
		}
		if n > 1 {
			t.Errorf("the reason %q matches %d rows: the swap equivalence is wrong", g.reason, n)
		}
	}
	var survivors []string
	for _, m := range muts {
		d := clone()
		m.fn(d)
		b, _ := json.Marshal(d)
		if string(b) == func() string { x, _ := json.Marshal(base); return string(x) }() {
			t.Errorf("%s: the mutant does not change the table", m.name)
			continue
		}
		tbm, err := parseHistoryEffects(b)
		if err != nil {
			continue // refused by the loader: killed
		}
		if len(goldenProblems(tbm)) != 0 || len(tableProblems(tbm, trace)) != 0 {
			continue
		}
		if _, ok := equiv[m.name]; ok {
			continue
		}
		survivors = append(survivors, m.name)
	}
	sort.Strings(survivors)
	if len(survivors) != 0 {
		t.Errorf("%d of %d property mutants SURVIVED: %v", len(survivors), len(muts), survivors)
	}
}
