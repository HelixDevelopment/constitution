# CON-615 verification — §12.9 the DISK axis of §12

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T15:00:15Z |
| Status | active |

## Table of contents

- [What landed](#what-landed)
- [Captured evidence](#captured-evidence)
- [Commits](#commits)

## What landed

- `Constitution.md` §12.9: free-space floor per volume checked BEFORE the write; scratch byte budget; no full clone/worktree inside scratch; one wait for background jobs. It states DISK as the fourth exhaustion axis and explicitly refuses to restate or relax §12.6/§12.11/§12.12.
- `scripts/lib/storage_budget.sh` — project-agnostic implementation (no consumer path literal).
- `tests/lib/test_storage_budget.sh` — 52 assertions.
- `docs/scripts/storage_budget.md` — §11.4.18 companion guide.

## Captured evidence

Test run (this host, this commit tree):

```
ok   T10 preflight with an over-cap scratch -> exit 1
ok   T10 preflight with a violated floor -> exit 1
ok   T10 preflight whose scratch holds a full clone -> exit 1
ok   T10 preflight with no floor declared -> exit 2 (never a silent pass)

RESULT: test_storage_budget pass=52 fail=0
```

Decoupling check (must print nothing):

```
(no consumer-specific literal)
```

## Commits

- `cf85b5a1` merge §12.9 onto main
- `91baff3e` governance twins refreshed
- `2c527150` index + progressive catalog regenerated (312 anchors, hashes agree)
