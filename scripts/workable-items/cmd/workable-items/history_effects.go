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
	"fmt"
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
	CorrectionPrefix   string             `json:"correction_audit_prefix"`
	UpdatedRows        []historyEffectRow `json:"updated_rows"`
}

func loadHistoryEffects() (*historyEffectTable, error) { return parseHistoryEffects(historyEffectsJSON) }

func parseHistoryEffects(raw []byte) (*historyEffectTable, error) {
	var t historyEffectTable
	if err := json.Unmarshal(raw, &t); err != nil {
		return nil, err
	}
	if !validCorrectionPrefix(t.CorrectionPrefix) {
		return nil, fmt.Errorf("history_effects.json: correction_audit_prefix %q must hold exactly one %%d then one %%s and no other verb", t.CorrectionPrefix)
	}
	prefixRx := correctionPrefixRegex(t.CorrectionPrefix)
	for i := range t.UpdatedRows {
		re, err := regexp.Compile(`(?s)^(?:` + strings.ReplaceAll(t.UpdatedRows[i].Pattern, correctionPrefixToken, prefixRx) + `)$`)
		if err != nil {
			return nil, err
		}
		if t.UpdatedRows[i].Effect == "status-b" && re.NumSubexp() < 2 {
			return nil, fmt.Errorf("history_effects.json: the status-b pattern %q must capture the old and the new status (two groups)", t.UpdatedRows[i].Pattern)
		}
		t.UpdatedRows[i].re = re
	}
	return &t, nil
}

// correctionPrefixToken stands, in an updated_rows pattern, for the regex form of correction_audit_prefix, so the audit
// grammar is written once (review gm_s4 F5-G). The gate expands it the same way (correction_prefix_regex).
const correctionPrefixToken = "{correction_audit_prefix}"

// correctionPrefixRegex: the prefix's text quoted, %d as [0-9]+ and %s as [^ ]+. The prefix is valid (validCorrectionPrefix).
func correctionPrefixRegex(p string) string {
	i, j := strings.Index(p, "%d"), strings.Index(p, "%s")
	return regexp.QuoteMeta(p[:i]) + "[0-9]+" + regexp.QuoteMeta(p[i+2:j]) + "[^ ]+" + regexp.QuoteMeta(p[j+2:])
}

// validCorrectionPrefix: exactly "%d" then "%s", no other verb (a literal percent sign is not allowed in the prefix).
func validCorrectionPrefix(p string) bool {
	i := strings.Index(p, "%d")
	if i < 0 {
		return false
	}
	j := strings.Index(p, "%s")
	if j < i+2 {
		return false
	}
	rest := p[:i] + p[i+2:j] + p[j+2:]
	return !strings.Contains(rest, "%") && strings.Count(p, "%d") == 1 && strings.Count(p, "%s") == 1
}

// correctionAuditReason is the audit-row reason correct-history-evidence writes: the table's prefix formatted with
// the corrected row's id and event, then the old value as a Go %q string. The gate parses the same prefix from the
// same file, so the writer and the reader cannot drift apart.
func correctionAuditReason(historyID int64, event, oldSnippet string) (string, error) {
	t, err := loadHistoryEffects()
	if err != nil {
		return "", err
	}
	return fmt.Sprintf(t.CorrectionPrefix, historyID, event) + fmt.Sprintf("%q", oldSnippet), nil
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
