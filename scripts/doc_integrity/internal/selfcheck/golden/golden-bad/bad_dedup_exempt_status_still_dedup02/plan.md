# Golden-BAD dedup — exempt_statuses ON, but BOTH duplicates are LIVE (MUST FAIL DEDUP-02)

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-08-05 |
| Last modified | 2026-08-05T17:17:13Z |
| Status | active |
Neither row carries an exempt status: this is a genuine, unresolved duplicate
of one feature across two live records. The exemption MUST NOT suppress it.

| № | Ticket | Task | Scope | Status |
|---|--------|------|-------|--------|
| 9.1 | WIT-911 | roster gate blind verdict is unreachable dead code | roster-gate | Queued |
| 9.2 | WIT-912 | roster gate blind verdict is unreachable dead code | roster-gate | In progress |
