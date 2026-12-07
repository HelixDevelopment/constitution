# Session knowledge — v77 (the entry point for a switching agent)

**Revision:** 4
**Last modified:** 2026-12-07T18:30:00Z

| Field | Value |
| --- | --- |
| **Status** | active |
| **Scope** | what a DIFFERENT agent needs that `docs/CONTINUATION.md` does not carry: the five measured root-cause lessons, the resume commands, and the inherited blockers |
| **HEAD at write time** | `e61cf1d9` (`git rev-parse --short HEAD`) |
| **Host at write time** | 16 cores (`nproc`), 30.2 GB RAM (`/proc/meminfo` MemTotal), load 8.43 (1 min) |
| **Mission plan** | `docs/mission/v75/MISSION.md`, queue `docs/mission/v77/wave_queue.tsv` |
| **Companion** | `docs/CONTINUATION.md` (state) — this file is the lessons, not the state |

## 0. How to use this document

Read `docs/CONTINUATION.md` first for **what is true right now**. Read this file for **what was
learned the hard way**, because none of it is recoverable from the tree: it lives in commit bodies, in
`docs/findings/`, and in the failure shapes a resuming agent will otherwise repeat within an hour.

Three rules for reading it:

1. Every figure carries the command or the path that produced it. Re-run the command rather than
   trusting the number (§11.4.6).
2. Anything relayed rather than measured is marked **RELAYED**. The session total of twelve corrected
   instruments is relayed; the six instances below carry paths and are re-checkable.
3. Where this file and a command disagree, **the command wins** and this file is stale.

---

## 1. The five root-cause lessons, measured

### L1 — a brief must be bounded in TIME **and** in TOKENS

**What happened.** A backlog wave of 10 parallel agents was launched to work deferrals, anchor paired
tests, docs gaps, HelixQA, sweep coverage, Kimi login prep, badges, ambient-verdict and self-authorising
exclusion. **All ten timed out at the 1800 s wall. Four artifacts confirmed lost:**

| Expected artifact | Outcome |
| --- | --- |
| `docs/mission/v77/WORK_AREAS.tsv` | lost to timeout |
| `docs/multi_subscription/claude_pool/Status.md` | lost to timeout |
| `docs/manuals/msub_manual.md` | lost to timeout |
| `scripts/agent_extensions/session_health_check.sh` | lost to timeout |

The worktree was left with **0 uncommitted files**, so nothing partial survived to salvage.

**Second currency, same lesson.** A live agent burned **214,572 tokens across 6 turns (~35,000
tokens/turn)** — at that rate a 20-turn agent spends ~700k tokens on a one-file deliverable. The likely
cause is the §11.4.141 discipline failing *inside* the agent (whole-file reads, re-reading content
already in context); it is recorded **UNCONFIRMED** because the agent was alive and interrupting it to
inspect its internals would have cost more than the finding (commit `294f2f7d`).

**The rule — the sizing table that lands in `docs/findings/agent-brief-sizing.md`:**

| Bound | Value |
| --- | --- |
| Max deliverable files per agent | 2 (one primary, one companion) |
| Max items per agent | 3 — never "close as many as you can" |
| Time budget stated in the brief | yes — "~20 minutes; report partial honestly" |
| Verification demand | one command, quoted — not a suite |
| Token shape | name the files and the section; never "read the relevant files" |

A brief that cannot complete in 20 minutes must be **SPLIT**, not lengthened, and never handed to an
agent that will be killed at 30. A list of targets is a planner's artifact, not an agent's. The waves
that landed in the same session each had exactly one narrow artifact (one gate + one mutation test; one
script + one doc; one generator + three related files).

**Evidence:** `docs/findings/agent-brief-sizing.md`; commits `f82e220e`, `294f2f7d`.

### L2 — host saturation is self-inflicted, and it converts L1 into a guaranteed loss

**Measured on this host (16 cores):**

| Moment | Load | Memory PSI `full avg10` | Processes | RAM |
| --- | --- | --- | --- | --- |
| Peak | **63.42** (4× over) | **18.41 %** (thrashing) | **53** | 20/30 GB |
| After stopping excess | 40.90 | 0.10 % | 9 | 12/30 GB |
| Settling | 32.61 | 0.01 % | 9 | 12/30 GB |

**The 53 processes were ours:** extension layer (4), release (4), backlog (10), docs/analysis (4), plus
retained children — four overlapping waves fanned out after a request for maximum parallelism. At load
63 on 16 cores every keystroke and every spinner frame queues behind 63 runnable tasks. Evidence that
more agents *reduced* throughput: five subagent runs died at the 1800 s wall during the window, and one
async runner exited **SIGABRT** from resource exhaustion before writing any result.

**Two numbers, and they are not the same number.** The canon ceiling is **30 concurrent agents**
(§11.4.58, cited by §11.4.230(C)(4)); the measured safe concurrency on *this* host is **10–12**,
derived from `nproc`, not from the ceiling and not from the operator's patience. The ceiling is a
permission, not a target.

**The rule.** Before any fan-out: read load and memory PSI. **If load exceeds cores, add no agents.**
Cap at ~10–12 on a 16-core host. L2 and L1 are one mechanism seen twice — saturation makes every wall
arrive sooner, so an over-scoped brief that would have *just* finished on a quiet host is lost on a
saturated one.

**Evidence:** `docs/findings/host_saturation_from_oversubscription.md`.

### L3 — assume the premise is wrong until you have measured it (~two thirds were)

Six of the nine item premises adjudicated this session were **false or aimed at the wrong file**. Each
row below is re-checkable at `e61cf1d9`:

| Premise as written | Measured | Where |
| --- | --- | --- |
| CON-450: the CON-402 git-env scrub preamble (`fc_supervisor.py:239-240`) causes the safepath census VIOLATIONs | **Falsified.** Real cause: `b28a6afb`'s ruff f-string rewrite broke the census's `/proc` literal rule (`f"/proc/{int(pid)}/stat"`) *and* transcribed `len(bad)` as `int(bad)`, so the census raised `TypeError` on its own summary and could never return 0 | commit `7464676b` |
| CON-624: "anchor §11.4.301 is claimed twice" | **Falsified.** 4 textual occurrences, **1 block-start**. The other three are the anchor's authority line, its propagation-gate contract, and a numbering note in §11.4.303. `cm_anchor_block_integrity.sh` PASSes needle-certified across 5 carriers (272 blocks). The tied rules landed as §11.4.302 / §11.4.303 — §11.4.54 never-reuse obeyed | `docs/findings/queue_t005_con_574_con_624.md`; commits `f273975d`, `07f9d9f7` |
| CON-624: closing PRs 48/49 is "an operator act agents may not do" | **Falsified.** `gh auth status` → `milos85vasic`; `gh pr view 48 --json author` → `milos85vasic`. The authenticated account **is** the PR author, so §11.4.21(a) was available. Closed after a no-loss check: 29 distinct paths across both branches, **0 missing** on `main` | `docs/findings/queue_t005_con_574_con_624.md` |
| CON-645: "there is no `.claude/` directory at all" | **Falsified.** It exists and already registers `UserPromptSubmit → label-sync-prompt.sh`, which *does* append the §11.4.208 ledger row — but only when `LABEL_SYNC_REQUEST_LEDGER` is set, and it is set in neither the project nor the user settings. The surviving defect is an **unarmed capture**, not a missing document | commit `f273975d` |
| CON-669: the working tree blocks the §11.4.40 retest | **Falsified.** The blocker is the §11.4.46 recent-work verdict, not tree dirt | commit `a34f488a` |
| `docs/mission/v77/MATERIALS.md` F7: "`schema.sql` seeds `meta.schema_version = '4'` (line 379)" | **Stale.** At HEAD `scripts/workable-items/schema.sql:601` seeds `('schema_version', '8')`, and `test_diary` appears 10×; line 379 is `obsolete_details.since`. The live DB reports `8` | `sqlite3 docs/workable_items.db "select value from meta where key='schema_version';"` |

A seventh was stale in a different direction: `rb_curl` was **already fixed**, and the agent correctly
proved it live instead of re-fixing it (pre-fix name 301 → fixed name 200, control 200/404).

**Why this is the most expensive lesson.** A wrong premise does not produce a wrong answer cheaply — it
produces a *confident* wrong fix, and a renumbering of a correct anchor (§11.4.54 violation) is one
copy-paste away from the CON-624 premise. **The cost of one control-needled grep is always lower than
the cost of one wrong fix.** Measure the premise before editing, and measure it with an instrument you
have proven can see (§11.4.199 exact-sequence, §11.4.273 control needles).

**Evidence:** `docs/findings/queue_t005_con_574_con_624.md`, `docs/findings/efficiency_audit_v77.md`,
commits `7464676b`, `f273975d`, `a34f488a`, `07f9d9f7`, `9456cfc9`.

### L4 — the instrument lies before the code does (12 corrected this session; 6 below carry paths)

**RELAYED:** the session total is **twelve** corrected instruments. The six with a falsifiable record:

| # | The instrument lied this way | Measurement | Where |
| --- | --- | --- | --- |
| 1 | **Phantom gate names.** The §11.4.227(A) ledger counted gate names by reading free prose that spells them in five different shorthand forms (line wrap, slash group, `N through M` range, glued mixed pair, truncated prefix), and minted each phantom as unimplemented debt | 13 → 2 after the invariant rewrite; the earlier join-only fix took 18 → 13 | `4656a920`, `cbdb1669` |
| 2 | **A gate "too slow" was HUNG.** `cm_agent_type_label_mutation_test.sh` timed out at 900 / 1800 / 3600 s across sessions and four items recorded TIMEOUT. A copy sat **1 h 37 m at 0.0 % CPU**: parent `wchan do_wait`, child `wchan anon_pipe_read`. No budget was ever going to be enough, and a hung mutant was scored as a **survived** mutation | `/proc` state + blocked fd | `docs/findings/agent_type_label_gate_hang.md` |
| 3 | **A thorough gate was scored a bad gate.** The validator gave every test a flat 300 s and never read the manifest's `heavy`/`default` class — 319 of 609 entries are `heavy`. That single omission manufactured **5 of the 9 reported failures** | 300 s → 1200 s for `heavy` | `802186d2` |
| 4 | **A determinism assertion measured a live tree.** `retrieval_bench.py` measured `len(rg output)`; **89 files changed during the run**, so "3 repeat(s) DIVERGED" was true by construction — 190,346 B / 191,417 B / 192,586 B across three repeats of the same query. The fix asserts only the stable projection and says so in-source (`scripts/bench/retrieval_bench.py`: a quantity whose input changes during the measurement "is not a deterministic quantity") | the divergence message | `dba74433` |
| 5 | **The measuring cursor dirtied the tree it judged**, making a valid §11.4.40 retest impossible | moved outside the repo | `457b2372` |
| 6 | **Exit-code and self-match traps.** `compute_badges.sh` with no argument prints `usage:` and exits 2 — reading that as "badges fine" is a false PASS (the real read needs `--facts` / `--check`); `verify_unmerged_have_prs.sh` exit 2 means **CANNOT-DETERMINE**, explicitly not "no PRs"; a `pgrep -f 'cm_agent_type_label_mutation_test'` cleanup **killed the calling shell** because the pattern matched its own command line | exit 2 read as PASS; cleanup exited **143** having killed its own caller | `docs/mission/v77/REQUIREMENTS.md` §4; `docs/findings/agent_type_label_gate_hang.md` §"Second defect" |
| 7 | **A duplicate instrument plus an unsupported claim.** A second badge computer was built beside the canonical `scripts/badges/compute_badges.sh` (§11.4.227 duplicate), and the existing badge numbers were called "false" on a metric mismatch that was never a defect — the claim is **RETRACTED**, history not rewritten | one `find scripts -name '*badge*'` would have found the canonical tool; it answers a different question, and `--check` exits 0 | `9fd494ba`, `docs/jev/DECISIONS.md` D25 |

**The rule.** The default hypothesis for a surprising number is **an instrument defect, not a
discovery**. A zero or a FAIL from an instrument you have not proven can see is silence, not evidence
(§11.4.201(6)–(12), §11.4.273). Before acting on a measurement: prove the instrument returns non-zero on
a known-present needle, give SKIP/UNDETERMINED its own exit code distinct from PASS, and never let a
bare substring match decide which process to kill.

### L5 — diagnosis written as prose is not a fix

**What happened.** An earlier session diagnosed the gate-ledger phantom forms **exactly** — the slash
group, the dash range, the alias cases — and recorded the diagnosis as a **COMMENT BLOCK** in
`scripts/gates/gate_ledger_deferrals.tsv`. The parser keys on field 1 of **DATA** rows, so a comment
credits nothing. **The phantoms survived four months and were re-diagnosed in December**, and the same
class promptly recurred at nine further sites (`docs/mission/v77/FORGOTTEN.md:95`).

**The shape of the real fix** is worth copying. After three cleverer attempts failed — line-wrap join
18 → 13, slash-group expansion 13 → 11, range expansion 11 → **27 (worse)** — the architecture changed
from "infer names from prose" to **invariants**:

- a gate name always ends in a LETTER, so any trailing-digit token is an anchor reference;
- a name that is a strict dash-prefix of another extracted name is an abbreviation, not a gate;
- a slash group expands only when every member is numeric;
- plus a machine-readable alias registry (`scripts/gates/gate_ledger_aliases.tsv`) verified by grepping
  the implementation tree, never by trusting the ledger's own IMPLEMENTED set.

Result: unimplemented **13 → 2**, with the two survivors recorded rather than hidden.

**The rule.** A diagnosis must land as **a gate, a test, or an executable check in the same unit of
work** — never as a comment, never as a note in a document, never as "this is known". Three failed
attempts is the signal to question the architecture, not to try a fourth variation.

**The companion defect from the same audit, and it is a delivery defect.** Measured over a 20-hour
window: **85 commits, 39 of them `fix(...)`, 1 revert, 0 workable items closed, 546 → 546 open, and 104
commits stranded off every upstream** (found, then pushed). Work was happening; delivery was not. Hence
the standing constraint already in `CONTINUATION.md`: **every completed task closes or advances its item
in the SAME commit**, and closing an item without its guard row in the same unit of work makes the
release gate redder.

**Evidence:** `4656a920`, `docs/findings/efficiency_audit_v77.md` (root cause 3, acceptance condition 4),
`docs/mission/v77/FORGOTTEN.md:95`, `docs/CONTINUATION.md` §"Standing constraint on every parallel wave".

---

## 2. The resume commands

### 2.1 What is the queue

The queue is the source of truth, tracked, §11.4.95-authoritative: `docs/mission/v77/wave_queue.tsv`
(30 rows: `id`, `phase`, `brief`, `state`, `attempts`, `max_attempts`, `started_at`, `note`). The
supervisor is `scripts/agent_extensions/wave_supervisor.py` (§11.4.232/§11.4.233).

```bash
python3 scripts/agent_extensions/wave_supervisor.py status
#   total   30
#   pending 13
#   running 2
#   failed  0
#   done    15          <- measured at e61cf1d9
```

Exit codes: **0** ok, **1** nothing pending (queue drained), **2** BLIND (queue unreadable or absent —
not "empty"). Also `reap --stale-min N` returns `running` rows older than N minutes to `pending`: a
dead agent's work is not lost, and a timeout is an **attempt**, not a loss (max 3 attempts).

### 2.2 Pull the next task

```bash
python3 scripts/agent_extensions/wave_supervisor.py next -n 2
#   T049  P5  Claude logins 2–5 with `/msub capture` after each. Operator-only.
#   T050  P5  Kimi login 2 with `/msub capture`. Operator-only.
```

Then the full cycle, in order: `start <ID>` → do the bounded work → `done <ID> --note "<evidence>"`
(or `fail <ID> --note "<why>"`). **Read the brief literally**: it is sized to the L1 table on purpose.

Lane map (from the `phase` column): **P1** instrument seams, **P2** premise verification / operator-act
items, **P3–P5** hardening, docs, identity, **P6** the release gate, **P7** LLM catalog, **P8** PR
survey. `T053–T056` are the P6 release lane and they are ordered.

### 2.3 Verify the release bar

The §11.4.40 retest, and the reason it is blocked on quiescence (see B3):

```bash
bash scripts/run_full_suite.sh --snapshot
```

`--snapshot` freezes `git archive HEAD` into a throwaway work tree and runs **everything there**, so a
concurrent writer cannot invalidate the run mid-flight (the snapshot commit is deterministic — measured
twice identical, `38e536b7…`, for the same source HEAD). Limits, stated rather than discovered: the
freeze holds tracked files only (13,627 of 13,656 `git ls-files` entries — the 29 absent are submodule
gitlinks, whose working trees are **not** copied, so a unit needing a submodule reports through the
§11.4.69 vocabulary instead of a fabricated pass); it needs ≥ 4096 MB free
(`FULL_SUITE_SNAPSHOT_MIN_FREE_MB`) against a measured ~350 MB cost; and the §11.4.46 recent-work verdict
is still enforced — **exit 12** means the verdict was not PASS.

The pre-build seam and the release-bar readers:

```bash
bash scripts/verify-all-constitution-rules.sh      # the REAL seam. There is NO scripts/pre_build_verification.sh.
bash scripts/sync/verify_upstream_parity.sh --fleet # read-only; 0 current, 1 behind/diverged, 2 cannot determine (never a pass; 1 outranks 2 outranks 0)
bash scripts/sync/push_all_upstreams.sh             # dry run by default; --apply then reads back
```

**Rule of the road:** a push tool's exit status is not parity (§11.4.299). Read the upstream back.

### 2.4 Tracker state

```bash
sqlite3 docs/workable_items.db "select status, count(*) from items group by status order by 2 desc;"
#   Queued 476 | Fixed (→ Fixed.md) 57 | Completed (→ Fixed.md) 44 | In progress 31
#   Ready for testing 16 | Obsolete (→ Fixed.md) 8 | Operator-blocked 5 | Implemented (→ Fixed.md) 4
#   Reopened 2                                          <- 643 items, measured at e61cf1d9
./scripts/workable-items/workable-items validate --db docs/workable_items.db
./scripts/workable-items/workable-items diff --db docs/workable_items.db --db-only
```

`schema_version` is **8** in both the live DB and `scripts/workable-items/schema.sql:601`.

---

## 3. The open blockers a successor inherits

### B1 — every Claude model 401s because ZERO slots are published

| Step | Measured |
| --- | --- |
| OAuth token | **VALID** — expires 2026-12-07 23:41, ~4 h remaining at test time |
| Provider entry | `api: anthropic-messages`, `baseUrl: http://127.0.0.1:41977/anthropic`, `apiKey` len 35 |
| Proxy listening | **YES** — `127.0.0.1:41977`, owned by pi pid 2070867 |
| Request | **HTTP 401 in 0.015 s** |
| Proxy body | `{"error":{"message":"this route serves published slots only"}}` |
| Published slots | **0** — `/anthropic/v1/messages` and `/anthropic/v1/models` both 401 |

**It is not credentials, not expiry, not an outage, not billing, not model availability.** Those four
were the plausible causes and each is excluded by the measurements above. `claude-sonnet-4-6` and
`claude-sonnet-4-5` are both in the provider's model list and both 401, because model selection never
reaches Anthropic — it reaches a proxy with nothing to serve.

**Cause.** `pi-multi-account` registers a credential slot at **`/login` time through its picker**. The
picker never rendered a numbered slot on Pi 1.8.0, so three logins each **overwrote** `anthropic`
instead of creating `anthropic-account-2..5` — verified by the identity hash changing
(`68ae111d` → `8ac648ff`) with the slot count stuck at 1.

**Unblock order.** (1) logins that actually create slots; (2) confirm **publication**, not credential
presence — a request through the proxy must stop returning `serves published slots only`; (3) only then
select `claude-sonnet-4-6`.

**Record:** `docs/findings/claude-api-failure-root-cause.md`. Commit `e61cf1d9`.

### B2 — five browser logins, and they are the operator's, not an agent's

| Remaining | Count |
| --- | --- |
| New slot names: `anthropic-account-2` … `anthropic-account-5` | 4 |
| New slot name: `kimi-coding-account-2` | 1 |
| Re-login of the **dead** `kimi-coding` slot (token dead both halves) | 1 |
| **Total operator actions** | **6** (of which the 5 new slots are the "five logins") |

Each requires an interactive `/login` in the Pi TUI (a browser OAuth flow) followed by
`/msub capture <name> --provider <p>` **immediately**, before the next `/login`: `capture` reads the
live `auth.json` entry, so a second login before the first capture destroys the first credential. A
`/multi-account rediscover` is required between successive logins — `registerAnthropicSlot` does not
chain, and only one spare numbered slot per OAuth family exists at a time.

The exact ordered checklist, with the verify command after every step, is
`docs/multi_subscription/POOL_READINESS.md` §"What remains for 5 Claude + 2 Kimi". Two honest limits
carried forward from it:

1. **The picker is the single most likely place for this plan to fail.** Whether `/login` renders the
   numbered slots `anthropic-account-N` on Pi 1.8.0 is **UNCONFIRMED**, and the extension records it
   failing to render across three earlier attempts. If it offers no numbered slot, the pool cannot be
   created through the sanctioned path at all: `pi-msub`'s `use` writes only the **base** provider key,
   so it cannot rescue an `anthropic-account-N`.
2. **Extra Claude logins cannot move `/msub verify` off BLIND.** Anthropic subscriptions cannot be
   distinguished by credential (`docs/findings/anthropic-identity-impossible.md`), so the Claude half of
   the pool stays uncertifiable by construction; only the Kimi steps move `determined=`. That makes the
   remaining Claude logins a decision for the operator — accept an uncertifiable pool, or stop — not a
   step in a checklist.

Queue rows: **T049** (Claude 2–5) and **T050** (Kimi 2), both `Operator-only`. One Claude slot may be
owned by only ONE concurrent session (§11.4.119) — sharing a slot causes `invalid_grant` on a perfectly
good account.

### B3 — the release gate (P6) awaits tree quiescence

The lane, all four `pending` at `e61cf1d9`:

| Row | Brief |
| --- | --- |
| T053 | Quiesce the tree — no agents writing |
| T054 | §11.4.40 full retest on the quiescent tree |
| T055 | Tag and push to all 9 upstreams with read-back |
| T056 | Post-release parity check on every upstream |

**Why quiescence.** §11.4.40 demands a deterministic run on a fixed tree. Two concurrent writers have
already invalidated retests in this project, and the §11.4.46 recent-work artifact keys to a HEAD that
writers keep moving.

**What a successor can do without waiting.** `run_full_suite.sh --snapshot` (see 2.3) removes the
*retest's* dependence on a quiet tree: the run executes inside a deterministic freeze of `git archive
HEAD`. What still requires real quiescence is **T055 — the tag and the pushes** — which must run on a
tree where no writer is mid-write. Do not read the snapshot escape as permission to tag a live tree.

**Standing constraint while the tree is moving.** Closing an item without producing its guard row in
the SAME unit of work makes the release gate redder (`CONTINUATION.md`: measured `done` 88 → 102 while
`complete` stayed at 4). Waves must close **and** guard atomically.

---

## 4. Honest boundary (§11.4.6)

**Measured:** the ten timeouts and four lost artifacts; the 214,572 tokens / 6 turns; the load, PSI,
process count and RAM table; every premise row in L3; every instrument row in L4 that carries a commit
or a path; the queue counts, the tracker counts, the schema version, and every command in §2.

**RELAYED, not measured here:** the session total of **twelve** corrected instruments (six are
enumerated above with falsifiable records; the remaining six are not enumerated in this document). The
"roughly two thirds" figure is computed over the **nine** item premises I could adjudicate from commit
evidence — it is not a claim about the 643 tracker items.

**Not covered by this document, deliberately:** the state that `CONTINUATION.md` owns (custody counts,
ratchet state, test-type matrix), spec 002's task list, the LLM catalog work, and the badge work. Do not
read this file as a replacement for `CONTINUATION.md`.

**Inference, not proof:** that host saturation *caused* the five subagent deaths is inferred from
correlation plus the SIGABRT; Pi's renderer source was not read. That the 35k tokens/turn came from
whole-file reads is UNCONFIRMED.

---

## 5. Source index

| Path | What it holds |
| --- | --- |
| `docs/CONTINUATION.md` | current state; read first |
| `docs/mission/v77/wave_queue.tsv` | the queue (30 rows, tracked, §11.4.95) |
| `scripts/agent_extensions/wave_supervisor.py` | queue status / next / start / done / fail / reap |
| `docs/findings/agent-brief-sizing.md` | L1, in full |
| `docs/findings/host_saturation_from_oversubscription.md` | L2, in full |
| `docs/findings/efficiency_audit_v77.md` | L5, and the 85-commits-zero-closures measurement |
| `docs/findings/queue_t005_con_574_con_624.md` | L3's CON-574/CON-624 verdicts, block-start vs occurrence counting |
| `docs/findings/agent_type_label_gate_hang.md` | L4 row 2, plus the `pgrep -f` self-kill |
| `docs/findings/claude-api-failure-root-cause.md` | B1, in full |
| `docs/multi_subscription/POOL_READINESS.md` | B2, the ordered login checklist and its limits |
| `docs/findings/anthropic-identity-impossible.md` | why the Claude half of the pool cannot be certified |
| `docs/mission/v77/FORGOTTEN.md` | L5's recurrence at 9 sites |
| `docs/mission/v77/MATERIALS.md` | the premise register — measure before trusting any row (see L3) |
| `scripts/run_full_suite.sh` | §11.4.40 runner; `--snapshot`, exit codes, §11.4.69 vocabulary |
| `scripts/verify-all-constitution-rules.sh` | the real pre-build seam |
| `scripts/sync/verify_upstream_parity.sh`, `scripts/sync/push_all_upstreams.sh` | §11.4.299 parity, dry-run by default |
