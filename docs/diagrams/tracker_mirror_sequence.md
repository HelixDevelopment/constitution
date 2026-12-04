# Workable-item mirror to external trackers — plan, guard, apply, verify, inbound

**Revision:** 1
**Last modified:** 2026-12-04T19:52:34Z

| Field | Value |
|---|---|
| Status | draft |
| Scope | The §11.4.300 mirror engine: the per-command sequence (`plan`, `apply`, `verify`, `status`, `reconcile`, `pull`), the per-item classification that decides an action, the three gates that run before any write, and the inbound tracker-edit guard that can refuse an `apply`. |
| Authority | Documentation only; no new anchor. §11.4.258 (the four diagram classes) governs; §11.4.300 and §11.4.296 are the anchors being drawn. |
| Grounding | Read from `scripts/issue_sync/*.py`, `scripts/issue_sync.sh`, `scripts/verify_issues_sync.sh` on 2026-12-04, cited by line. The engine is **default OFF in this repository** and that status is measured below, not assumed. |

## Status in this repository, measured

The engine, the verifier and three paired-mutation gates exist
(`scripts/gates/cm_issue_sync_verifier_proof.sh`, `cm_issue_sync_template_default_off.sh`,
`cm_issues_sync_pipeline_proof.sh`). The mirror is nevertheless **not in use here**: there is no
`.workable-items-sync.yaml` in this tree (measured: absent), and a missing or `enabled: false` config
prints `disabled (default OFF): nothing to do` and exits **0** (`scripts/issue_sync/cli.py:93-95`). A
config with an invalid key or type prints `CONFIG-INVALID` and exits **2**
(`cli.py:88-92`, validity rules `scripts/issue_sync/config.py:35-112`).

Everything below therefore describes code that runs when a consumer turns it on. Nothing below is
claimed as evidence that any tracker was ever written.

---

## 1. The outbound sequence: plan → guard → apply → verify

Every command shares one preamble; only the tail differs. The preamble is where the "cannot determine"
verdict is produced, and it is deliberately produced *before* any network call.

```mermaid
sequenceDiagram
    autonumber
    participant W as issue_sync.sh / verify_issues_sync.sh
    participant C as issue_sync.cli
    participant DB as docs/workable_items.db
    participant R as config/forge/hosts.tsv + registry
    participant A as per-host adapter
    participant T as the tracker API
    participant M as issue_sync_map (in the DB)

    W->>C: plan | apply | verify | status | reconcile | pull
    C->>C: load and validate the config
    alt config invalid
        C-->>W: CONFIG-INVALID, exit 2
    else disabled or absent (the state in this repository)
        C-->>W: "disabled (default OFF)", exit 0
    end
    opt apply only
        C->>C: require --apply AND mode: apply AND a git-TRACKED apply_decision file
        C-->>W: apply refused — exit 2 when any leg is missing
    end
    C->>C: require --owner-repo and at least one --target, each HOST/OWNER/REPO
    opt a private corpus is declared
        C->>C: hash the corpus into forbidden 8-word shingles
        C-->>W: exit 2 when the corpus is unreadable or holds no matchable text
    end
    C->>DB: open read-only (write only for apply), load items, sub-project prefixes
    C-->>W: exit 2 when the DB is unreadable, or when parent prefixes exist and --db-repo was not named
    C->>C: route each item to its OWNING repository by id prefix<br/>third-party prefixes excluded, unroutable prefixes counted and blocked
    alt status
        C-->>W: offline JSON, no network, no write, exit 1 when anything is pending or unroutable
    end
    C->>R: resolve each leg's host to an adapter and its token variable (by NAME)
    R->>T: repo_info(owner, repo) — existence, issues_enabled, visibility
    T-->>R: flags, or an adapter error code
    R-->>C: leg, or UNDETERMINED with the reason
    C->>A: list_issues(owner, repo, state=all)
    A->>T: GET the full listing
    alt the listing cannot be read
        C-->>W: UNDETERMINED per leg, exit 2 — never an assumed-empty listing
    end
    alt verify
        C->>C: plan the actions, then classify drift vs undetermined
        C-->>W: 0 in sync, 1 drift (item ids and trackers named), 2 cannot determine
    else apply
        C->>M: read the last rendered hash per item for this leg
        C->>C: apply_guard — every tracker edit must already be preserved as a complete proposal
        alt an edit is not preserved
            C-->>W: REFUSED "tracker-edits-not-preserved", listing item#issue, exit 1
        else all preserved
            C->>M: ensure the map table exists
            loop each planned action
                C->>T: create / update / close / reopen, keyed by the footer
                C->>M: checkpoint this item's hash immediately
            end
            C-->>W: per-op counts and reason CODES only, exit 0 or 2
        end
    else reconcile or pull
        C->>C: classify the tracker against the DB (read-only toward both)
        C->>C: write proposal files only with --write, complete-or-absent
        C-->>W: 0 clean, 1 conflicts or proposals pending, 2 undetermined
    else plan (the default)
        C-->>W: the action list, nothing is written, not even the map
    end
```

### Source of truth — the sequence

| Step | Where |
|---|---|
| Both entry points are thin wrappers over one module | `scripts/issue_sync.sh:11-13`; `scripts/verify_issues_sync.sh:11-13` |
| Config load, invalid → 2, disabled → 0 | `cli.py:88-95` |
| `apply` needs the flag, `mode: apply` **and** a git-tracked decision file | `cli.py:96-103`; the file is resolved, size-checked, tracked-checked and confined to the config's repository at `cli.py:40-60` |
| `--owner-repo` / `--target` required, each `HOST/OWNER/REPO` | `cli.py:104-109` |
| Private corpus → failing shingle set; unreadable corpus is `cannot determine` | `cli.py:62-70`, `cli.py:114-119` |
| DB open, read-only except for `apply` | `cli.py:120-126`; `scripts/issue_sync/store.py:11-17` |
| Parent prefixes without `--db-repo` refuse rather than route to whichever repo was passed | `cli.py:127-129` |
| Routing: third-party excluded, prefix → owning repo, unroutable counted | `cli.py:135-157`; `store.load_sub_projects` `store.py:30-41`; `visibility.is_third_party` `scripts/issue_sync/visibility.py:60-61` |
| `status` is offline — no network, no write | `cli.py:158-162`; `scripts/issue_sync/offline_status.py` |
| A leg's identity, existence and visibility come from a live `repo_info` call | `cli.py:26-40`; `visibility.resolve`/`canonical_repo` `visibility.py:9-35` |
| `verify` with nothing routed is exit 2, explicitly not "in sync" | `cli.py:159-161` |
| `plan` vs `apply` share one planner; `apply` additionally runs the guard | `cli.py:201` (plan), `cli.py:208-217` (guard, refusal), `cli.py:219-229` (apply + per-item checkpoint) |
| `reconcile` / `pull` are read-only toward tracker and DB; an unexpected error becomes 2, never a crash | `cli.py:194-199`; `inbound.run_leg` `scripts/issue_sync/inbound.py:251-274` |
| Exit precedence: 1 outranks 2 outranks 0 | `cli.py:174-197, 205, 240-243` (each accumulate `rc = 1 if … else max(rc, …)`) |

---

## 2. The per-item classification — what "one item" becomes

`plan_leg` is the whole decision surface, and it is worth drawing because nine outcomes share one function
and only three of them write anything.

```mermaid
flowchart TD
    I["one item routed to this leg"] --> B{"all three pre-write gates pass?"}
    B -->|"visibility gate: private → public,<br/>not the owning repo, or undetermined"| BLOCK["BLOCKED — reason code<br/>engine.py:100-104, visibility.py:38-48"]
    B -->|"redaction gate: a forbidden shingle survived"| BLOCK2["BLOCKED — redaction:&lt;kinds&gt;<br/>engine.py:104-107"]
    B -->|pass| K["compute the rendering hash and whether the<br/>DB says closed  engine.py:8-14, :108"]

    K --> N{"issues found with this key<br/>(hidden footer, never the issue number)"}
    N -->|"more than one"| DUP["DUPLICATE — numbers named,<br/>never auto-resolved  :111-113"]
    N -->|none| CR{"capability can_create<br/>(and can_close if the DB says closed)"}
    CR -->|unverified| UNC1["UNCONFIRMED — reason code  :114-116"]
    CR -->|verified| CREATE["CREATE (closing it if the DB says closed)"]
    N -->|one| F{"does its body carry the footer?"}
    F -->|no| ANOM["ANOMALY — 'unkeyed-title-match':<br/>a human's issue that merely starts<br/>with the id is never adopted  :119-122"]
    F -->|yes| CMP{"hash, title, body, labels,<br/>or open/closed state differ?"}

    CMP -->|"they differ (needs can_update)"| UNC2["UNCONFIRMED if the capability<br/>is not verified  :127-130"]
    UNC2 --> UPD["UPDATE  :131"]
    CMP -->|"state differs: DB closed, tracker open"| CLS["CLOSE if can_close,<br/>else UNCONFIRMED  :132-134"]
    CMP -->|"state differs: DB open, tracker closed"| ROP["REOPEN if can_reopen,<br/>else UNCONFIRMED  :135-137"]
    CMP -->|"nothing differs"| NOOP["NOOP  :138-139"]

    K --> ORPH["after every item: an issue whose key is not<br/>owned by this repository is an ORPHAN  :140-143"]
    DUP --> ALLOW["no state that cannot be decided<br/>is ever written"]
    ANOM --> ALLOW
    BLOCK --> ALLOW
    BLOCK2 --> ALLOW
    UNC1 --> ALLOW
    NOOP --> ALLOW

    classDef noregrets fill:#ffe,stroke:#a80,color:#000
    class BLOCK,BLOCK2,UNC1,UNC2,ANOM,ALLOW noregrets
```

Only `create`, `update`, `close` and `reopen` reach a write (`engine.py:146-181`); `duplicate`,
`orphan`, `anomaly`, `blocked` and `unconfirmed` are reported and do nothing. `verify` turns the first
four into drift and the last two into `undetermined` (`engine.py:183-190`), so an item the engine *cannot*
decide is never counted as in sync.

### Source of truth — the classification

| Rule | Where |
|---|---|
| The closed-status predicate is a prefix test over the four closure words; the engine reuses it everywhere | `engine.py:8-14` |
| Identity is `[ID] ` title prefix **plus** a hidden `<!-- workable-item: ID \| sha256: HASH -->` footer; the issue number is never the identity | module docstring `engine.py:2`; `FOOTER` `engine.py:9`; `key_of` `engine.py:43-49` |
| One `wi-sync` label plus `status:` and `type:` labels are part of the comparison | `engine.py:10, 21-23`; compared at `:127-130` |
| A leg whose issues cannot be listed plans **only** `unconfirmed`, never a create against an assumed-empty tracker | `engine.py:88-92` |
| Visibility gate: owning-repo, private→public, undetermined all refuse | `visibility.py:38-48` |
| Redaction gate runs per item before the hash is trusted | `engine.py:104-107`; `payload.prepare` in `scripts/issue_sync/payload.py` |
| Duplicate, anomaly, orphan and the capability-gated `unconfirmed`s | `engine.py:111-113, 119-122, 114-137, 140-143` |
| `known_ids` keeps a filtered run (`--only-open` / `--limit`) from reporting other items' issues as orphans | `engine.py:84-87`; the unfiltered set is passed at `cli.py:155-157` |
| Writes only for the four mutating ops, idempotent through the footer, checkpointed per item | `engine.py:146-181`; `store.record` `store.py:64-…`, called at `cli.py:224-229` |
| `verify` splits drift from undetermined | `engine.py:183-190` |

---

## 3. Inbound: the tracker-edit guard that can refuse an `apply`

The DB is the source of truth, so an outbound `apply` overwrites the tracker. A human who edited the
issue first must not lose that text, and the guard that enforces it runs **before** the write, on the same
listing the write will use.

```mermaid
sequenceDiagram
    autonumber
    participant Op as operator
    participant C as issue_sync.cli
    participant G as inbound.apply_guard
    participant P as proposal files
    participant T as tracker

    Op->>C: apply --apply
    C->>C: read the last rendered hash per item (issue_sync_map)
    C->>G: reconcile the tracker against the DB for this leg
    G->>G: classify each differing issue:<br/>db-ahead when the DB moved and the tracker still matches<br/>what the engine last wrote — otherwise tracker-edited
    G->>P: is each tracker-edited text already preserved<br/>as a COMPLETE proposal of THAT text?
    alt a proposal is missing, or it is lossy and --ack-lossy-capture was not given
        G-->>C: [(item, issue)]
        C-->>Op: REFUSED "tracker-edits-not-preserved"<br/>items listed, exit 1<br/>next: run `pull --write`, read it, then apply again
    else every edit is preserved
        G-->>C: []
        C->>T: create / update / close / reopen
        C-->>Op: counts and reason codes, exit 0 or 2
    end

    Op->>C: pull --write (ahead of the next apply)
    C->>T: read the tracker's version of each conflicting issue
    C->>P: write one proposal per conflict, complete-or-absent,<br/>filename carries the text hash, existing file never touched
    C-->>Op: new / kept names, exit 1 while proposals are pending
```

### Source of truth — the inbound half

| Step | Where |
|---|---|
| Record classes: `missing-in-tracker`, `db-ahead`, `tracker-edited` (conflict), `duplicate`, `orphan`, `anomaly` | `inbound.py:136-172` |
| `db-ahead` requires the tracker to still equal what the engine last recorded; anything else fails closed as a conflict | `inbound.py:168-171` (and the docstring at `:137-142`) |
| A conflict proposal preserves the tracker's state, labels, differing fields and full body | `inbound.py:180-193` |
| A proposal is only accepted as existing when it carries the text hash — a reviewer may append notes | `inbound.py:195-204` |
| Writing is complete-or-absent: write aside, fsync, then link, and an existing file is never overwritten | `inbound.py:206-238` |
| The guard is read-only and runs on the same listing as the write | `inbound.py:240-250`; called at `cli.py:208-217` |
| A guard that cannot decide stops the write as `UNDETERMINED` rather than proceeding | `cli.py:210-213` |
| `--ack-lossy-capture` is the only way past a lossy proposal, after reading it | `cli.py:83`; `inbound.py:247` |
| Proposal location: `docs/issues_sync/inbound` beside the config by default | `inbound.py:15`; `cli.py:195, 206` |
| The path may not escape the output directory | `inbound.py:214-216` |

---

## 4. What is refused

- **A write with no recorded operator decision.** `apply` refuses without `--apply`, `mode: apply` *and* an
  `apply_decision` naming a non-empty, git-**tracked** file inside the config's repository (`cli.py:96-103`,
  `:40-60`). A string in a YAML file is not a decision, and the check says so.
- **An unreadable or empty private corpus.** `cannot determine`, exit 2 (`cli.py:114-119`) — an empty corpus
  would otherwise redact nothing while looking like it had.
- **Routing a parent's items to whichever repo happened to be passed.** `--db-repo` is required when the DB
  has parent prefixes (`cli.py:127-129`).
- **Sending an item to a repository that does not own it.** Items of other prefixes are counted and never
  sent (`cli.py:135-157`), and the count is reported even on success (`cli.py:240-243`).
- **Adopting a human's issue that merely starts with an id.** `anomaly`, never adopted, never overwritten
  (`engine.py:119-122`).
- **Writing when the capability is not verified.** `unconfirmed` per item rather than an attempted write
  (`engine.py:73-82, 114-137`).
- **Overwriting a tracker edit before it is preserved** (`cli.py:208-217`).
- **Reading "nothing routed" or "could not list" as "in sync"** (`cli.py:159-161`, `engine.py:88-92`).

**The failure that fails most dangerously** is the one the design deliberately makes loud: an `apply` whose
guard passes but whose tracker edit was *lossy* — text withheld or truncated because it matched the private
corpus. Such a proposal is still a real preservation of what could be preserved, and the only thing standing
between it and an overwrite is `--ack-lossy-capture` being absent (`inbound.py:247`). The safeguard is a flag,
not a proof that the operator read the file; the honest statement is that the guard proves a proposal exists
for that text hash, not that a human understood it.

---

## Rendering verification

- All three blocks were rendered with **`mmdc` (mermaid-cli)** on this host, one block per file, so the
  syntax is proven to parse and produce an SVG rather than asserted to.
- Not verified: how GitHub, GitLab or the repository's own Pandoc-based renderer displays these blocks.
  `UNCONFIRMED` for those targets — only `mmdc` was executed.

```text
blocks extracted: 3
b1: 64 lines, opener='sequenceDiagram'   -> RENDER OK (56 KB svg)
b2: 31 lines, opener='flowchart TD'      -> RENDER OK (46 KB svg)
b3: 26 lines, opener='sequenceDiagram'   -> RENDER OK (37 KB svg)
```

---

## What is deliberately not drawn here

- **The §11.4.296 inbound Issue *import*** (GitHub Issues → workable items): a different mechanism with its
  own gate (`CM-GITHUB-ISSUES-SYNC-EVIDENCE`, a registered deferral) and its own entry point. This document
  draws the §11.4.300 *mirror*; where the two meet, it is the footer-plus-`wi-sync` carve-out, not a shared
  sequence.
- **The DB → Markdown document sync** (`sync_issues_docs.sh`, the `(a)`–`(i)` drift checks): that is
  [lifecycles.md](lifecycles.md) §7.
- **Where the mirror sits in the wider data flow** (report → item → rendered documents → trackers):
  [data_flow.md](data_flow.md) §2, which draws this leg as a single box.
