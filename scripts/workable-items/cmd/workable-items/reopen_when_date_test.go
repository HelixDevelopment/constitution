package main

// reopen_when_date_test.go — the §11.4.34 `On:` sub-fact written by `reopen --when`
// must be a calendar date in the YYYY-MM-DD form the reader gate
// (scripts/gates/cm_item_reopened_details.sh, ISO_RE ^\d{4}-\d{2}-\d{2}$) accepts.
//
// Root cause this test pins (measured 2026-12-09 on main 7d2677ed): the flag help
// said "ISO date (YYYY-MM-DD)" but reopenCmd only checked that --when was
// non-empty, so `--when 2026-12-08T05:25:16Z` was stored verbatim into the
// **Reopened-Details:** line of CON-651 and CM-ITEM-REOPENED-DETAILS failed on
// the tracker the engine itself had just written. Writer and reader disagreed;
// the writer is fixed to refuse, never to truncate silently.

import (
	"strings"
	"testing"
)

func TestReopenCmd_WhenMustBeCalendarDate(t *testing.T) {
	cases := []struct {
		name string
		when string
		want int
	}{
		{"rfc3339 timestamp refused", "2026-12-08T05:25:16Z", exitUsage},
		{"date with time suffix refused", "2026-12-08 05:25", exitUsage},
		{"not a calendar date refused", "2026-13-40", exitUsage},
		{"short form refused", "2026-1-8", exitUsage},
		{"trailing junk refused", "2026-12-08x", exitUsage},
		{"leading space refused (stored value == checked value)", " 2026-12-08", exitUsage},
		{"plain date accepted (golden-FALSE)", "2026-12-08", exitOK},
	}
	for i, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			dbPath := newTestDB(t)
			id := []string{"WIT-901", "WIT-902", "WIT-903", "WIT-904", "WIT-905", "WIT-907", "WIT-906"}[i]
			seedFixedItem(t, dbPath, id)
			got := reopenCmd([]string{"--db", dbPath, "--id", id,
				"--why", "test-failed", "--who", "AI",
				"--when", c.when, "--incident", "qa-results/x.log"})
			if got != c.want {
				t.Fatalf("reopen --when %q: exit %d, want %d", c.when, got, c.want)
			}
			db, err := openDB(dbPath)
			if err != nil {
				t.Fatalf("openDB: %v", err)
			}
			defer db.Close()
			it, _ := loadItem(db, id, "Issues")
			if c.want == exitOK {
				if it == nil || !strings.Contains(it.BodyMD, "On: "+c.when+" ") {
					t.Fatalf("accepted reopen did not record On: %s", c.when)
				}
				return
			}
			// A refused reopen must leave the item untouched in Fixed.
			if it != nil {
				t.Fatalf("refused reopen still moved %s to Issues", id)
			}
		})
	}
}
