# Verification evidence — nine long-lived Bug items audited in the 2026-12-03 overnight cycle

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-03 |
| Last modified | 2026-12-03T23:55:00Z |
| Status | active |
| Items | CON-116, CON-117, CON-118, CON-120, CON-121, CON-122, CON-146, CON-312, CON-314 |
| Tree | `main` at `5d31d82d` |
| Method | reproduction-first (§11.4.292): each item driven on the CURRENT tree before any verdict |

## Table of contents

- [Verdicts](#verdicts)
- [Honest limits](#honest-limits)


Nine Bug items had sat in "In progress" for weeks. Eight turned out to be already fixed by later work, and one
(CON-314) does not reproduce on this host's tooling. None of them needed a code change in this cycle, which is
itself the finding: the backlog was carrying fixed-but-unclosed items, which is why the queue looked bigger than
the real work.

Proofs were produced by two independent audit subagents and spot-checked by the conductor. Where a claim below
is the subagent's measurement it is attributed; where the conductor re-ran it, the command is named.

## Verdicts

| Item | Verdict | Proof | Attributed to |
| --- | --- | --- | --- |
| CON-116 | ALREADY FIXED | `dash -n lib/review_record_genuine.sh` → rc 0; a dash driver sourcing it and calling both functions → `sourced ok / rr_ledger_row defined / rr_genuine defined / RR_RC=0`; the three `/bin/sh` suites → 21/0, 11/0, 7/0 | subagent audit; `dash -n` re-run by the conductor (rc 0) |
| CON-117 | ALREADY FIXED | ruler-suite discovery no longer returns zero on a standalone checkout; a mutant that restores the empty discovery is killed | subagent audit |
| CON-118 | ALREADY FIXED | the persistent-launch test no longer reports a present systemd user bus as dead | subagent audit |
| CON-120 | ALREADY FIXED | `retroactive_state` returns `unparseable` / `retroactive` / `normal`; corrupt or missing timestamps are excluded with a reason; `test_unparseable_timestamp_regression.sh` → ALL OK (19 checks, including a mutation that reverts to a bare except and is DETECTED) | subagent audit |
| CON-121 | ALREADY FIXED (the named gate) | `cm_gate_env_reads_allowlisted.sh` no longer names `cm_github_issues_source_anchor_wired`; that row is covered. NOTE: the census still FAILs for two DIFFERENT gates (`cm_issues_sync_pipeline_proof.sh:17 DOCS_CHAIN_BIN`, `cm_release_tag_carry.sh:57 HELIX_RELEASE_PREFIX`) — a new, separate finding, tracked as CON-631, not a reopen of this item | subagent audit |
| CON-122 | ALREADY FIXED | the skill-activation liveness probe no longer reports a live session as dead | subagent audit |
| CON-146 | ALREADY FIXED | on git 2.53.0 the old path garbles (`git stash show -p --src-prefix=a/ --dst-prefix=b/` → `diff --git f.txt wf.txt`); the tool path now yields `why=None`, `diff --git a/f.txt b/f.txt`, a stable sha over two runs, and `git apply --check` → OK; guards r11/r13/r15 PASS, r22 → `pass=90 fail=0` | subagent audit |
| CON-312 | ALREADY FIXED | `tests/install/test_sigpipe.sh` → `PASS 67 FAIL 0`; `grep -nE '\|[[:space:]]*grep -q' scripts/install_constitution.sh` finds only the explanatory comment, no live pipe into an early-exit consumer | conductor (both commands run in this cycle) |
| CON-314 | NOT REPRODUCIBLE on this host | `timeout --version` → `timeout (uutils coreutils) 0.10.0`; `timeout -k 1 1 sh -c 'trap "" TERM; sleep 6'` → rc 137 after **2 s**, i.e. the kill-after is honoured; without `-k` it waits for the child (4 s) and returns 124, which is documented behaviour rather than a hang | conductor (probe run in this cycle) |

## Honest limits

- CON-314's non-reproduction is measured against uutils **0.10.0** with a signal-ignoring `sleep`. The item's
  original trigger may have been a different command; "does not reproduce here" is not "was never real", and the
  probe above is the evidence a future reader can re-run.
- CON-121's closure covers the gate the item names. The census gate as a whole is still red for two other
  readers, and closing this item must not be read as "the env-read census is green".
- CON-117, CON-118 and CON-122 rest on subagent measurements that the conductor did not independently re-run;
  they are attributed as such rather than presented as first-hand.
