// history_effects.go — what an item_history row says about the item's status.
//
// history_effects.json is the SINGLE source of truth for that question. The
// engine's writers produce the rows; scripts/gates/cm_item_history_append_only.sh
// reads the same file to judge, from the rows alone, whether the item was terminal
// at a given point. history_effects_test.go drives every real writer and checks
// that the table predicts the terminality the engine really ends with, so the gate
// cannot hold a parallel theory that disagrees with the engine.
package main

import (
	_ "embed"
	"encoding/json"
	"regexp"
	"strings"
)

//go:embed history_effects.json
var historyEffectsJSON []byte

type historyEffectRow struct {
	Writer  string `json:"writer"`
	Effect  string `json:"effect"`
	Pattern string `json:"pattern"`
	re      *regexp.Regexp
}

type historyEffectTable struct {
	TerminalStatuses   []string           `json:"terminal_statuses"`
	ClosureEvents      []string           `json:"closure_events"`
	ReopenEvents       []string           `json:"reopen_events"`
	EmptyUpdatedReason string             `json:"empty_updated_reason"`
	UpdatedRows        []historyEffectRow `json:"updated_rows"`
}

func loadHistoryEffects() (*historyEffectTable, error) {
	var t historyEffectTable
	if err := json.Unmarshal(historyEffectsJSON, &t); err != nil {
		return nil, err
	}
	for i := range t.UpdatedRows {
		re, err := regexp.Compile(`(?s)^(?:` + t.UpdatedRows[i].Pattern + `)$`)
		if err != nil {
			return nil, err
		}
		t.UpdatedRows[i].re = re
	}
	return &t, nil
}

// historyTerminalAfter applies one row to a terminality: it returns the terminality after the row and whether the
// row could be classified. A closure event is terminal, a reopen event is not, an Updated row follows the table.
func (t *historyEffectTable) historyTerminalAfter(terminal bool, event string, reason *string) (bool, bool) {
	for _, e := range t.ClosureEvents {
		if e == event {
			return true, true
		}
	}
	for _, e := range t.ReopenEvents {
		if e == event {
			return false, true
		}
	}
	if event != "Updated" {
		return terminal, true
	}
	if reason == nil || *reason == "" {
		return terminal, t.EmptyUpdatedReason == "none"
	}
	for _, r := range t.UpdatedRows {
		m := r.re.FindStringSubmatch(*reason)
		if m == nil {
			continue
		}
		switch r.Effect {
		case "none":
			return terminal, true
		case "set-nonterminal":
			return false, true
		case "status-b":
			b := strings.TrimSpace(m[2])
			for _, s := range t.TerminalStatuses {
				if s == b {
					return true, true
				}
			}
			return false, true
		}
	}
	return terminal, false
}
