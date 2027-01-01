# REQ-RESCAN — LLM Catalog: existence re-check and move detection on every scan

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Recorded 2026-12-31 20:21 CET. Class: BACKGROUND :: CRITICAL. Documentation only; nothing here is implemented or verified.

## 1. Verbatim operator requirement (typos kept)

"For LLM Catalog the following use cases MUST BE fully tested, validated and verified fully working fully detwrministically against rock solid MACHINE PRODUCED rock solid evidence and covered with all 10+ supported test types ---> On every scan executed all exisiting items from the catalog MUST BE checled if they still exist and be properly marked if they dont! And, duribg the rescan we MUST BE able to detect when items from the catalog move between the shared smb locations or inside smb shares itself so links are always up to date!!!!"

## 2. Derived requirements (each testable)

Ids are placeholders (CON ids are never minted here): CON-PENDING-LC-RESCAN-1 .. -N.

- CON-PENDING-LC-RESCAN-1 (existence re-check): every scan checks EVERY existing catalog item, not only new or changed paths. Test: after a scan, each item has a `last_checked_at` equal to or later than the scan start.
- CON-PENDING-LC-RESCAN-2 (closed state set): each item has exactly one state from {present, missing, moved, inconclusive}, with `state_since` timestamp, `last_seen_at`, `last_checked_at`, the scan id and an evidence record (check method, host, share, path, result code). Any other value is a defect.
- CON-PENDING-LC-RESCAN-3 (mark, never delete): a missing item is marked `missing`; its row, metadata and history are kept. No scan path may delete a catalog row. Test: row count after a scan is >= row count before.
- CON-PENDING-LC-RESCAN-4 (reappearance): a `missing` item whose file returns at the same or a matched location returns to `present` with a history event.
- CON-PENDING-LC-RESCAN-5 (unreachable is not missing): if the host or share is unreachable, unauthenticated, times out or lists partially, the affected items become `inconclusive` (or keep their prior state with a `check_failed` evidence record), never `missing`. Reachability is proven per share before any item on it is judged (a control: a known-present sentinel file on that share must be read first; if it cannot be read, the share is blind and all its items are inconclusive).
- CON-PENDING-LC-RESCAN-6 (move detection): during a rescan, an item whose old location is gone and whose identity matches a file at a new location, on another host, another share, or another folder in the same share, is marked `moved` and its location and links are updated, with old and new location in history.
- CON-PENDING-LC-RESCAN-7 (link currency): after a scan, every link that points at an item resolves to the item's current location; a link to a `missing` item is flagged, not silently left dangling. Test: resolve every link and compare.
- CON-PENDING-LC-RESCAN-8 (rollback): link updates are applied in one transaction per scan (or per item batch) with the previous values recorded; a failed or aborted scan leaves links as they were; an operator can revert a scan's link changes by scan id.
- CON-PENDING-LC-RESCAN-9 (partial scans): a scan limited to some shares or paths judges only items in that scope; items outside it keep their state untouched and are not counted as checked.
- CON-PENDING-LC-RESCAN-10 (concurrency): two scans must not run on the same scope at once (lock or refusal); a scan racing with a file move yields either old or new state, never a half-updated item; the result of N concurrent attempts is deterministic.
- CON-PENDING-LC-RESCAN-11 (idempotency): running the same scan twice on an unchanged tree gives identical states, no new history events, no link changes.
- CON-PENDING-LC-RESCAN-12 (ambiguity): when several candidate files match a missing item equally well, the item is not auto-moved; it is marked `missing` with a `move_candidates` list (or `moved-ambiguous` if the operator approves that state), never a guess.
- CON-PENDING-LC-RESCAN-13 (scan report): every scan writes a machine-readable report (counts per state, moved list, newly missing list, inconclusive list with reasons) and a sha256 of it.

## 3. Move-identity strategy options and trade-offs

| Strategy | Detects | False positive risk | False negative risk | Cost |
|---|---|---|---|---|
| SMB file id (FileId / inode-like, from SMB2 query) | rename or move within the same share, same volume | low | high: id is not stable across shares, hosts, copy+delete, some NAS and filesystems reuse or renumber ids | very low |
| size + mtime | moves with metadata preserved | medium: different files with equal size and mtime (common for batches) | high if the copy tool changes mtime | very low |
| size + name + partial hash (head, middle, tail blocks) | most moves and copies | low, not zero (files sharing headers and tails) | low | low-medium (small reads over SMB) |
| full content hash (e.g. sha256) | any move, any host | effectively none | none for identical content; fails if the file was re-encoded or edited | high (full read over the network; large media) |
| name + path-similarity heuristics | renames within a folder | high | high | very low |

Proposed layered approach (for operator decision): identity record stored at ingest = size, mtime, SMB file id when available, partial hash; full hash computed lazily and stored. Match order: file id (same share) -> size + partial hash -> full hash to confirm before any link rewrite across hosts. Only a confirmed match (or operator-approved threshold) rewrites links; an unconfirmed match is a candidate, not a move. Duplicates (same content in two places) require a tie-break rule decided by the operator.

## 4. Test matrix (all 10+ types)

Common rules: deterministic evidence is machine-written (§11.4.262), same run repeated N>=3 times with identical canonical results (§11.4.50); verdict files carry the target fingerprint and scan id; a null result is control-needled (§11.4.273: a known-present item must be found, a fabricated absent one must not). Non-unit types use real SMB hosts, read-only, no stubs, mocks or fixture servers (§11.4.289); unavailable host = SKIP with reason, never a stand-in.

| Type | What it proves | Evidence form |
|---|---|---|
| Unit | state machine transitions, identity matching functions, link rewrite logic, closed-set validation (doubles allowed only here) | test report JSON, per-test pass list |
| Integration | scanner + catalog DB + link store against a real SMB host, read-only | scan report + DB diff, sha256 |
| End-to-end | full scan over real shares: present, missing, moved states and updated links resolve | scan report, link-resolution table |
| Full automation | scheduled/unattended scan cycle with no manual step, including report and alert | run record + timestamps |
| Security | credentials never printed or stored in reports; read-only enforced (no write opcodes issued); no path traversal from share names; least-privilege account | packet/audit capture of opcodes, secret scan of outputs |
| Stress | very large catalogs, deep trees, many shares; correctness holds under load | counts equal expected, resource figures |
| Chaos | share disconnects mid-scan, host timeouts, auth failure, DNS change; items must become inconclusive, never missing; scan resumes safely | per-fault verdicts, no row marked missing wrongly |
| Performance | scan time and SMB reads per item within declared budgets | timing table, N>=3 |
| Benchmark | comparison of identity strategies (file id vs partial vs full hash): accuracy and cost | benchmark table, fixed corpus |
| UI/UX | catalog UI shows state, moved history, flagged links, inconclusive reasons clearly | screenshots + per-frame read (§11.4.278 style), accessibility tree |
| Challenges | scripted scenarios (move, rename, delete, restore, duplicate, share offline) scored pass/fail | challenge result JSON |
| HelixQA | HelixQA bank covering the rescan screens and flows with Vision read-out | per-frame evidence, bank verdict |

Read-only caveat: move/delete scenarios need a changing file set. With real read-only hosts, only naturally occurring or operator-arranged changes can be observed; scenarios that need controlled moves or deletions require a throwaway real SMB share (see decisions). Without it, those scenarios are limited to unit/replay-free logic tests plus observation of real drift, and the gap must be stated, not hidden.

## 5. Open operator decisions

1. May the tests use a throwaway real SMB share that the test itself controls (create, move, delete files there, never on the real catalog hosts)? Without it, move/missing scenarios cannot be exercised live. Host and credentials supplied by the operator, never stored in docs.
2. Identity strategy and thresholds (section 3): which layers, partial-hash block size, when a full hash is required, duplicate tie-break rule.
3. Auto-update links on `moved`, or require operator confirmation for cross-host moves?
4. Is the extra state `moved-ambiguous` wanted, or candidates list only?
5. How many consecutive failed checks before an item on a reachable share is `missing` (grace count), and how long before a `missing` item is flagged for operator review?
6. Scan scope default: all items every scan (as written), or throttled with a maximum age per item?
7. Retention of history events and scan reports.
8. Which scan schedule and alert channel for newly missing items.
