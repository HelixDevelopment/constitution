package main

import (
	"testing"
)

// Review gm_s5 class: "each verdict path is pinned by an instance fixture, not by the class of every verdict-bearing branch".
// PFX-EMPTY (mutants R2 `[0-9]+`->`[0-9]*`, R7 `[^ ]+`->`[^ ]*` survived) and R11 (`i < 0`->`i < -1` survived: a prefix such as
// "x%s" would slice p[:-1] and panic). Here every quantifier / boundary of the prefix grammar has a row at its edge:
// an EMPTY id, an EMPTY event, a NON-DIGIT id, a multi-digit id, a SPACE in the event, and every shape of a refused prefix.

// the real table's audit row grammar, row by row (decided = the row is classified; the effect of a correction row is "none")
func TestHistoryEffects_AuditRowGrammarEdges(t *testing.T) {
	tb, err := loadHistoryEffects()
	if err != nil {
		t.Fatal(err)
	}
	for _, c := range []struct {
		reason  string
		decided bool
	}{
		{`evidence-corrected history_id=2 event=Fixed old="a"`, true},
		{`evidence-corrected history_id=12 event=Fixed old="a"`, true}, // two digits: kills [0-9]+ -> [0-9]
		{`evidence-corrected history_id=0 event=X old=""`, true},
		{`evidence-corrected history_id= event=Fixed old="zz"`, false}, // EMPTY id: kills R2 ([0-9]+ -> [0-9]*)
		{`evidence-corrected history_id=2 event= old="zz"`, false},     // EMPTY event: kills R7 ([^ ]+ -> [^ ]*)
		{`evidence-corrected history_id=x event=Fixed old="a"`, false},
		{`evidence-corrected history_id=2x event=Fixed old="a"`, false},
		{`evidence-corrected history_id=-2 event=Fixed old="a"`, false},
		{`evidence-corrected history_id=2 event=a b old="a"`, false},
		{`evidence-corrected history_id=2  event=Fixed old="a"`, false},
		{`evidence-corrected history_id=2 event=Fixed old=`, true}, // the %q tail may be empty text: the pattern ends in .*
		{`evidence-corrected history_id=2 event=Fixed`, false},     // the literal tail " old=" is required
		{`Evidence-corrected history_id=2 event=Fixed old="a"`, false},
		{` evidence-corrected history_id=2 event=Fixed old="a"`, false},
	} {
		r := c.reason
		_, ok := tb.historyTerminalAfter(false, "Updated", &r)
		if ok != c.decided {
			t.Errorf("audit row %q: classified=%v, want %v", c.reason, ok, c.decided)
		}
	}
}

// the regex text itself: its two classes are literally [0-9]+ and [^ ]+ (R2/R7 change the text, so compare against it)
func TestHistoryEffects_PrefixRegexText(t *testing.T) {
	for _, c := range []struct{ p, want string }{
		{"evidence-corrected history_id=%d event=%s old=", `evidence-corrected history_id=[0-9]+ event=[^ ]+ old=`},
		{"%d%s", `[0-9]+[^ ]+`},
		{"x.%d(y)%s[z]", `x\.[0-9]+\(y\)[^ ]+\[z\]`},
	} {
		if got := correctionPrefixRegex(c.p); got != c.want {
			t.Errorf("correctionPrefixRegex(%q) = %q; want %q", c.p, got, c.want)
		}
	}
}

// every shape of a refused prefix, none of which may panic (R11): the Go list is the Python list (cm_item_history_append_only.sh,
// correction_prefix_regex), kept identical by tests/gates/test_item_history_prefix_parity.sh
var refusedPrefixes = []string{
	"", "x", "%d", "%s", "%s%d", "%d%d%s", "%d%s%s", "%d %s %v", "%d %s%%", "100%% %d %s", "%%ds%s", "%d%%s%s",
	"%d x %s %", "%x%d%s", "%d%s%d", "x%s", "%dx%s%", "a%d%%s%s", "a%dx", "%%d%s", "%d%%%s", "%s%%d", "xx%sxx", "%d%", "%%%d%s",
	"%d%s%", "%z%d%s", "%5d%s", "%-d%s", "%d%5s", "%dx%y%s",
}

func TestHistoryEffects_ValidCorrectionPrefixRefusals(t *testing.T) {
	for _, p := range refusedPrefixes {
		func() {
			defer func() {
				if r := recover(); r != nil {
					t.Errorf("validCorrectionPrefix(%q) panicked: %v", p, r)
				}
			}()
			if validCorrectionPrefix(p) {
				t.Errorf("validCorrectionPrefix(%q) accepted a refused prefix", p)
			}
		}()
	}
	for _, p := range []string{"%d%s", "a%db%sc", "evidence-corrected history_id=%d event=%s old=", "x.%d(y)%s[z]", "%dx%s", "x%dy%sz"} {
		if !validCorrectionPrefix(p) {
			t.Errorf("validCorrectionPrefix(%q) refused a valid prefix", p)
		}
	}
}
