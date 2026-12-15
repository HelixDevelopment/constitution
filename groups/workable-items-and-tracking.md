# Workable Items And Tracking

### §11.4.15 — Item-status tracking mandate

Every active item tracked in the project's Issues file MUST carry a
`**Status:**` line within five lines of its heading. The status
value is drawn from a closed set:

| State | Meaning |
| --- | --- |
| `Queued` | In backlog, no work has started. Sub-state qualifier `Queued — BLOCKED on <reason>` permitted. |
| `In progress` | Active investigation or coding underway. |
| `Ready for testing` | Source-side fix landed (pre-build / meta-test gates green), waiting for the next deploy cycle. |
| `In testing` | A deploy + cycle is in flight that exercises the fix; live captured-evidence is being collected per §11.4.2 + §11.4.5. |
| `Reopened` | Item failed its runtime test cycle and is back to active work. Carries a reference to the failure-cycle artefact. |
| `Fixed (→ Fixed file)` | Item closed: captured-evidence per §11.4.5 collected, runtime test PASSes, paired meta-test mutation FAILs, item migrated to the Fixed file. |

Status MUST be updated as the item progresses. Every commit that
changes an item's lifecycle state MUST update its Status line in
the same commit.

All three Issues / Issues_Summary / Fixed file types MUST be in
sync at all times (Markdown + HTML + PDF).

**Gate (implemented).** `CM-CLOSURE`
(`scripts/gates/cm_closure.sh`, guide
`docs/scripts/cm_closure.md`, paired §1.1 mutation
`scripts/gates/cm_closure_mutation_test.sh`) walks the open tracker and the
closed tracker and asserts every `**Status:**` value inside the audit window is
a member of THIS anchor's closed set for THAT tracker — the six open values on
the open tracker, the four terminal values on the closed tracker — and that no
terminal Status survives on the open tracker (§11.4.19 atomic closure); an item
heading with no Status in the window is a FAIL because it is un-classifiable.
It carries a control needle (§11.4.201(6)): a synthetic pair with a planted
out-of-set value and a planted terminal-on-open value runs through the SAME
checker first, and if either is not seen the gate reports `BLIND` rather than a
clean reading. Exit codes `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP (no tracker
present — absent subject, never PASS) · `64` usage. Every path and both
vocabularies are consumer DATA with defaults (§11.4.177: tracker names, root and
any §11.4.15 project extension are overridden by
`CM_CLOSURE_ISSUES` / `CM_CLOSURE_FIXED` / `CM_CLOSURE_OPEN_SET` /
`CM_CLOSURE_CLOSED_SET`), so the gate runs out of the box in any project. Paired
mutation plants an out-of-set Status, a terminal-on-open Status and a stripped
Status in scratch trees → gate FAILs.

**Refinement note (2026-10-27).** §11.4.290 refines this table without extending it: an item in `Ready for testing` or `In testing` that carries a scheduled background verification job and a `**Verification:** provisional` line is PROVISIONAL-DONE (counted as done for planning, roadmap and release scope, labelled as such, never called verified); `Reopened` is the automatic outcome of contrary evidence; and the closure value (`Fixed (→ Fixed file)`) means VERIFIED-DONE only.

### §11.4.16 — Item-type tracking mandate

Every active item tracked in the project's Issues file MUST carry a
`**Type:**` line within eight non-blank lines of its heading (the
same window the §11.4.15 Status audit uses). The type value is
drawn from a CLOSED set of three values:

| Type | Meaning |
| --- | --- |
| `Bug` | Product defect / regression / user-visible broken behaviour. The product worked before (or was expected to) and now does NOT for the end user. |
| `Feature` | New capability not previously offered to end users — a new integration, new output, new probe, new bank, new architectural surface. |
| `Task` | Internal workstream — not user-visible. Refactor, infrastructure, documentation, audit, covenant clause, gate, mutation, propagation enforcement, host-session-safety hardening. The largest class by count; the lowest-stakes default when the classification is ambiguous. |

The vocabulary is CLOSED — only `Bug`, `Feature`, `Task`. Any other
value is a violation. When ambiguous, fall back to `Task`.

Type tells the operator WHAT KIND of work an item is — distinct from
severity (HOW URGENT) and status (WHERE IN LIFECYCLE). The three axes
together drive ownership routing, testing strategy, release-note
framing, and changelog classification.

The Issues_Summary file MUST carry the Type column for every active
item. All three file types (Markdown + HTML + PDF) MUST stay in sync
under the same `CM-DOCS-EXPORT-SYNC` discipline as §11.4.12 + §11.4.15.

Pre-build gates `CM-ITEM-TYPE-TRACKING` (scans Issues file for
`**Type:**` presence within the audit window) and
`CM-COVENANT-114-16-PROPAGATION` (anchor presence in every project
CLAUDE.md / AGENTS.md) enforce the mandate. Paired mutations in the
project's meta-test prove neither gate is a bluff gate.

No escape hatch — items that genuinely don't fit MUST be re-classified
as `INFORMATIONAL` and excluded from the active-item set rather than
carry a fabricated Type.

### §11.4.21 — Operator-blocked status + self-resolution exhaustion mandate (User mandate, 2026-05-14)

**Forensic anchor — direct user mandate (verbatim, 2026-05-14):**

> "Add into Issues and Issues_Summary new status: Operator blocked!
> We need another column with details in Issues document with exact
> details on how exactly is operator blocked issue! Before issue
> becomes operator blocked we MUST investigate in-depth all ways on
> how it can be resolved without operator's involvement - by you, or
> by activating any relevant mechanism for the resolution!"

Every project that maintains an Issues / open-work tracker MUST
treat operator dependency as a **last-resort classification**, earned
only after documented exhaustion of self-resolution paths. Routing an
item to the operator without proving the agent + tooling cannot
unblock it themselves is the §11.4 PASS-bluff pattern transplanted
into the planning layer — the work stalls indefinitely while the
agent claims "nothing more I can do."

**1. Status vocabulary extension.** §11.4.15's closed-set of Status
values is extended with a seventh value, `Operator-blocked`. The full
closed-set becomes:

| # | Status value | Meaning |
| --- | --- | --- |
| 1 | `Queued` | Awaiting work to start. |
| 2 | `In progress` | Active agent / developer work. |
| 3 | `Ready for testing` | Source-side fix landed, awaiting verification. |
| 4 | `In testing` | Captured-evidence cycle running. |
| 5 | `Reopened` | Previously closed item resurfaced (regression). |
| 6 | `Operator-blocked` | **NEW.** Cannot proceed without an operator action that the agent + available tooling cannot perform. |
| 7 | `Fixed (→ Fixed.md)` | Closure migration marker per §11.4.15 + §11.4.19. |

**2. Self-resolution exhaustion mandate.** BEFORE classifying any
item as `Operator-blocked`, the agent MUST verifiably exhaust every
self-resolution path applicable to the project:

  - **(a) CLI / ADB / SSH / API access** — can the work be done via
    any access the agent already has? (e.g. `adb shell pm clear`,
    `gh api`, `aws ssm`, `kubectl exec`, `psql`).
  - **(b) Subagent delegation** — can a specialised subagent
    (per §11.4.20) reach further than the primary agent? (e.g.
    `general-purpose` for multi-step probing, `code-reviewer` for
    architectural blockers, `iac-reviewer` for infra access).
  - **(c) Existing tooling** — is there a script / helper / library
    already in the repo that handles this case? (e.g.
    `scripts/testing/<helper>.sh`, project-specific automation).
  - **(d) Captured fallback** — can the blocker be sidestepped with
    a synthetic event, test asset substitution, mock, or
    topology-aware SKIP per §11.4.3? (e.g. simulate the input,
    substitute a stand-in fixture, downgrade to a pre-build gate).
  - **(e) Documentation + research** — per §11.4.8, has the agent
    consulted external sources (official docs, vendor guides,
    open-source codebases, issue trackers) for a self-resolution
    pattern the community has already solved?

Only AFTER each applicable path is **verifiably attempted and
documented as exhausted** is `Operator-blocked` the correct
classification. "I didn't try X because I assumed it wouldn't work"
is a §11.4.6 no-guessing violation AND a §11.4.21 self-resolution
violation.

**3. Operator-Block-Details mandate.** Every `Status:
Operator-blocked` item MUST carry an `**Operator-Block-Details:**`
line within 8 non-blank lines of its heading (mirroring the
§11.4.15 Status placement pattern). The content MUST state ALL of:

  - **WHAT** — the specific concrete action the operator must
    perform (verb + object + target system). Generic "the operator
    must investigate" is forbidden — name the action.
  - **WHY** — the alternatives that were exhausted, enumerated.
    Each exhausted path from §11.4.21.2 above gets a one-line
    statement of what was attempted and why it could not unblock
    the item. "Subagent delegation: tried general-purpose with X
    scope — blocked because Y" is the bar.
  - **UNBLOCK CONDITION** — the observable signal that the operator
    has completed the action (e.g. "operator confirms hardware
    rev-B installed", "operator pastes new API key into
    `scripts/testing/secrets/.foo.env`", "operator force-pushes
    PR #123 merge to upstream"). Without this, the agent cannot
    automatically detect when to re-evaluate.
  - **WHO** — the handle / contact / pointer to the document
    where operator-side details live if questions arise (e.g.
    "operator: @username", "see `docs/operator/<topic>.md`",
    "vendor: support-id 12345"). Operator-blocked without WHO is
    operationally untrackable.

**4. Issues_Summary inclusion as sortable axis.** The auto-generated
`Issues_Summary.md` (per §11.4.12 + §11.4.15) MUST include
`Operator-blocked` as a first-class Status value in the table — the
column header is unchanged but operators can sort / filter on it
deterministically. The summary generator MUST also emit a count
of `Operator-blocked` items in any rollup line / header.

**5. Periodic re-evaluation requirement.** Items in
`Operator-blocked` status MUST be re-evaluated every Nth tag-cycle
(project-defined, recommended every 3rd tag cycle). Operator
dependencies change over time: CI may have been added, hardware may
have been swapped, automation may have matured, vendor APIs may have
unlocked. An item that was correctly Operator-blocked at tag T may
be self-resolvable at tag T+3. Re-evaluation MUST follow the same
§11.4.21.2 exhaustion checklist and document each re-attempt.

**6. Anti-bluff layer.** A fake `Operator-blocked` (classification
applied without exhausting §11.4.21.2 alternatives) is a §11.4
covenant violation at the planning layer — equivalent severity to
a PASS-bluff at the testing layer. The agent's commit message
introducing or maintaining an `Operator-blocked` classification MUST
contain evidence of self-resolution attempts (the explicit
"Attempted: a — exhausted because X; b — exhausted because Y;
c — exhausted because Z" form).

**7. Pre-build gates (recommended, per consuming project):**

  - **`CM-ITEM-OPERATOR-BLOCKED-DETAILS`** — every heading whose
    Status line equals `Operator-blocked` has an
    `**Operator-Block-Details:**` line within 8 non-blank lines.
    Paired mutation strips the details line → gate FAILs.
  - **`CM-OPERATOR-BLOCKED-SELF-RESOLUTION-AUDIT`** — every NEW
    `Operator-blocked` item introduced in a commit carries an
    "Attempted: ..." audit trail (either in the Issues.md entry
    body OR in the commit message). Paired mutation introduces an
    `Operator-blocked` item without the audit trail → gate FAILs.

**Propagation.** This anchor is a §11.4.17-classified **universal**
rule — it composes with §11.4.15 (Status tracking), §11.4.16 (Type
tracking), §11.4.19 (Fixed-document column alignment), §11.4.12
(auto-generated docs sync), §11.4.20 (subagent delegation as a
self-resolution path), §11.4.8 (research-before-implementation as a
self-resolution path), §11.4.6 (no guessing about what the operator
"would have to do"). Propagation gate `CM-COVENANT-114-21-PROPAGATION`
(when implemented per consuming project) enforces the anchor's
presence in every CLAUDE.md / AGENTS.md across the parent + every
owned submodule + every dependency.

**No escape hatch.** Items that legitimately need operator
intervention are real and unavoidable — hardware swaps, vendor
contracts, physical-world inputs, account credentials, irreversible
business decisions. But the classification must be **earned** via
documented exhaustion. An `Operator-blocked` heading without an
audit trail of self-resolution attempts is a §11.4 release blocker
regardless of context.

---

### §11.4.33 — Type-aware closure-status vocabulary (User mandate, 2026-05-15)

**Forensic anchor — direct user mandate (verbatim, 2026-05-15):**

> "make sure we use proper wording for the workable item completion
> status in Issues, Issues_Summary and Fixed docs: - Fixed -> into
> the proper wording depending on the workable item type (task,
> feature, and so on) - for example: Fixed, Implemented, Completed.
> Add this important detail in our root Constitution, CLAUDE.MD and
> AGENTS.MD so it is ALWAYS respected and followed!"

**Classification:** §11.4.17-classified **universal** — naming
discipline applies to every project that tracks work items by type.
Bug closures aren't "implemented", feature deliveries aren't "fixed",
and infrastructure refactors aren't either. Type-mismatched closure
vocabulary is a quiet but persistent semantic-drift bluff at the
documentation layer — it makes greppable releases lie about what
shipped.

**The mandate.** §11.4.15 defined the lifecycle Status closed-set
including the closure terminal value `Fixed (→ Fixed.md)`. §11.4.16
defined the Type closed-set `{Bug | Feature | Task}`. §11.4.33
binds the two: the closure terminal value MUST agree with the item
Type, drawn from this 3-element closed map:

| Item `**Type:**` | Closure `**Status:**` value |
| --- | --- |
| `Bug` | `Fixed (→ Fixed.md)` |
| `Feature` | `Implemented (→ Fixed.md)` |
| `Task` | `Completed (→ Fixed.md)` |

The `(→ Fixed.md)` suffix is preserved across all three so the
existing migration-discipline tooling (Issues.md → Fixed.md atomic
move per §11.4.19) continues to work without per-Type branching.
Generators (`generate_issues_summary.sh`, `generate_fixed_summary.sh`,
status-counter helpers, the §11.4.23 colorizer) MUST treat the three
terminal values as semantically equivalent (all map to "closed,
positive evidence captured") while preserving the literal in the
emitted document.

**No escape hatch.** Closing a `Feature` with `Fixed (→ Fixed.md)`
or a `Task` with `Implemented (→ Fixed.md)` is a §11.4.33 violation.
Pre-build gate (recommended, per consuming project) `CM-CLOSURE-
VOCAB-TYPE-AWARE` walks every Fixed.md heading + every Issues.md
heading whose `**Status:**` is one of the three terminal values, and
asserts the Status value matches the item's `**Type:**` per the
table. Paired mutation flips a Bug entry's status from
`Fixed (→ Fixed.md)` to `Implemented (→ Fixed.md)` → gate FAILs.

**Propagation.** Composes with §11.4.15 (item-status tracking),
§11.4.16 (item-type tracking), §11.4.19 (Fixed-document column
alignment), §11.4.23 (colorisation — the closed-state palette
applies regardless of which of the three terminal words is used).

**Refinement note (2026-10-27).** §11.4.290 adds a labelled planning state below this closure vocabulary without touching it: the closure values above (Fixed / Implemented / Completed, plus Obsolete) remain the VERIFIED-DONE state and keep their evidence requirements unchanged; an item counted done for planning on the strength of a scheduled background verification job is PROVISIONAL-DONE, is carried by `Ready for testing` / `In testing` plus a `**Verification:** provisional` line, and is never written into the Fixed file.

---

### §11.4.34 — Reopened-source attribution mandate (User mandate, 2026-05-15)

**Forensic anchor — direct user mandate (verbatim, 2026-05-15):**

> "when we reopen some workable item (bug, task or feature) we MUST
> HAVE details on who did reopened this and why (- Reopened status
> needs: by who, AI or User + details in main Issues doc.). For
> example, reopened by AI or reopened by real User, why - test
> failed, manual testing detected problem, etc. Adapt our docs for
> this - Issues, Isssues_SUmmary and Fixed."

**Classification:** §11.4.17-classified **universal** — every
project that uses §11.4.15's `Reopened` lifecycle value benefits
from knowing the reopen source + cause. Without this, reopen-thrash
patterns (the same item bouncing between Fixed and Reopened across
cycles) cannot be diagnosed, and the §11.4.7 demotion-evidence rule
loses its forensic counterparty (you cannot evaluate whether a
reopen was operator-side observation or agent-side over-restoration
without provenance).

**The mandate.** Every Issues.md (or equivalent project tracker)
heading whose `**Status:**` value is `Reopened` MUST carry, within
8 non-blank lines of the heading, a `**Reopened-Details:**` line
that captures four sub-facts:

- **By:** `AI` or `User` (the source-of-truth observer who flipped
  the status). `AI` covers in-loop reopens (test failure, gate
  regression, captured-evidence retrospect). `User` covers operator-
  side observations (manual testing, end-user report, design
  reconsideration).
- **On:** ISO date (`YYYY-MM-DD`).
- **Reason:** one-line cause classification — chosen from a closed
  vocabulary `{ test-failed | manual-testing-detected |
  captured-evidence-contradicts | end-user-report |
  cycle-re-discovered | design-reconsidered }`. Other values are
  permitted with explicit `Reason: <free text>` annotation but the
  closed list MUST be tried first.
- **Evidence:** path to or short description of the captured
  artefact that justifies the reopen — log file, recording, gate
  failure ID, operator quote, etc. Reopens without evidence are
  §11.4.6 / §11.4.7 violations: the reopen IS a demotion-from-Fixed
  classification change, and demotion requires positive evidence
  captured under the conditions that re-exposed the defect.

The Issues_Summary.md (or equivalent) Status column MUST distinguish
the four `Reopened` sub-states by source so a sweep query for
"reopens by AI in the last 30 days" is mechanically possible.
Suggested column rendering: `Reopened (AI: test-failed)` vs
`Reopened (User: manual-testing)`.

**No escape hatch.** A `Reopened` entry without
`**Reopened-Details:**` is a §11.4.34 violation. Pre-build gate
(recommended, per consuming project) `CM-ITEM-REOPENED-DETAILS`
mirrors `CM-ITEM-OPERATOR-BLOCKED-DETAILS` (Phase 39.AT pattern):
walks every actionable heading, scans 8 non-blank lines for a
`**Status:** Reopened` line, then continues scanning for
`**Reopened-Details:**`. Missing details line emits WARN initially,
hardens to FAIL once backlog is fully populated.

**Propagation.** Composes with §11.4.6 (no-guessing — the Reason
must be drawn from the closed vocabulary or explicitly annotated;
no `likely/probably/maybe` causes), §11.4.7 (demotion-evidence —
reopen IS a demotion from Fixed), §11.4.15 (item-status tracking —
extends the `Reopened` value's discipline), §11.4.21 (Operator-
blocked discipline — same audit-line pattern with the same gate
shape).

**Refinement note (2026-11-03).** §11.4.294 adds, for a reopen caused by a regressed reproduction, the `Reproduction-Regress:` and `Investigation-Regress:` lines next to `Reopened-Details` and resets the item's reproduction and investigation states in the same transaction; the reopen reasons and the attribution rules above are unchanged.

---

### §11.4.54 — ATM-NNN ticket identifier mandate (User mandate, 2026-05-19)

**Forensic anchor — verbatim user mandate (2026-05-19):**

> "Every workable item in Issues.md / Issues_Summary.md / Fixed.md /
> Fixed_Summary.md MUST carry a stable, unique, auto-incremental
> ATM-NNN ticket identifier. ATM- prefix, monotonic, never
> renumbered, append-only — once assigned to an item it stays bound
> to that item for the lifetime of the project across every reopen,
> migration, or rename."

**Why this anchor exists.** §11.4.15 + §11.4.16 + §11.4.19 + §11.4.33
established the lifecycle vocabulary for tracked items, but the
items themselves were identified only by §-letter or Fix-# — both of
which are **unstable across migrations**. §-letter is heading-local;
when an item moves from Issues.md to Fixed.md the §-letter may be
reused for a different item. Fix-# is only assigned on closure for
items that touched source code; tasks / features / pure-doc items
have no stable identifier at all. Cross-references between commits,
test logs, captured-evidence artifacts, Reopens.md history (§11.4.55),
README.md doc-link rows (§11.4.57), and external systems
(Firebase Crashlytics Issue-IDs, Atlassian-style tracker rows) all
need an identifier that is **monotonic, stable, and project-wide
unique**. §11.4.54 closes that gap.

**Operative rule.** Every workable item in `docs/Issues.md` AND
`docs/Fixed.md` MUST carry a `[ATM-NNN]` ticket identifier in its
heading, in the form `## §X.Y. [ATM-NNN] <title>` (or `### §X.Y.`
for nested items). NNN is a positive integer, zero-padded to at
least 3 digits (`ATM-001`, `ATM-042`, `ATM-127`, …). Identifiers are
allocated by a **canonical helper script** (`scripts/testing/
assign_atm_ticket_ids.sh`) that maintains an append-only state file
(`scripts/testing/.atm_ticket_state.json`). Once assigned to an
item, an ATM-NNN MUST NEVER be:

1. **Renumbered** — the bind is permanent.
2. **Reused** for a different item even if the original item is
   force-deleted (the helper's state file detects collisions).
3. **Decremented** — counter is monotonic-only.
4. **Skipped intentionally** — gaps are forbidden in the assignment
   sequence (gaps indicate state-file corruption and trigger gate
   FAIL).

**State file format.** `scripts/testing/.atm_ticket_state.json` is a
JSON-lines file with one record per allocated ID:

```
{"atm_id": "ATM-001", "heading_hash": "<sha256 of normalized heading>",
 "type": "Bug|Feature|Task", "current_location": "Issues|Fixed",
 "current_status": "<lifecycle value>", "reopens_count": <int>,
 "created_at": "<ISO 8601 UTC>", "last_modified": "<ISO 8601 UTC>"}
```

The `heading_hash` is the canonical binding key — when the helper
scans Issues.md / Fixed.md, it computes the normalized hash of each
heading and looks up an existing ATM-NNN before allocating a new
one. This protects against accidental renumbering on heading
reflows / wording edits (the hash MUST stay stable; if the heading
text changes substantially, the state file's `heading_hash` field
is updated in place via an explicit migration command, NOT auto-
rebound).

**Summary-table column.** `docs/Issues_Summary.md` and
`docs/Fixed_Summary.md` MUST carry a leftmost `ATM ID` column
showing the identifier. Generators (`generate_issues_summary.sh`,
`generate_fixed_summary.sh`) MUST emit this column as the first
data column so operators / agents can sort + filter on it.

**Composition:**

- §11.4.15 (Status), §11.4.16 (Type), §11.4.19 (column-alignment
  Issues↔Fixed), §11.4.33 (type-aware closure terminal values).
  All four pre-existing mandates compose with §11.4.54 — the
  ATM-NNN is the new universal join key.
- §11.4.12 + §11.4.53 (Issues_Summary + Fixed_Summary regen on
  source changes) — the helper MUST be invoked from
  `sync_issues_docs.sh` so newly added items receive ATM-NNN
  identifiers before summary regeneration.
- §11.4.55 (Reopens-history per-item docs) — the per-item Reopens.md
  lives at `docs/issues/<ATM-NNN>/Reopens.md`.
- §11.4.57 (README.md doc-link section) — every Issues / Fixed item
  may be linked by ATM-NNN in external references.
- §11.4.44 (revision header) — applies to the state file's audit
  log if one is maintained.

**EXTENSION (2026-10-08) — per-project ticket-id key.** Extend, never restate (§11.4.227): the ticket-id KEY is per-project DATA, not the literal `ATM`. The spelling `ATM-NNN` in this corpus (the `[ATM-NNN]` heading token, the `[PROTECTED-SPEC: ATM-NNN]` tag, the three gate contracts `CM-ATM-TICKET-IDS-COMPLETE` / `CM-ATM-TICKET-IDS-UNIQUE` / `CM-ATM-TICKET-IDS-MONOTONIC`, the state-file field `atm_id`) is the constitution's canonical NOTATION and the legacy key of the project that originated the rule; read it as `<KEY>-NNN`, where `<KEY>` is the consuming project's own declared key (`ATM` remains the default notation). Concrete historical ids (for example `ATM-627`, `ATM-1117`) are NOT rewritten. A register's key MUST be DECLARED as consumer data (the `id_prefix` key already carried by the reporting/feature config, §11.4.202/§11.4.213, passed to `workable-items add --prefix`) and then used consistently: monotonic, unique, never renumbered, no gaps are per key; the engine's derived default (key from the §11.4.151 release prefix via `defaultKeyPrefix()` in `scripts/workable-items/cmd/workable-items/prefix.go`, last resort `WIT`) only BOOTSTRAPS a key and depends on the clone directory name and `HELIX_RELEASE_PREFIX`, so it is NOT a stable register key by itself. Switching a live register to a new key is a §11.4.66 operator decision that preserves every existing id. MEASURED ENGINE FACTS (WF26 independent review, 2026-10-08, `specs/001-full-project-audit-remediation/evidence/wp07/constitution-0108/` and its reproduction log `specs/001-full-project-audit-remediation/evidence/wp07/constitution-0108/fix-r2-exp6-reproduction.txt` — a file of the CONSUMER repository evidence pack, tracked with the consumer change and NOT part of this submodule tree, so the path resolves only in that consumer checkout; every figure below was RE-MEASURED first-hand 2026-10-12 with an id-level dump): the happy path is key-generic (with no `--prefix`, in a clone directory named `catalogizer`, the derived default `CAT` minted `CAT-001..003`; in a directory named `other-proj` it was `OTH`), and the heading parser accepts `^## [A-Z]{3}-[0-9A-Za-z]+` (`parse.go:21`) and the bracket form `\[[A-Z]{2,}-\d+\]` (`parse.go:32`); BUT the engine does NOT enforce a key grammar at mint or validate time: `add --prefix` minted `cat-001`, `CATS-001`, `C1T-001` and `AB-001`; `validate` reported "OK - 7 items" across 5 different keys (`CAT`, `cat`, `CATS`, `C1T`, `AB`); and a db to markdown to db round trip silently dropped 2 of the 7 items (`cat-001`, `CATS-001`), ending with 5 items and `validate` again reporting OK. These are OWED engine work (mint/validate-time key-grammar validation plus one-key-per-register validation), tracked per §11.4.197, not done here and not claimed fixed. The legacy NAMES `atm_id`, `new_atm_id`, `head_atm_id` (DB columns, Go fields, state-file field) and the `ATM-DERIVED-<hash>` legacy-import marker are NOT renamed: measured 2026-10-08, `atm_id` occurs in 67 Go files (20 non-test) under `scripts/workable-items` (68 with `AtmID`/`atmID`; 70 files of any type), and a rename (for example to `ticket_id`) needs a schema migration plus a compatibility view, so it is OWED engine work too. Whether the engine's mechanical last-resort key should be `ATM` instead of `WIT` is an owner decision (UNCONFIRMED). This EXTENSION spells out the three existing gate names in full and introduces no new CM-* token (ledger unimplemented count measured before and after the change, identical; see the evidence pack). PROVENANCE (§11.4.26 step 2, stated truthfully): the owner approved, in an interactive question on 2026-10-08 (relayed, not verbatim; recorded in the audit-remediation memory file `project_owner_decisions_2026_10_07.md`), that the agent commits this change set to the constitution repository fast-forward only; the decision ledger entry ODG-11 still records that the constitution wording needs separate approval, so the WORDING of this EXTENSION is PENDING the independent review and owner sight.

**Pre-build gates:**

- `CM-ATM-TICKET-IDS-COMPLETE` — every workable-item heading in
  Issues.md AND Fixed.md MUST carry an `[ATM-NNN]` token matching
  `\[<KEY>-[0-9]{3,}\]` (`<KEY>` = the register's declared key; `ATM` by default notation, see the 2026-10-08 EXTENSION above). Headings without one FAIL the gate.
- `CM-ATM-TICKET-IDS-UNIQUE` — no two items share an ATM-NNN. The
  state file's record count MUST equal the union of Issues.md +
  Fixed.md `[ATM-NNN]` occurrences (no orphan IDs, no duplicates).
- `CM-ATM-TICKET-IDS-MONOTONIC` — the maximum ATM-NNN in the state
  file MUST equal `record_count` (no gaps).
- `CM-COVENANT-114-54-PROPAGATION` — anchor literal `§11.4.54`
  present across canonical files (`constitution/Constitution.md`,
  `constitution/CLAUDE.md`, `constitution/AGENTS.md`, parent
  consumer's `CLAUDE.md` + `AGENTS.md`).

**Paired mutations (per §1.1):**

- Remove `[ATM-NNN]` from one Issues.md heading →
  `CM-ATM-TICKET-IDS-COMPLETE` FAILs.
- Duplicate an ATM-NNN in the state file →
  `CM-ATM-TICKET-IDS-UNIQUE` FAILs.
- Delete ATM-NNN=2 from a 5-record state file →
  `CM-ATM-TICKET-IDS-MONOTONIC` FAILs (gap at 2).
- Strip `§11.4.54` literal from `constitution/CLAUDE.md` →
  `CM-COVENANT-114-54-PROPAGATION` FAILs.

**No escape hatch.** No `--skip-atm-assignment`, `--renumber`, or
`--no-atm-id-required` flag exists. The discipline exists because
unstable item identity is the exact failure mode that produces
"the test was passing last week, what changed?" sessions where the
operator cannot tell whether a given item is the same one tracked
before or a coincidentally similarly-named successor.

**Classification:** universal (per §11.4.17). Applies to every
project consuming the constitution submodule that maintains an
Issues / Fixed split (cf. §11.4.53 scoping). Projects that do not
maintain such a split are NOT_APPLICABLE.

---

### §11.4.55 — Reopens-history tracking + per-item Reopens.md doc (User mandate, 2026-05-19)

**Forensic anchor — verbatim user mandate (2026-05-19):**

> "Add a Reopens-count column to Issues / Issues_Summary / Fixed /
> Fixed_Summary. For any item whose reopens-count > 0, create
> docs/issues/ATM-NNN/Reopens.md (+ HTML + PDF) with comprehensive
> reopen history + Fixed cycles. Each reopen MUST include By
> (AI / User), On (date), Reason, Evidence, and each Fixed-marking
> with its reasoning chain."

**Why this anchor exists.** §11.4.34 mandated that Reopened status
carry a `**Reopened-Details:**` block — but that block lives in
the **current** Issues.md heading and is overwritten on the next
state change. A complete reopen / fix-cycle audit trail across the
lifetime of an item was not previously canonical. §11.4.55 makes
the full history first-class: every item that has been reopened
at least once gets a dedicated `Reopens.md` companion doc capturing
the entire chronological timeline — every reopen, every closure,
every reasoning chain — so an operator / agent investigating "why
was this reopened five times" has a single, authoritative source
to read.

**Operative rule.** Every workable item with `reopens_count > 0`
MUST have a companion document at `docs/issues/ATM-NNN/Reopens.md`
(plus its HTML + PDF exports per §11.4.44 + §11.4.53 sync
discipline). The document MUST contain:

1. **Revision header** per §11.4.44 (`Revision` integer +
   `Last modified` ISO 8601 UTC).
2. **Item identification** — `ATM ID`, `Title`, `Type`, `Current
   Status`, `Current Location` (Issues.md / Fixed.md), link back
   to the live heading.
3. **Cycle counters** — `Total reopens`, `Total fixed cycles`
   (items can reopen multiple times, each followed by a re-closure).
4. **Chronological timeline** — one entry per state-change event,
   each entry capturing:
   - **By:** `AI` or `User` (per §11.4.34 source attribution).
   - **On:** ISO date.
   - **Event:** `Opened` | `Reopened` | `Fixed` | `Implemented` |
     `Completed`.
   - **Reason:** the closed-vocabulary value from §11.4.34
     (`test-failed` / `manual-testing-detected` /
     `captured-evidence-contradicts` / `end-user-report` /
     `cycle-re-discovered` / `design-reconsidered`) for reopens;
     captured-evidence summary for closures.
   - **Evidence:** path to or short description of captured
     artefact (test log path, recording path, sink-probe report,
     operator quote).
   - **Outcome:** what the next state transition was.
5. **Reasoning chain for each closure** — for every `Fixed` /
   `Implemented` / `Completed` event, the reasoning chain that
   justified marking it closed (root-cause analysis link,
   captured-evidence under same-conditions per §11.4.7, gate /
   mutation pair that defends against regression).
6. **Most-recent state-change pointer** — explicit cross-reference
   to the current Issues.md / Fixed.md heading.

**Summary-table column.** Issues_Summary.md and Fixed_Summary.md
MUST carry a `Reopens` column showing the integer count. When the
count > 0 the cell MUST be a hyperlink to
`docs/issues/<ATM-NNN>/Reopens.md`. Generators emit the column;
the colorizer (§11.4.23) MAY apply a visual cue when reopens > 2
(repeated-reopen signal — investigate before closing again).

**Composition:**

- §11.4.34 (Reopened-Details on current heading) is the
  **per-event** capture; §11.4.55 is the **per-item history**
  aggregation. Both layers MUST be in sync — the state-machine
  helper updates Reopens.md on every Reopened-Details parse.
- §11.4.54 (ATM-NNN) provides the stable identifier so the per-
  item doc has a permanent path even after Issues→Fixed migration.
- §11.4.44 (revision header) applies to every Reopens.md.
- §11.4.45 (Status.md per-integration) — the per-item Reopens.md
  is the item-scoped analogue of the integration-scoped Status.md.
- §11.4.53 (Fixed_Summary parity) — Reopens column appears on
  BOTH summary tables symmetrically.

**Pre-build gates:**

- `CM-REOPENS-DOC-EXISTS-WHEN-COUNT-GT-ZERO` — for every state-file
  record with `reopens_count > 0`, `docs/issues/<ATM-NNN>/
  Reopens.md` MUST exist (+ HTML + PDF). Missing doc FAILs.
- `CM-REOPENS-DOC-REVISION-HEADER` — every Reopens.md carries the
  §11.4.44 revision header.
- `CM-REOPENS-COL-IN-SUMMARIES` — both Issues_Summary.md and
  Fixed_Summary.md carry a `Reopens` column.
- `CM-COVENANT-114-55-PROPAGATION` — anchor literal `§11.4.55`
  across canonical files.

**Paired mutations (per §1.1):**

- Delete `docs/issues/ATM-NNN/Reopens.md` for an item with
  `reopens_count=2` → `CM-REOPENS-DOC-EXISTS-WHEN-COUNT-GT-ZERO`
  FAILs.
- Strip revision header from a Reopens.md →
  `CM-REOPENS-DOC-REVISION-HEADER` FAILs.
- Remove `Reopens` column from Issues_Summary.md table header →
  `CM-REOPENS-COL-IN-SUMMARIES` FAILs.
- Strip `§11.4.55` literal from `constitution/CLAUDE.md` →
  `CM-COVENANT-114-55-PROPAGATION` FAILs.

**No escape hatch.** No `--skip-reopens-doc`, `--collapse-history`,
`--reopens-not-applicable` flag. The discipline exists because
loss of reopen history is the exact failure mode that produces
"why does this keep happening" sessions with no auditable answer.

**Classification:** universal (per §11.4.17). Applies wherever
§11.4.34 applies (every project tracking Reopened status).

---

### §11.4.90 — Obsolete status + per-item obsolescence audit mandate (User mandate, 2026-05-27)

**Forensic anchor — verbatim user mandate (2026-05-27):**

> "Regarding the Critical Bug No 6 - Albums cover etc. - Now it seems obsolete after latest request for new behavior when audio and video content is being played. If we do not have Obsolete as an option / status for the ticket in its resolving, we should intoroduce this now and mark obsolete tickets with some light gray background or somthing that will indicate that item is no longer valid. Maybe text - the description to be strikethrough styled as well! Once all this is done please review all existing open or resolved workable items (fixed as well) if they are obsolete - not valid any more. ... There MUST NOT be any mistake! No bluff is allowed of any kind!"

The §11.4.15 Status closed-set is extended with a 4th terminal value `Obsolete (→ Fixed.md)` matching the existing 3-element §11.4.33 closure-vocabulary table (`Bug → Fixed`, `Feature → Implemented`, `Task → Completed`). The `Obsolete` value applies regardless of Type when the workable item is **no longer valid** because: (a) the underlying behaviour the item described has been superseded by a later operator mandate / design pivot (canonical example: Bug #6 Albums cover, superseded by §JU + the 2026-05-27 secondary-display video-playback redesign), (b) the affected feature was REMOVED from the product, (c) the item was duplicated and the canonical entry resolved it, (d) the item was filed against a hardware/topology variant we no longer support.

**Mandatory obsolescence audit metadata** — every `Obsolete (→ Fixed.md)` heading MUST carry, within 8 non-blank lines of the heading, an `**Obsolete-Details:**` line capturing four sub-facts (mirroring §11.4.21 + §11.4.34 audit-line patterns):

- **Since:** ISO date (`YYYY-MM-DD`).
- **Reason:** one-line cause from the closed vocabulary `{ superseded-by-design-change | superseded-by-later-mandate | feature-removed | duplicate-of | unsupported-topology | not-reproducible }`. (`not-reproducible` = a reported defect that does NOT reproduce on the canonical tree / baseline — an environment / isolated-worktree artifact (PATH / shell / missing-checkout), not a real product defect; the triple-check evidence MUST capture the canonical-tree non-reproduction, per §11.4.6 no-guessing + §11.4.7 demotion-evidence.)
- **Superseding-item:** §-letter reference or User-mandate verbatim quote anchor citing the work that obsoleted it.
- **Triple-check evidence:** path to captured evidence (git log, code grep, runtime behaviour) confirming the item is genuinely no longer valid. Per operator mandate "There MUST NOT be any mistake" — bare assertion is forbidden; positive captured evidence per §11.4.6 is mandatory.

**Visual treatment** — the §11.4.23 colorizer MUST style `Obsolete` cells with `cell-status-obsolete` class: light-gray background `#E0E0E0` + strikethrough text on the row's description cell. Operator mandate verbatim: "mark obsolete tickets with some light gray background or somthing that will indicate that item is no longer valid. Maybe text - the description to be strikethrough styled as well".

**Audit cadence** — at every release-gate sweep (per §11.4.40), the conductor MUST re-evaluate every non-terminal Issues.md item AND every Fixed.md item for obsolescence per the closed-set Reason vocabulary above. New obsolescence findings produce `Obsolete (→ Fixed.md)` migrations atomic per §11.4.19. Triple-check is non-negotiable: each obsolescence claim cites (i) the superseding mandate, (ii) code-state grep confirming the obsoleted behaviour is gone, (iii) runtime/test evidence confirming no test still exercises the obsoleted path.

Pre-build gates `CM-COVENANT-114-90-PROPAGATION` (anchor literal across canonical files) + `CM-ITEM-OBSOLETE-DETAILS` (every `Obsolete` heading carries `**Obsolete-Details:**` line within 8 lines) + `CM-OBSOLETE-COLORIZER-WIRED` (§11.4.23 colorizer emits `cell-status-obsolete` class on the right cells + the CSS file defines the class). Paired §1.1 mutations strip the anchor literal / delete an Obsolete-Details line / strip the colorizer class — every mutation FAILs its gate.

**Composes with** §11.4.15 (item-status closed-set extension), §11.4.16 (Type tracking unchanged — Obsolete is orthogonal to Type), §11.4.19 (Fixed-document column-alignment — Obsolete migrates to Fixed.md just like Fixed/Implemented/Completed), §11.4.21 (Operator-blocked details-line pattern — Obsolete-Details mirrors), §11.4.23 (visual cue + grouping — adds `cell-status-obsolete`), §11.4.33 (closure vocabulary — Obsolete is the 4th terminal value), §11.4.34 (Reopened-source pattern — Obsolete uses analogous audit line), §11.4.40 (release-gate sweep — audit cadence trigger), §11.4.42 (iteration discipline — obsolescence audit is a routine cycle step), §11.4.66 (interactive clarification — surface ambiguous obsolescence to operator), §11.4.71 (pre-push fetch — re-check obsolescence post-fetch).

**Canonical authority:** this Constitution.md §11.4.90 in the HelixConstitution submodule.

**Non-compliance is a release blocker.** Marking a still-valid item Obsolete is a §11.4 PASS-bluff at the planning layer. Marking a genuinely-obsolete item with a non-terminal Status is documentation drift. No escape hatch — every obsolescence finding follows the triple-check evidence rule above.

---

### §11.4.91 — Summary-doc clarity mandate (User mandate, 2026-05-27)

**Forensic anchor — verbatim user mandate (2026-05-27):**

> "We see in Summary docs - Issues_Summary some not clear one line descriptions - like for example: 'Composes with'. For each workable item in any variant of documentation - long or short descriptions - we MUST HAVE clearly understandable meaning of particular entry of the document! Re-evaluate all of them, fix the descriptions (especially one liners) and make sure that every team member can clearly understand what that particular or any particular workable item from the list is exactly about! There cannot be misunderstanding or unclearity of any kind and no bluff allowed!"

Every short-form summary entry (Issues_Summary.md, Fixed_Summary.md, README.md doc-link section, Status_Summary.md page 1 + 2, every other one-liner derived from a long-form tracker entry) MUST contain a description that is **self-contained + meaningfully informative** about WHAT the item is, not a fragment of the long-form body. Specifically forbidden one-liner anti-patterns:

- **Section labels** as descriptions: `Composes with`, `Closure criteria`, `Fix direction`, `Forensic anchor`, `Reopened-Details`, `Operator-Block-Details`, `Obsolete-Details`, `Summary`, `Status`, `Type`, `Severity`, etc. — these are section *labels* inside the long-form entry, NEVER appropriate as the one-liner description.
- **Bare numeric / categorical fragments**: `Critical`, `High`, `Medium`, `Low`, `Bug`, `Feature`, `Task`, `Fixed`, standalone — these are metadata column values, not descriptions.
- **Generic restatements of Status**: `In progress`, `Queued`, `Reopened`, `Operator-blocked`, `Fixed`, standalone — again metadata column values.
- **Section-marker echoes**: anything matching `^[A-Z][a-z]+ (with|by|on|in|to|for):?$` patterns where the right-hand side is empty.
- **§-letter alone**: `§KB`, `§EU`, etc. — the section letter is the identifier, not the description.

**Required one-liner shape** — every summary entry's description column MUST contain a complete clause (≥ 6 words OR ≥ 40 characters, whichever is longer) that names the SUBJECT (component / app / behaviour / defect class) + the PROBLEM or GOAL (what's broken / what's being added / what's being audited). Example transformations:

- Bad: "Composes with"
- Good: "MPV fork comprehensive secondary-display playback + interaction-pattern + chaos test suite (§KB-2)"

- Bad: "Critical"
- Good: "HDMI audio total loss with 'command error 1' on D3 post-reflash (Tier 1/2/3 source-side fixes landed, REQUIRES_REBUILD validation pending)"

- Bad: "§JU"
- Good: "Presenter 2nd-display behaviour simplification + wake-on-play + notification dim toggle (umbrella, REQUIRES_REBUILD pending validation)"

**Generator-level enforcement** — `generate_issues_summary.sh` + `generate_fixed_summary.sh` + `update_readme_doc_links.sh` + `generate_status_summary.sh` MUST extract the one-liner from the **H1/H2 heading line** of the source long-form entry (which already encodes the subject + context per §11.4.15 + §11.4.16 + §11.4.54 ATM-NNN convention), NEVER from arbitrary downstream text. The generators MUST refuse to emit a row whose description matches any of the forbidden anti-patterns above — emitting `(MISSING DESCRIPTION — fix source heading)` placeholder instead, with the offending row visually highlighted.

**Pre-build gate `CM-SUMMARY-CLARITY-DESCRIPTIONS`** scans every `*_Summary.md` for the forbidden anti-patterns above; any match FAILs the gate. Paired §1.1 mutation injects "Composes with" into a Summary cell → gate FAILs.

**Audit cadence** — at every release-gate sweep (§11.4.40 + §11.4.42 step 4), re-evaluate every summary row for clarity. Operator-facing exports (HTML + PDF) MUST never ship with an anti-pattern row.

**Composes with** §11.4.12 (Issues_Summary sync — clarity is a property of the generated row), §11.4.19 (Fixed-document column alignment — clarity applies symmetrically), §11.4.23 (colorizer — anti-pattern rows highlighted), §11.4.44 (revision header — generator updates revision on clarity regeneration), §11.4.53 (Fixed_Summary parity), §11.4.56 (Status_Summary two-audience format — page 1 audience MUST get the clearest descriptions), §11.4.57 (README doc-link rows — same anti-pattern rule), §11.4.59 (README always-sync), §11.4.60 (composite docs always-sync), §11.4.65 (universal MD export), §11.4.74 (mechanical enforcement — pre-commit hook for summary clarity).

**Canonical authority:** this Constitution.md §11.4.91 in the HelixConstitution submodule.

**Non-compliance is a release blocker.** A summary row whose description is an anti-pattern fragment is severity-equivalent to a §11.4 PASS-bluff at the documentation layer — it implies the item is documented when it is not. No escape hatch.

---

### §11.4.92 — Multi-pass change-evaluation discipline (User mandate, 2026-05-27)

**Forensic anchor — verbatim user mandate (2026-05-27):**

> "Every change to the project or codebase we do MUST BE evaluated in several passes and in in-depth analisys for potential new issues or problems it can introduce! We MUST BE sure that: change nothing breaks, we do validate and verify this in codebase and through comporehensive deep research, that no new issues or problems of any kind is bringing and that main task is achieved with particular change with no bluff of any kind! After we do change or set of changes this mandatory steps MUST BE taken! Then, and only then, when we have validate and verified codebase and perfromed full analisys and taken into the account all existing knowledge(s) and information sources and confirmed all points we have mentioned now, then this can be accepted as change that is going to be commited, pushed, tested, relased and so on! Write as many as required additional documentation and notes abouth our codebase, the system, or the changes so we can achieve this goals!"

Every non-trivial change to the project codebase MUST pass a multi-pass evaluation BEFORE the change is accepted as commit-ready. The discipline expands §11.4.4 (test-interrupt-on-discovery) + §11.4.8 (deep-web-research) + §11.4.43 (TDD-fix) + §11.4.50 (deterministic consistency) + §11.4.82 (Phase 1 forensic before any speculative patch) into an explicit pre-commit evaluation pipeline.

**The 5-pass evaluation contract (mandatory, ALL passes must hold):**

**Pass 1 — Main-task verification.** The change achieves the stated main task. Captured-evidence per §11.4.5 / §11.4.69 demonstrates the user-visible behaviour now works AS INTENDED. NO inferred / NO assumed / NO "should work" — only captured evidence.

**Pass 2 — Regression-blast-radius analysis.** Every file the change touches AND every file that imports / sources / references the changed file is enumerated. For each, the agent demonstrates (via grep / dependency-graph / actual test run) that the change does not break the existing contract. Examples: function signature changes → audit every caller; HAL config change → audit every test consuming the config; gate addition → audit every paired meta-test mutation. Captured evidence per §11.4.5.

**Pass 3 — Cross-feature interaction analysis.** Beyond direct-dependency blast radius, the change is evaluated against parallel features that share state, timing, hardware, or shell environment. Examples: audio HAL change → check video routing (Fix #88 SurfaceView Z-order timing); WiFi roaming change → check BT A2DP coex (Fix #70); test-script addition → check §11.4.84 working-tree quiescence + §11.4.89 background-test discipline. Captured evidence per §11.4.5.

**Pass 4 — Deep-research validation.** Per §11.4.8, the chosen approach is verified against external state-of-the-art (official docs, vendor guides, open-source codebases, kernel mailing list, AOSP gerrit, GitHub issues). Either the change cites an external precedent OR the literal "NO external solution found — original work" is recorded. CodeGraph queries per §11.4.78 + §11.4.79 surface intra-codebase precedents.

**Pass 5 — Anti-bluff confirmation.** Per §11.4 / §11.4.1 / §11.4.6 / §11.4.27 / §11.4.50 / §11.4.52 / §11.4.69 / §11.4.83 the change is verified to NOT introduce any new bluff surface — no metadata-only PASS, no config-only PASS, no script-bug FAIL-bluff, no "tests pass but feature doesn't work" anti-pattern. Captured evidence directories per §11.4.5 reference the exact passing paths.

**Documentation requirement.** Each Pass produces written documentation (commit-message footers OR `docs/` entries OR `qa-results/` evidence) demonstrating the pass was completed. A change without all 5 passes documented is severity-equivalent to a §11.4 PASS-bluff at the development-process layer.

**Acceptance criteria.** Only AFTER all 5 passes complete with documented evidence may the change be: (a) committed via `commit_all.sh`, (b) pushed via §11.4.88 background-push, (c) tested via §11.4.89 background test, (d) released / tagged per §11.4.40.

**No escape hatch.** No `--skip-multi-pass`, `--single-pass`, `--bluff-permitted`, `--fast-commit` flag exists. The 5 passes apply to every non-trivial change per the operator's verbatim mandate. Trivial changes (typo fixes, doc revision-header bumps, MD-export regeneration) are exempt ONLY when (i) the change touches zero source code AND (ii) the commit message explicitly cites the exemption.

**Composes with** §11.4 / §11.4.1 (anti-bluff baseline), §11.4.4 (test-interrupt-on-discovery — Pass 2 + Pass 3 trigger this), §11.4.5 (captured-evidence quality — every Pass's evidence MUST be quality-checked), §11.4.6 (no-guessing — Pass 1-3 require captured evidence not hypothesis), §11.4.8 (deep-research — Pass 4 expansion), §11.4.20 / §11.4.70 (subagent-driven — Pass 2-3 dispatchable to subagents per parallel analysis), §11.4.27 (no-fakes-beyond-unit — Pass 5 enforces), §11.4.42 (iteration discipline — multi-pass IS the iteration), §11.4.43 (TDD-fix — RED→Pass-1, GREEN→Pass-2-5), §11.4.50 (deterministic consistency — Pass 1 captured evidence MUST be N=3 reproducible), §11.4.52 (autonomous validation — Pass 5 anti-bluff confirmation gates on autonomous evidence), §11.4.69 (universal sink-side evidence — Pass 1+5 use closed-set taxonomy), §11.4.78 / §11.4.79 (CodeGraph — Pass 3 dependency-graph queries), §11.4.82 (Phase 1 forensic — §11.4.92 generalises Phase 1 to Pass-1+Pass-2+Pass-3 across every change class), §11.4.83 (docs/qa transcript — Pass evidence dir is the QA transcript), §11.4.85 (stress + chaos — Pass 2+3 evidence MUST include stress + chaos signals when applicable), §11.4.87 (endless-loop — multi-pass runs concurrently across PWUs per §11.4.58), §11.4.89 (background tests — Pass 1-3 long tests run backgrounded).

**Pre-build gate** `CM-COVENANT-114-92-PROPAGATION` enforces this anchor literal across the canonical fleet. Pre-build gate `CM-MULTI-PASS-EVALUATION-EVIDENCE` audits recent commits for the 5-pass evidence trail (commit message footer OR per-commit `qa-results/<commit-hash>/passes/` directory OR Issues.md / Fixed.md narrative). Paired §1.1 meta-test mutations strip the load-bearing literals → gates FAIL.

**Canonical authority:** this Constitution.md §11.4.92 in the HelixConstitution submodule.

**Non-compliance is a release blocker.** A commit landing without the 5-pass evaluation documented is severity-equivalent to a §11.4 PASS-bluff at the development-process layer — it implies the change was vetted when it was not.

---

### §11.4.93 — SQLite-backed single-source-of-truth for workable items (User mandate, 2026-05-27)

**Forensic anchor — verbatim user mandate (2026-05-27):**

> "There MUST be single source of truth for all of our workable items - SQlite database containing all workable items, all data about it and from there proper scripts (we recommend Go programs) which will update / regennerate all documentation - Issues, Fixed, summary docs, and evrything related! We MUST reduce a chance for sync to be broken between the Db and all documents we have! We MUST BE able to generate always all docs from DB or to re-generate Db from all docs we have in opposite direction if we must! All this MUST BE covered with all supported test types, validated and verified by tests which will produce real proofs and be 100% anti-bluff compatible!"

The current text-based Issues.md / Fixed.md / Issues_Summary.md / Fixed_Summary.md / CONTINUATION.md / Status.md tracker constellation is converted to a **SQLite-database-backed single source of truth** with bidirectional regeneration between DB and Markdown. The DB is the authoritative source; all Markdown / HTML / PDF / Status / Summary surfaces are generator output. Sync drift is mechanically impossible because every regeneration starts from the DB.

**Canonical artefacts (all consuming projects MUST adopt):**

1. **Database file** at canonical path `docs/workable_items.db` (SQLite 3, **TRACKED in git, NEVER gitignored** per User mandate 2026-05-27 amendment). The DB IS the single source of truth — gitignoring it would defeat the SSoT mandate at the version-control layer. Every commit that mutates workable items MUST stage + push the DB file alongside the Markdown regen output. The DB is an exception to §11.4.30 build-artefact gitignore — it is NOT a build artefact, it IS authoritative source data. SQLite's WAL mode produces a sidecar `*.db-wal` + `*.db-shm` which ARE gitignored (transient WAL files; their state is checkpointed into the main `.db` file by `workable-items sync` or any explicit `PRAGMA wal_checkpoint(TRUNCATE)`).

2. **Schema (mandatory minimum tables):**
   - `items` — primary key `atm_id` per §11.4.54; columns `type` (§11.4.16 closed-set), `status` (§11.4.15 + §11.4.90 closed-set including Obsolete), `severity`, `title`, `description` (≥ 6 words / ≥ 40 chars per §11.4.91), `created_at`, `last_modified`, `current_location` (Issues|Fixed), `forensic_anchor`, `closure_criteria`, `composes_with` (JSON array of refs).
   - `item_history` — append-only audit log: `atm_id`, `event_type` (Opened|Updated|Reopened|Fixed|Implemented|Completed|Obsolete), `by` (AI|User per §11.4.34), `on_date`, `reason` (closed vocabulary per §11.4.34 + §11.4.90), `evidence_path`.
   - `obsolete_details` — `atm_id`, `since`, `reason` (§11.4.90 closed-set), `superseding_item`, `triple_check_evidence` (mandatory per §11.4.90).
   - `operator_block_details` — `atm_id`, `what`, `why_exhausted_alternatives`, `unblock_condition`, `who` per §11.4.21.
   - `firebase_metadata` — per §11.4.47.
   - `meta` — schema version, last_sync_direction, last_sync_timestamp, integrity_hash.

3. **Go binary** at canonical path `cmd/workable-items/` (separate Go module, NOT part of AOSP build). Subcommands:
   - `workable-items sync md-to-db` — parse Issues.md + Fixed.md (single source of authority during transition window), upsert into DB. Idempotent.
   - `workable-items sync db-to-md` — regenerate Issues.md + Fixed.md + Issues_Summary.md + Fixed_Summary.md + CONTINUATION.md §3 + every Status.md from DB. Idempotent.
   - `workable-items diff` — print DB vs MD divergence. Used by pre-build gate.
   - `workable-items validate` — schema sanity + §11.4.15/§11.4.16/§11.4.33/§11.4.34/§11.4.54/§11.4.90/§11.4.91 invariants per row. FAIL on any violation.
   - `workable-items add <type> <severity> --title <title> --description <description>` — interactive entry with mandatory fields enforced.
   - `workable-items close <atm-id> --status <fixed|implemented|completed|obsolete> --evidence <path>` — terminal transition with mandatory captured-evidence per §11.4.5/§11.4.90.

4. **Operational integration:**
   - `commit_all.sh` pre-commit hook runs `workable-items diff` and refuses if MD/DB diverge.
   - `sync_issues_docs.sh` invokes `workable-items sync db-to-md` instead of legacy bash generators (`generate_issues_summary.sh` becomes a shim wrapping the Go binary).
   - `pre_build_verification.sh` runs `workable-items validate` as a gate; failure increments ERRORS.

5. **Anti-bluff test coverage** (mandatory per §11.4 + §11.4.85 + §11.4.27):
   - Unit tests for every CRUD operation + every schema invariant.
   - Integration test: full round-trip MD→DB→MD with byte-identical re-emission (modulo cosmetic-whitespace normalisation per closed-set tolerance).
   - Stress + chaos per §11.4.85: 1000-row insert / concurrent-write (10 writers) / mid-write SIGKILL / corrupt-DB recovery / disk-full handling.
   - Paired §1.1 meta-test mutation: strip a CRUD function → unit test FAILs.
   - HelixQA Challenge entry `CME-WORKABLE-ITEMS-001` exercising end-to-end DB→MD→DB→MD round-trip.

**Bidirectional regeneration guarantee.** The DB MUST be reconstructible from the MD docs (for disaster recovery + audit replay) AND the MD docs MUST be reconstructible from the DB (the primary direction during normal operations). Either direction's regeneration produces semantically equivalent output (closed-set tolerance for cosmetic whitespace + section-ordering noise).

**Cross-project propagation.** Every consuming project that adopts this constitution submodule inherits the SQLite-SSoT approach. The Go binary lives in the constitution submodule (`constitution/scripts/workable-items/`) so consumers reference it from there per §11.4.74 catalogue-first discipline — never reimplement.

**Migration path** (per §11.4.42 iteration discipline + §11.4.58 PWU pipeline):
- **Phase 1**: file `§LA` Issues entry tracking the migration, scope-locked.
- **Phase 2**: Go binary scaffold + schema DDL committed.
- **Phase 3**: `sync md-to-db` lands + initial migration captures current state.
- **Phase 4**: `sync db-to-md` lands + byte-identical round-trip CI gate.
- **Phase 5**: existing generators (`generate_issues_summary.sh` etc.) become Go-binary shims.
- **Phase 6**: legacy text-direct edits prohibited (pre-commit hook).

**Pre-build gates** `CM-COVENANT-114-93-PROPAGATION` (anchor literal in canonical fleet) + `CM-WORKABLE-ITEMS-DB-PRESENT` (DB regen mechanism per §11.4.77 + DB schema-version current) + `CM-WORKABLE-ITEMS-MD-DB-IN-SYNC` (diff returns empty). Paired §1.1 meta-test mutations strip the load-bearing literals → gates FAIL.

**Composes with** §11.4 (anti-bluff covenant — DB is the captured-evidence registry), §11.4.12 (Issues_Summary sync — DB-driven), §11.4.15 (Status closed-set — DB schema enforces), §11.4.16 (Type closed-set — DB schema enforces), §11.4.17 (universal-vs-project — DB schema is universal), §11.4.19 (Fixed-document column-alignment — DB query emits both Summaries from same query), §11.4.21 (Operator-blocked details — `operator_block_details` table), §11.4.27 (no-fakes-beyond-unit — DB integration tests exercise real SQLite), §11.4.30 (.gitignore + regeneration mechanism — DB file gitignored with `workable-items sync` as regen), §11.4.33 (closure vocabulary — DB enforces), §11.4.34 (Reopened source attribution — DB `item_history` table), §11.4.42 (iteration discipline — 6-phase migration), §11.4.43 (TDD — RED before each phase), §11.4.44 (revision header — Markdown output preserves), §11.4.45 (Status.md per integration — generator queries DB by domain), §11.4.50 (deterministic consistency — round-trip MD→DB→MD byte-identical), §11.4.51 (LIVE_ADB_FIRST — N/A, host-only), §11.4.52 (autonomous validation — DB integrity is autonomously verifiable), §11.4.53 (Fixed_Summary parity — DB ensures), §11.4.54 (ATM-NNN — DB primary key), §11.4.55 (Reopens-history doc — DB `item_history` queryable), §11.4.56 (Status_Summary parity — DB queries produce both pages), §11.4.57 (README doc-link section — DB drives), §11.4.58 (parallel PWU — Phase 1-6 land as separate PWUs), §11.4.60 (composite always-sync — DB→MD→HTML+PDF), §11.4.65 (universal MD export — final stage), §11.4.74 (catalogue-first — Go binary in constitution), §11.4.83 (docs/qa transcript — DB queries serve as audit replay), §11.4.85 (stress + chaos — DB integration test scope), §11.4.86 (roster/corpus auto-sync — DB schema accommodates roster tables), §11.4.87 (endless-loop — DB queries are zero-idle-friendly), §11.4.89 (background tests — DB validation runs detached), §11.4.90 (Obsolete status — `obsolete_details` table), §11.4.91 (Summary clarity — DB enforces description-floor at insert time), §11.4.92 (multi-pass evaluation — every DB schema migration follows 5-pass).

**Canonical authority:** this Constitution.md §11.4.93 in the HelixConstitution submodule.

**Non-compliance is a release blocker.** A consuming project that maintains text-based trackers without the DB-SSoT migration plan filed + Phase progression actively in flight is severity-equivalent to a §11.4 PASS-bluff at the data-architecture layer — the sync-drift surface §11.4.93 closes IS a §11.4 violation vector.

**Refinement note (2026-11-03).** §11.4.294(A) adds two columns, `reproduction_state` and `investigation_state`, to the items table (closed vocabularies, default `UNSET`, history events with an evidence path), rendered as metadata lines in the Issues and Fixed blocks and covered by the byte-identical round trip; the single-source-of-truth rule above is unchanged.

**Refinement note (2026-11-05).** §11.4.296 makes the issue tracker of the hosting platform a source of items for this database: an item imported from a ticket is ONE row (one identifier, §11.4.54) per ticket and carries the marker line `GitHub-Issue: <owner>/<repo>#<number>` exactly once; the database stays the single source of truth and the ticket is a source and a mirror target of the status words of §11.4.296(E), never a second source.

---

### §11.4.95 — Workable-items SQLite DB is TRACKED in git, NEVER gitignored (User mandate, 2026-05-27)

**Forensic anchor — verbatim user mandate (2026-05-27):**

> "We shall not Git ignore our workable items SQlite DB since it is our single source of truth for current working items we have and all data related to it! We MUST fix this if DB is Git ignored! ... workable items SQlite DB regularly commited and pushed to all upstreams!"

The §11.4.93 workable-items SQLite database at `docs/workable_items.db` is the **AUTHORITATIVE source of truth** for every workable item in every consuming project. It MUST be:

- **TRACKED in git** at canonical path `docs/workable_items.db`. NEVER gitignored regardless of file-size or "build-artefact-class" heuristics — the DB is NOT a build artefact, it IS authoritative source data.
- **Committed alongside every workable-item state change.** Every `workable-items sync md-to-db` invocation that mutates DB state MUST stage + commit + push the DB file in the same commit as the corresponding MD changes per §11.4.19 atomic-move discipline.
- **Pushed to every upstream per §2.1** — every mirror of every consuming project carries the latest DB so a fresh clone from any mirror reconstructs the full workable-items inventory without consulting any other source.
- **WAL-checkpointed before commit** — SQLite's WAL mode produces transient `*.db-wal` + `*.db-shm` sidecars. Those ARE gitignored (per §11.4.30 transient/cache classification). The `workable-items` Go binary MUST execute `PRAGMA wal_checkpoint(TRUNCATE)` before any commit-stage step so the main `.db` file carries the authoritative state and the sidecars are safely discardable.
- **NEVER force-rewritten** without §9.2 hardlinked-backup + operator authorization. The DB's commit history IS the workable-items audit trail; rewriting it is data-loss equivalent to force-pushing a tracked Issues.md history.

**§11.4.30 carve-out.** This anchor is an explicit named exception to §11.4.30's build-artefact / data-file gitignore rule. The DB file at `docs/workable_items.db` is **NOT** a build artefact and is **NOT** transient data — it is the project's SSoT registry whose value increases monotonically as work lands. The §11.4.77 regeneration mechanism applies to other gitignored bulk data (`.git-backup-*`, `RKTools/linux/`, etc.) — NOT to this DB.

**§11.4.93 amendment.** §11.4.93's earlier text describing the DB as "gitignored per §11.4.30 with §11.4.77 regeneration mechanism" is hereby **AMENDED**: the DB is TRACKED, not gitignored. The Markdown trackers (Issues.md / Fixed.md / Summaries / Status.md fleet / CONTINUATION.md) remain tracked AND derived; the DB is tracked AND authoritative. Both directions of regeneration (`workable-items sync db-to-md` + `workable-items sync md-to-db`) continue to land per §11.4.93's bidirectional round-trip guarantee.

**Pre-build gates** `CM-COVENANT-114-95-PROPAGATION` (anchor literal across canonical fleet) + `CM-WORKABLE-ITEMS-DB-TRACKED` (`git ls-files docs/workable_items.db` returns non-empty if DB exists on disk + `.gitignore` does NOT exclude it). Paired §1.1 meta-test mutation adds the DB to `.gitignore` → gate FAILs.

**Composes with** §11.4.93 (SQLite-SSoT — §11.4.95 amends its tracking-policy clause), §11.4.30 (.gitignore discipline — explicit carve-out anchored here), §11.4.77 (regeneration mechanism — does NOT apply to the DB; the DB IS the source), §2.1 (multi-upstream push — DB pushed to every mirror), §9.2 (data safety — destructive DB ops require hardlinked-backup + operator authorization), §11.4.41 (force-push merge-first — applies if DB history ever needs rewrite).

**Canonical authority:** this Constitution.md §11.4.95 in the HelixConstitution submodule.

**Non-compliance is a release blocker.** A consuming project that gitignores its workable-items DB is severity-equivalent to a §11.4 PASS-bluff at the source-of-truth layer — it implies SSoT exists when it is in fact ephemeral local-only state.

---

### §11.4.104 — Participant identity, attribution & notification-tagging (User mandate, 2026-05-31)

**Short tag:** `participant-attribution-tagging`.

**Forensic anchor — verbatim user mandate (2026-05-31):**

> "Every supported messenger must relate messages to participants (Subscribers/Users); the same logical person may have a different username on every messenger. Workable items must carry who created them and who they are assigned to. Notifications must @-tag the right participant — but never the operator (who drives the system) and never the system agent."

This anchor binds participant identity, workable-item attribution, and notification @-tagging as MANDATORY constraints on every consumer that ships a messenger/notification surface (Herald and its flavor binaries are the reference implementation; a consuming project and any future messenger-bearing project inherit per §11.4.35). The detailed normative spec is the Herald design contract `docs/design/PARTICIPANT_ATTRIBUTION.md` (model, columns, attribution rules, tagging matrix) — this section restates its load-bearing constraints; implementations code against the contract, not against a paraphrase.

**(A) Participant identity — logical person + per-channel handle.** Every supported messenger MUST relate inbound + outbound messages to a **Participant** (a logical Subscriber/User). A single logical person/agent MAY carry a DIFFERENT username on every messenger; identity is therefore modelled as a logical subscriber (canonical, messenger-neutral `handle`, `kind ∈ {human, agent, service}`) PLUS per-channel aliases (`channel`, `channel_user_id`, the per-channel `@username` used for tagging). The **canonical handle** is the string stored in attribution columns — the closed set is `Claude` (the reserved system-agent sentinel; `kind=agent`) OR a human's canonical handle (a subscriber `@username`, messenger-neutral, resolved per-channel via the alias table).

**(B) Operator designation — env var, not a DB flag.** The **Operator** is the one human who drives the system via the agent CLI. The Operator is designated by the environment variable `HERALD_<CHANNEL>_OPERATOR_USERNAME` (e.g. `HERALD_TGRAM_OPERATOR_USERNAME`, `HERALD_SLACK_OPERATOR_USERNAME`) — per messenger, NOT a database flag. The Operator is a normal Participant whose canonical handle equals that env value.

**(C) Workable-item attribution — `created_by` + `assigned_to`.** Every workable item MUST carry two canonical-handle columns: `created_by` and `assigned_to`. Attribution rules: opened via the agent CLI prompt (operator-driven) → `created_by = Operator`; opened by the system/agent detecting an issue/task/improvement/missing-feature → `created_by = "Claude"`; received THROUGH the system as a subscriber message → `created_by =` the sender's resolved canonical `@username`. `assigned_to` **defaults to the Operator** and MAY be overridden explicitly (a prompt/message assigning to `@someoneelse`). Both columns store the canonical handle string and are self-contained in the SSoT + its Markdown export. Legacy items predating this anchor carry empty (`""`) attribution and MUST still parse + validate.

**(D) Notification @-tagging matrix.** On any workable-item event, the outbound notification dispatched to each messenger group @-tags the participant(s) who must be aware, resolved to that channel's `@username`:

```
mentions = {}
if assigned_to is a human handle AND assigned_to != Operator:                    mentions += assigned_to
if created_by  is a human handle AND created_by != Operator AND created_by != "Claude":  mentions += created_by
# "Claude" is NEVER tagged (it is the system agent).
# the Operator is NEVER tagged (drives the system; no self-ping).
# de-dup; for each mention resolve the @username on the target channel — skip if the participant has no alias there.
```

This satisfies the operator's stated cases exactly: assigned-to-Operator → no tag; opened-by-Operator-assigned-to-another → tag the assignee; opened-by-a-non-Operator-non-Claude-subscriber → tag the creator.

**(E) Anti-bluff (MANDATORY, composes with §11.4 / the end-user quality covenant).** Every layer ships unit + integration + E2E + full-automation tests producing REAL captured evidence (no metadata-only / absence-of-error PASS, no false positive/negative): real SQLite round-trip with the new columns (byte-identical, including legacy fixtures that DON'T carry the fields); the tagging matrix proven by a truth-table test with a mutation that flips one cell forcing a FAIL; an E2E real-item-event → real-dispatched-message asserting the exact `@username`s AND a NEGATIVE case proving the Operator is NOT tagged. Evidence committed under `docs/qa/<run-id>/`.

**Composes with** §11.4 + §11.4.1..§11.4.16 (end-user quality / anti-bluff covenant — sub-rule (E) is bound by it), §11.4.5 / §11.4.69 (captured evidence), §11.4.50 (deterministic consistency), §11.4.91 (workable-item field clarity), §11.4.93 / §11.4.95 (the SQLite workable-items SSoT the `created_by`/`assigned_to` columns extend), §1.1 (paired-mutation proof of the tagging matrix).

**Classification:** universal (§11.4.17) — participant identity, item attribution, and notification @-tagging is a reusable discipline for ANY project that ships a messenger/notification surface with a workable-items registry; the env-var operator designation + canonical-handle model + tagging matrix are vendor-neutral. Projects with NO messenger surface inherit the anchor latently (it binds the moment they ship one) — the §11.4.96 "principle binds even absent the surface" restatement pattern.

**4-layer coverage per §11.4.4(b).** Propagation gate `CM-COVENANT-114-104-PROPAGATION` enforces the literal anchor `11.4.104` across the canonical consumer fleet (parent + owned-submodule CLAUDE.md / AGENTS.md / QWEN.md). Paired §1.1 meta-test mutation strips the `11.4.104` literal from a consumer file → the gate FAILs. (Gate-code implementation lands as a separate work item; this anchor defines the contract.)

**Canonical authority:** this Constitution.md §11.4.104 in the HelixConstitution submodule; detailed spec Herald `docs/design/PARTICIPANT_ATTRIBUTION.md`. All consuming projects restate + cite via §11.4.35 inheritance.

**Non-compliance is a release blocker.** No escape hatch — no `--skip-attribution`, `--no-participant-tagging`, `--tag-operator-anyway`, `--attribution-later` flag exists.

---

### §11.4.112 — Structural-impossibility won't-fix classification mandate (research-derived, 2026-06-03)

**Short tag:** `structural-impossibility-wont-fix`.

**Forensic anchor (genericised, 2026-06-03).** Deep research (§11.4.8) into relocating protected (content-protection / secure-surface) video to a secondary display proved — from authoritative platform/HDCP documentation plus reproducible captured behaviour (a secure surface is blanked on any output lacking the secure flag; mirror/screencap of a secure layer returns black) — that the goal is **structurally impossible by platform design**, not a missing feature or an unsolved engineering problem. Without a durable classification, such a goal is re-investigated every cycle: each new agent / operator re-reads the same sources, re-runs the same probes, re-derives the same impossibility, and burns the same effort — an anti-pattern that compounds across cycles.

**The mandate.** When deep research per §11.4.8 PROVES (with cited authoritative sources AND, where applicable, reproducible captured evidence) that a goal is structurally impossible on the target platform — i.e. forbidden by the platform's design / a hardware/protocol constraint / a documented kernel-or-API limitation, not merely unimplemented or hard — the goal MUST be: (1) **classified `Won't-fix` and closed** per the §11.4.90 terminal-status discipline, with obsolescence/closure reason `structurally-impossible` (a value in the §11.4.90 closed reason vocabulary); (2) **documented with the impossibility evidence** — the cited authoritative source URLs (per §11.4.99 latest-source verification where the platform docs may evolve) PLUS the reproducible probe/captured evidence that demonstrates the constraint, recorded in the tracker entry and the relevant `docs/` guide so the verdict is auditable; (3) **NOT re-attempted in future cycles** — the closed entry is the canonical answer; a future agent that re-opens it MUST cite NEW evidence that the platform constraint changed (per §11.4.34 reopened-source attribution + §11.4.7 demotion-evidence), never merely re-derive the same impossibility; (4) **paired with the correct posture** — the entry MUST state what the project DOES instead (the supported-within-the-constraint behaviour), so "impossible" is never confused with "broken / unhandled".

**Honest boundary (§11.4.6).** `Won't-fix: structurally-impossible` is reserved for *proven* platform/hardware/protocol impossibility. "We could not find a way" / "it is very hard" / "no time" are NOT structural impossibility — they are `Operator-blocked` (§11.4.21) or open work, and mislabelling them won't-fix to avoid the work is a §11.4 bluff at the planning layer. A future platform change CAN make the impossible possible; the classification is durable but not eternal, and reopening on NEW cited evidence is correct.

**Classification:** universal (§11.4.17) — proving-then-durably-classifying structural impossibility is a platform-neutral effort-conservation + honesty discipline reusable by ANY project; the consuming project supplies the specific impossible goal, its platform constraint, and the cited evidence per §11.4.35.

**Composes with** §11.4.6 (no-guessing — the impossibility is stated as FACT with cited evidence, never as "probably can't"), §11.4.7 (demotion-evidence — reopening a won't-fix requires NEW positive evidence the constraint changed), §11.4.8 (deep-web-research — the proof is the research output; "NO external solution found — structurally impossible" is the §11.4.8 citation), §11.4.34 (reopened-source attribution — a reopen of a structurally-impossible item attributes who reopened + the new evidence), §11.4.90 (Obsolete/terminal-status — `structurally-impossible` is a closure reason in the §11.4.90 closed vocabulary; the colorizer marks it like any closed item), §11.4.99 (latest-source verification — the cited platform docs MUST be the latest where they can evolve, so the impossibility verdict is not stale).

**Propagation.** Propagation gate `CM-COVENANT-114-112-PROPAGATION` enforces the literal anchor `11.4.112` across the consumer fleet; paired §1.1 meta-test mutation strips the literal → the gate FAILs. Recommended per-family gate `CM-WONT-FIX-STRUCTURAL-IMPOSSIBILITY` (every tracker entry with closure reason `structurally-impossible` carries cited authoritative-source evidence + a stated correct-posture line); paired §1.1 mutation strips the evidence citation from such an entry → the gate FAILs. (Gate-code implementation lands as a separate work item; this anchor defines the contract.)

**(5) SCOPE-STATEMENT + ADJACENT-GOAL ENUMERATION — an impossibility verdict is bounded, and MUST say where its edge is (extension, research-derived, 2026-07-17).** Forensic FACT (genericised, from a consuming project): a verdict that was TRUE on its own terms — "relocating another application's protected video output to a secondary display **while that application's UI stays in place, without the application's cooperation** is structurally impossible" — LEAKED to an ADJACENT, VIABLE goal it never covered: moving the whole task to the other display. For six weeks the project believed "no platform mechanism exists", while the platform had shipped a public, permission-free SDK call for the adjacent goal several major versions earlier, and the platform vendor's own connected-display documentation PRESCRIBED exactly that call. The impossibility was never re-litigated (clause (3) worked); it was CITED, unexamined, against a neighbour — and clauses (1)-(4) contain nothing that bounds a verdict's reach. This anchor is ASYMMETRIC without this clause: clause (3) hardens a verdict against reopening ("the closed entry is the canonical answer") while nothing constrains how far it may be applied, so the only mechanical pressure runs in the direction that AMPLIFIES a scope leak. Therefore every `structurally-impossible` verdict MUST additionally: **(a) STATE ITS EXACT SCOPE** — the precise goal/variant the cited evidence actually proves impossible, written as the narrowest claim the evidence supports (every qualifier that is load-bearing — "without the application's cooperation", "while the UI stays put", "on this platform version" — is part of the verdict, not commentary; a qualifier dropped is a verdict widened); **(b) ENUMERATE THE ADJACENT GOALS IT DOES NOT COVER** — the neighbouring variants a reader could mistake for the same goal, each marked NOT-COVERED-BY-THIS-VERDICT (a neighbour whose viability is unknown is recorded as UNKNOWN with a tracked follow-up per §11.4.6 — an unexamined neighbour is NEVER silently absorbed into the impossibility); **(c) BE CITATION-FENCED** — the verdict MUST NOT be cited as the answer for ANY goal outside its stated scope, in planning, investigation, design, or status, without its OWN §11.4.150 deep-research pass and its OWN proof (citing it beyond its fence is asserting an unproven claim as fact — a §11.4.6 violation and a §11.4/§11.4.1 bluff at the verdict layer, of the same class §11.4.199 names when a reproduction that never reaches the precondition is used to conclude "the mechanism never engages"). **Honest boundary (§11.4.6):** an adjacent goal being outside the fence does NOT make it viable — it makes it UNDECIDED, and it earns its own verdict by its own evidence, never by inheritance in either direction. **Why this is a clause and not another narrative:** §11.4.150(A)/(E) already documented this exact failure class in prose (its case study is an impossibility verdict OVERTURNED by the research pass it never had) and REQUIRES the deep-research pass before a `structurally-impossible` verdict is EARNED — yet the leak still happened, because §11.4.150 fires at the seam where a verdict is MINTED for a tracked item, and this leak happened where a verdict was CITED as a premise, which crosses no closure seam at all. Clauses (2) and (4) are already content requirements on the verdict artifact; (5) is the third, and it is the one that bounds blast radius.

**Gate contract for clause (5) (extension, 2026-07-17).** `CM-WONT-FIX-STRUCTURAL-IMPOSSIBILITY` is EXTENDED: every `structurally-impossible` entry MUST additionally carry (i) an explicit SCOPE statement and (ii) an adjacent-goals-NOT-covered enumeration (each neighbour marked not-covered or UNKNOWN + tracked); and (iii) a citation of the verdict against a goal outside its stated scope, without that goal's own §11.4.150 research + proof, → FAIL. Paired §1.1 mutations: strip the scope statement, or the adjacent-goal enumeration, from an impossibility entry → the gate FAILs; cite an in-scope verdict against an enumerated not-covered neighbour → the gate FAILs. Gate-code = a separate work item; this is the contract, not a claim the code has shipped (§11.4.6).

**Canonical authority:** this Constitution.md §11.4.112 in the HelixConstitution submodule. All consuming projects restate + cite via §11.4.35 inheritance.

Non-compliance is a release blocker regardless of context. No escape hatch — no `--wont-fix-without-proof`, `--reattempt-closed-impossible`, `--skip-impossibility-evidence`, `--impossible-equals-broken`, `--unscoped-impossibility-verdict`, `--skip-adjacent-goal-enumeration`, `--cite-verdict-beyond-scope`, `--neighbour-inherits-impossibility` flag exists.

---

### §11.4.148 — Workable-item integrity (status+type+id) + comprehensive structured description + bidirectional external-tracker sync + BLOCKED unblock-choices mandate (User mandate, 2026-06-10)

**Forensic anchor — direct operator mandate (2026-06-10):** every workable item MUST carry a VALID status, a VALID type, and a stable unique identifier at all times (never one without all three); every item MUST carry a comprehensive, structured, self-explanatory description (what it is, how it manifests, how to reproduce, acceptance criteria); a `BLOCKED` item MUST state WHY it is blocked AND the choices that would unblock it; the single source of truth (the SQLite workable-items DB), the rendered docs, and the external tracker (e.g. ClickUp) MUST be regularly, never-missed, fully synchronized in BOTH directions through the mechanical docs-sync engine; the external-tracker push MUST carry statuses, types, assignee, and sub-tasks, default an unset assignee from an env var, and be idempotent.

This anchor BINDS + STRENGTHENS the existing workable-item discipline (§11.4.15 status / §11.4.16 type / §11.4.54 ATM-NNN id / §11.4.21 Operator-blocked / §11.4.91 description-clarity / §11.4.93 + §11.4.95 SQLite SSoT / §11.4.106 docs_chain) into ONE integrity contract spanning the three surfaces — DB ↔ docs ↔ external tracker — and adds the operator's three new emphases (D1 the no-item-without-all-three invariant, D2 the comprehensive structured description, D3 the BLOCKED unblock-CHOICES tightening), citing rather than re-authoring its components. The mandate (ALL hold):

**(D1) No item without a valid status + valid type + stable id — across ALL three surfaces.** Every workable item, at every moment, MUST carry (i) a `**Status:**` from the §11.4.15 / §11.4.21 / §11.4.90 closed set, (ii) a `**Type:**` from the §11.4.16 closed set `{Bug | Feature | Task}`, and (iii) a stable, unique, monotonic, append-only `[<ID-NNN>]` identifier per §11.4.54. An item missing ANY of the three in the DB, in the rendered docs, OR in the external tracker is a §11.4.148 violation — the validator FAILs (non-zero exit, release-blocker). The id is the binding key that keeps the same item identifiable across DB rows, doc headings, and tracker tasks; an id present on one surface but absent on another is a sync-integrity failure.

**(D2) Comprehensive structured description per item.** Every item MUST carry a comprehensive, self-contained, structured description — at minimum WHAT it is (the §11.4.91 ≥6-word / ≥40-char clear meaning), HOW it manifests (observed user-visible / system behaviour), HOW to reproduce (deterministic steps where applicable, §11.4.115 / §11.4.146 reproduce-first), and ACCEPTANCE CRITERIA (the captured-evidence verdict that closes it per §11.4.123 / §11.4.69). The description lives in the §11.4.93 DB `description` column AND renders into the docs AND pushes to the external tracker — never a one-liner stub, never a §11.4.91 anti-pattern fragment. A "fix-it-later"/placeholder description is a §11.4 PASS-bluff at the planning layer (the operator / a future agent / a teammate cannot understand the item).

**(D3) BLOCKED items carry WHY + the unblock CHOICES.** Tightens §11.4.21: every item whose status is `Operator-blocked` (incl. any `Blocked`/`BLOCKED` input alias normalised to the canonical `Operator-blocked` value — documented alias, never a silent fork, §11.4.6) MUST carry, beyond the §11.4.21 `Operator-Block-Details` WHAT/WHY/WHO, an enumerated set of UNBLOCK CHOICES — the closed list of decisions/actions that would unblock it (e.g. `[A] grant access X · [B] approve removal of Y · [C] provide credential Z`, mirroring the §11.4.66 2–4-option interactive-clarification shape). The validator FAILs a BLOCKED item whose unblock field is empty OR carries no enumerated choice marker — "blocked, no way forward stated" is forbidden, the agent / operator must always know the choices that clear the block.

**(D4) Bidirectional DB ↔ docs ↔ external-tracker sync, never missed, docs_chain-bound.** The §11.4.93 / §11.4.95 git-tracked SQLite DB is the SINGLE SOURCE OF TRUTH; the rendered docs (Issues / Issues_Summary / Fixed / Fixed_Summary / per-item docs + their §11.4.65 / §11.4.106 exports) and the external tracker are its DERIVED surfaces. A full synchronization pass MUST run regularly and on every state change so no surface drifts: DB→docs (`db-to-md`), docs→DB (`md-to-db`, both byte-identical round-trip per §11.4.93), DB→external-tracker push, with a drift-proof §11.4.86 fingerprint (sha256 of the sorted item keyset, NOT mtime) gating freshness so a forgotten sync FAILs a pre-build gate. The sync is bound into the §11.4.106 docs_chain engine as a registered consumer context (never an ad-hoc parallel script) so drift is mechanically caught, never vigilance-dependent.

**(D5) Generic external-tracker sync — statuses/types/assignee/sub-tasks, default-assignee env var, idempotent.** The external-tracker push MUST carry: each item's status (collapsed onto the tracker's native status set per §11.4.33 when the tracker's status vocabulary is fixed — the API-cannot-create-statuses case is a §11.4.112 structural constraint, the precise value preserved in a description header, never lost), its type, its assignee (a §11.4.104 participant handle — `created_by` / `assigned_to`), and its sub-tasks. An UNSET assignee defaults from a project-supplied env var (the §11.4.104 operator-username pattern), never hardcoded, never logged (§11.4.10). The push MUST be IDEMPOTENT — a dry-run-then-real, match-by-stable-key (`[<ID>]` name prefix / id custom-field) plan, present⇒UPDATE / absent⇒CREATE, rate-limited, credential-redacted, with a captured sink-side `created=N updated=M failed=0` proof per §11.4.69. The tracker-sync MACHINERY stays project-agnostic (§11.4.28) — the consumer registers its concrete tracker (service, list/board id, field map) at runtime via the public API; the constitution names the discipline, not the vendor.

Anti-bluff (§11.4): every sync run + every validator pass carries captured evidence per §11.4.5 / §11.4.69 (the round-trip diff, the fingerprint match, the tracker `created/updated/failed` line under `qa-results/`); a sync claimed-run with no growing evidence trail, a `complete`/`Fixed` item with no acceptance-criteria description, or a BLOCKED item with no unblock choices are all PASS-bluffs at the workable-item-integrity layer. Honest boundary (§11.4.6): the integrity contract guarantees every item is well-formed + the three surfaces agree, NOT that the item's underlying work is correct — that still crosses §11.4.108 / §11.4.40 / §11.4.123.

Classification: universal (§11.4.17) — the consuming project supplies its concrete DB path, id prefix, external-tracker service + list/board id + field map + default-assignee env var, and docs_chain context per §11.4.35. Composes §11.4.15 / §11.4.16 / §11.4.21 / §11.4.33 / §11.4.34 / §11.4.54 / §11.4.66 / §11.4.86 / §11.4.91 / §11.4.93 / §11.4.95 / §11.4.104 / §11.4.106 / §11.4.112 / §11.4.123 / §11.4.10 / §11.4.28 / §11.4.69 / §11.4.6 / §1.1. Propagation gate `CM-COVENANT-114-148-PROPAGATION` (literal `11.4.148`) + recommended gates `CM-ITEM-INTEGRITY-STATUS-TYPE-ID` (every item carries valid status+type+id on every surface) / `CM-ITEM-COMPREHENSIVE-DESCRIPTION` (every item's description has the WHAT/manifest/repro/acceptance structure) / `CM-BLOCKED-UNBLOCK-CHOICES` (every BLOCKED item enumerates unblock choices) / `CM-TRACKER-SYNC-IDEMPOTENT` (the external-tracker push is bidirectional-fingerprinted + idempotent + docs_chain-bound) + paired §1.1 meta-test mutations (strip the literal → propagation gate FAILs; drop an item's type / id / description-structure / unblock-choices, OR break the tracker-sync idempotency key → the respective gate FAILs; gate-code = separate work item).

**EXTENSION — SLICING: an item too big to test is an item whose "done" cannot be proven (2026-08-20).** §11.4.148 governs an item's INTEGRITY once it exists (status + type + stable id + comprehensive structured description) and §11.4.239(B) governs its acceptance criteria as Given/When/Then scenarios. Neither governs the item's SIZE AND SHAPE, and the AI-curriculum corpus (module 27) identifies that as the upstream cause of the reopen the other two anchors then have to catch. **(a) THE SLICING CHECKLIST.** Corpus: *"INVEST (Bill Wake) is a checklist for a well-formed item: Independent, Negotiable, Valuable, Estimable, Small, Testable."* Citation discipline (§11.4.6): the corpus expands the acronym but defines ONLY two of its letters, and says so — *"For governance the two load-bearing letters are Small and Testable, and they are linked: an item too big to test end-to-end is an item whose 'done' you cannot prove, so it closes on partial evidence and reopens on the untested part."* This extension therefore mandates the two DEFINED letters and cites the acronym for the remaining four without inventing per-letter obligations the corpus does not state. (The corpus names "SMART Tasks" exactly once, inside a source title, and never expands or mandates it; no SMART obligation may be grounded on this corpus.) **(b) VERTICAL SLICES, NEVER HORIZONTAL.** The named anti-pattern, verbatim: *"the horizontal slice ('do all the database work,' 'do all the UI') which is never independently valuable or testable — you can't prove it works because it doesn't do anything a user can observe until every slice lands. Vertical slices (a thin end-to-end capability) are testable in isolation, so each closes cleanly."* The worked example: *"'reconcile donations across nine gateways' is not a workable item — it is untestable as one unit. Sliced by INVEST it becomes 'ingest and normalize gateway A's settlement file,' 'detect a provider-only ghost charge,' 'classify a fee/FX residual,' each with its own Given/When/Then and its own evidence."* **(c) WHY IT BINDS HARDER UNDER AGENTS.** Corpus: *"a small, testable item is one a subagent can be dispatched on and verified against a clear oracle; a big fuzzy item is one an agent will report 'done' on with nothing to check it against."* This is the §11.4.240 / §11.4.262 problem entering at the item-definition layer: an item with no clear oracle cannot have its completion verified by anyone, so the producer's self-report becomes the only available signal. **(d) READY-BEFORE-DISPATCH.** The corpus names two practices that pin the criteria before code — **three amigos** (*"the business/product view … the development view … the testing/QA view. The testing voice is the one that surfaces the missing failure scenarios before they become reopens. The output is a shared, written understanding — not a hallway agreement"*) and **specification by example** (*"pin the requirement with concrete examples that become the acceptance tests: real inputs and expected outputs, including the awkward ones"*). **The mandate:** an item MUST be sliced small enough that its own acceptance criteria are provable end-to-end from its own captured evidence, and MUST be a vertical slice — a thin end-to-end capability a user can observe — never a horizontal layer. An item that cannot be closed on its own evidence is not ready for dispatch and MUST be re-sliced before work begins. Honest boundary (§11.4.6): slicing makes "done" PROVABLE; it does not make the work correct (that remains §11.4.108 / §11.4.115 / §11.4.185), and "small" is a judgement about testability-in-isolation, NOT a story-point number, an hour count, or a line-count — the corpus states no size metric and this extension mandates none. Recommended mechanism gate `CM-ITEM-SLICED-SMALL-AND-TESTABLE` (every item carries acceptance criteria whose satisfaction is decidable from that item's own evidence, and is a vertical slice; a horizontal-layer item, or one whose criteria depend on a sibling item landing, → FAIL naming the item) + paired §1.1 mutation (re-shape one item into a horizontal layer whose criteria cannot be met alone → the gate MUST FAIL; golden-FALSE per §11.4.201(1): a legitimately-dependent item that is nonetheless independently testable once its dependency is met MUST NOT fire it). Gate-code = separate work item, NOT claimed shipped (§11.4.6 / §11.4.227).

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.148. Non-compliance is a release blocker. No escape hatch — no `--item-without-status`, `--item-without-type`, `--item-without-id`, `--stub-description-OK`, `--blocked-without-choices`, `--skip-tracker-sync`, `--one-way-sync-OK`, `--non-idempotent-tracker-push`, `--hardcode-assignee` flag.

**Refinement note (2026-11-03).** §11.4.294(I) extends the external-tracker mirror with the two state fields (description header lines and tags, one-way database to tracker) and extends the §11.4.86 fingerprint with the two state values per item; clauses D1 to D5 above are unchanged.

**Refinement note (2026-11-05).** §11.4.296 adds a SOURCE of items upstream of this contract (the issues of the hosting platform that are assigned to a declared account, imported one tracker item per issue, one way in) and requires the full external-tracker sync of this anchor to run after every import; when the external tracker cannot be reached the leg is recorded `blocked` with a closed reason and is `UNCONFIRMED`, never `synced` (§11.4.296(F)). The rules of this anchor are not changed.

### §11.4.149 — Per-workable-item testing-diary mandate (User mandate, 2026-06-10)

**Forensic anchor — direct operator mandate (2026-06-10):** every workable item MUST carry a TESTING DIARY — a chronological, append-only record of every test run against it, each entry capturing date/time, who tested (tested-by), the result, in-depth observations (the technical background a future fix needs), and the action taken + why (whether the run changed the item's status, and the reasoning); both an in-depth diary AND an at-a-glance summary; modelled on the external tracker as a sub-task of the item with a `{TODO | In-progress | Completed}` lifecycle; persisted in the SQLite single source of truth + exported to all required formats + pushed to the external tracker; bound into the mechanical docs-sync engine so it is never missed; minimal-LLM (deterministic tooling, the prose authored by whoever ran the test); under 100% test-coverage discipline.

The testing diary is the evidentiary HISTORY layer for a workable item — distinct from the §11.4.93 `item_history` (which records lifecycle STATE transitions) and from the §11.4.55 Reopens.md (which aggregates reopen cycles): the diary records TEST EXECUTIONS, each of which may or may not cause a state transition. The mandate (ALL hold):

**(a) Append-only per-item diary table in the SQLite SSoT.** A `test_diary` table (additive to the §11.4.93 / §11.4.95 schema, never a competing source) records one row per test run, soft-keyed to the item's stable id, with at minimum: ISO-8601-UTC `date_time` (sortable, deterministic §11.4.50); `tested_by` from a closed set (e.g. `User | Operator | AI-agent | HelixQA`); `result` from the §11.4.45 closed verdict vocabulary `{PASS | FAIL | SKIP}` + a short detail; in-depth `observations` (long markdown — facts or explicit `UNCONFIRMED:`/`PENDING_FORENSICS:` per §11.4.6, never "likely"; this is the background a future fix relies on); `action_taken` + a `status_changed` flag + from/to (did this run change the item's status, and WHY/why-not); and a §11.4.69 `evidence_path` + `feature_class` — with a structural constraint that a `PASS` row WITHOUT a non-empty evidence path is impossible (a PASS-bluff is rejected by the schema itself).

**(b) In-depth diary + at-a-glance summary.** Per item, BOTH an in-depth diary document (one section per run, full observations + action + evidence link) AND a derived at-a-glance summary (a rollup VIEW — total/pass/fail/skip runs, last verdict, last run, status-change count, distinct testers, distinct feature-classes — DERIVED, never a duplicate source per §11.4.93). The summary feeds the §11.4.132 risk-ordering inputs (fail-runs / status-changes / last-result) without re-reading every observations blob.

**(c) Four-format per-item exports, docs_chain-bound, never missed.** Each item's `Diary` + `Diary_Summary` render to the project's full export-format set (§11.4.65 + any project-added format) with the freshness invariant (derived-format mtime ≥ source mtime), wired through the §11.4.106 docs_chain engine as a registered consumer context with a §11.4.86 drift-proof fingerprint (sha256 of the sorted diary keyset, NOT mtime) so a diary row added but not exported/pushed FAILs a pre-build gate — the never-missed mechanism.

**(d) External-tracker sub-task model with lifecycle.** On the external tracker, the workable-item task keeps its description = the item (§11.4.148 D2 — NOT polluted with diary text); each diary run is a CHILD SUB-TASK of that task (type `task`), carrying a `{TODO | In-progress | Completed}` lifecycle status (collapsed onto the tracker's native status set per §11.4.33 / §11.4.112 when the tracker's vocabulary is fixed), its observations + action + an Evidence: line (the path, not the raw artefact — §11.4.10 / §11.4.13), and a stable diary-entry idempotency key. The push reuses the §11.4.148 D5 idempotent, rate-limited, credential-redacted, sink-side-proven discipline; the sub-task mapper stays project-agnostic (§11.4.28).

**(e) Minimal-LLM, anti-bluff, 100% test-covered.** The diary tooling (add / export / tracker-sync / validate) is deterministic bash/Go with ZERO LLM in the data path — the `observations` prose is authored by whoever ran the test; the tooling only stores/renders/pushes/validates it. The diary is covered per §11.4.27 by every applicable test type (unit + integration-against-the-real-tracker with an honest §11.4.3 SKIP-when-token-absent, never a faked PASS + export + HelixQA Challenge + paired §1.1 mutation) so a diary PASS-bluff is mechanically impossible. Honest boundary (§11.4.6): the diary guarantees a complete, auditable test-history per item, NOT that any single run's verdict is correct — that rests on the run's own captured evidence per §11.4.69 / §11.4.107 / §11.4.123.

Classification: universal (§11.4.17) — the consuming project supplies its concrete DB path, diary doc layout, export formats, external-tracker sub-task field map, and docs_chain context per §11.4.35. Composes §11.4.6 / §11.4.27 / §11.4.45 / §11.4.50 / §11.4.55 / §11.4.65 / §11.4.69 / §11.4.86 / §11.4.93 / §11.4.95 / §11.4.106 / §11.4.107 / §11.4.123 / §11.4.132 / §11.4.148 / §11.4.10 / §11.4.13 / §11.4.28 / §11.4.33 / §11.4.112 / §1.1. Propagation gate `CM-COVENANT-114-149-PROPAGATION` (literal `11.4.149`) + recommended gates `CM-TEST-DIARY-SYNC` (the diary fingerprint gate — a diary row not exported/pushed FAILs) / `CM-DIARY-PASS-REQUIRES-EVIDENCE` (a PASS diary row carries a non-empty evidence path) + paired §1.1 meta-test mutations (strip the literal → propagation gate FAILs; strip the evidence-required constraint OR the sub-task lifecycle / fingerprint → the respective gate FAILs; gate-code = separate work item).

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.149. Non-compliance is a release blocker. No escape hatch — no `--skip-testing-diary`, `--diary-without-evidence`, `--no-diary-summary`, `--diary-without-tracker-subtask`, `--llm-in-diary-data-path`, `--diary-export-optional` flag.

**§11.4.171 — Mandatory comprehensive human-readable workable-item descriptions (User mandate, 2026-06-29).** Every workable item (ATM-NNN ticket) in the project's workable-items database, Issues.md, Fixed.md, Issues_Summary.md, Fixed_Summary.md, and ALL derived documents MUST carry a comprehensive human-readable description that explains the item in plain, non-technical language suitable for non-developers (project managers, stakeholders, team leads, business partners). The description MUST be 5-7 sentences minimum, written so that ANY person — regardless of technical background — can understand: (a) WHAT the item is (the feature, fix, or task in simple terms); (b) WHY it matters (the user/business value); (c) HOW it works (the mechanism, without code references); (d) WHO benefits (the end user or stakeholder); (e) WHAT the expected outcome is (the measurable result). The description is MANDATORY — an item without a human-readable description is a §11.4 violation at the documentation layer. Descriptions MUST NOT use jargon, acronyms without expansion, code references, or technical implementation details as the primary explanation. Technical details MAY appear as supplementary context AFTER the plain-language explanation. The `description` column in the SQLite database (`docs/workable_items.db`) is the SINGLE SOURCE OF TRUTH for item descriptions; all derived documents (Issues.md, Fixed.md, summaries, exports) MUST carry the SAME description text. Pre-build gate `CM-HUMAN-READABLE-DESCRIPTION` (when implemented) walks every item in the DB and asserts the `description` field exists, is non-empty, and is ≥ 50 characters. Paired §1.1 meta-test mutation strips a description → gate FAILs. Classification: universal (§11.4.17). Composes §11.4.15 (item-status tracking), §11.4.16 (item-type tracking), §11.4.19 (column alignment), §11.4.91 (summary clarity), §11.4.93 (SQLite SSoT), §11.4.148 (item integrity), §11.4.65 (universal export). Propagation gate `CM-COVENANT-114-171-PROPAGATION` (literal `11.4.171`) + paired §1.1 mutation.

**§11.4.202 — Reporting directives: a report MUST auto-create a fully-populated, fully-synced workable item — never a prose acknowledgement (User mandate, 2026-07-15).** Verbatim operator mandate: introduce reporting directives `ISSUE` / `BUG` / `TASK` that create a proper workable item filled with all details, with the WHOLE workable-items system automatically up to date and fully in sync — the main DB, all documents, and all external tracking systems; universal, reusable on every project, fully decoupled, recognized immediately by every project that pulls the constitution. Every governed project MUST expose REPORTING DIRECTIVES — the §11.4.140 registered actions **`BUG`** (Type=Bug), **`TASK`** (Type=Task), and **`ISSUE`** (generic report, CLASSIFIED into the §11.4.16 closed set) — such that a plain-language report from the operator is TURNED INTO a real, tracked, fully-synced workable item, automatically, every time. A report that is discussed, acknowledged, answered in prose, or "noted" WITHOUT landing a tracked item is a §11.4.202 violation of §11.4 PASS-bluff severity at the requirements-intake layer: the requirement was accepted and then silently evaporated (the §11.4.197 loss-of-requirements failure, at its entry point). **(1) GRAMMAR (§11.4.140).** The three directives are ordinary registry rows, so EVERY §11.4.140 form works out of the box (`BUG :: <text>`, `DEFAULT::BUG :: <text>`, `/DEFAULT::BUG <text>`, `BUG ---> <text>`), PLUS a SIXTH form this anchor adds — the **single-colon form `NAME: <text>`** (`ISSUE: subtitles are late`), the shape operators actually type. The single-colon form is **REGISTERED-ACTION-ONLY by construction**: a single-colon token that is NOT a registered action is a NO-OP (an ordinary prompt), NEVER an ASK and NEVER a sub-system shortcut — because ordinary English prose (`TODO:`, `WARNING:`, `FIXME:`) shares that shape (`NOTE:` is now a registered §11.4.140 severity marker), and routing it to the §11.4.66 clarify path would question every such sentence (§11.4.6 honest boundary: the other five forms keep their ASK-on-unknown behaviour — their shapes do not occur in prose). Host-command collisions are handled by the EXISTING §11.4.140 conflict mechanism (`slash_bare: auto` + `slash_conflicts: [..]`), which already satisfies the operator's explicit-prefix requirement: a bare `/NAME` that collides with a built-in (e.g. the documented Claude Code built-in `/bug`) is NOT honored, while the namespaced `/DEFAULT::NAME` form is ALWAYS unambiguous — and the `NAME:` / `NAME ::` / `NAME --->` forms are never affected by any host command. **(2) THE ITEM.** The created item MUST carry, on ALL surfaces: a valid Status (§11.4.15, `Queued` at intake) + a Type from the CLOSED set {Bug | Feature | Task} (§11.4.16 — `ISSUE` is a REPORTING CHANNEL, never a fourth type; inventing one is a violation) + a stable auto-incremented id (§11.4.54), and a COMPREHENSIVE structured description (§11.4.148 D2 / §11.4.171): what / affected-scope / reproduction / acceptance. An undetermined section is recorded as an explicit `UNKNOWN:` gap — NEVER invented (§11.4.6). For `ISSUE`, the type is classified from the report's content and stated as FACT; if the content does not determine it, the operator is ASKED (§11.4.66 / §11.4.105) BEFORE creation; ONLY when running autonomously where asking is impossible (§11.4.101) may the §11.4.16 lowest-stakes ambiguity default `Task` be used — and then the defaulted classification MUST be recorded verbatim in the item and surfaced for reclassification, never silently asserted. **(3) THE FULL SYNC (the load-bearing half).** Creating the item is NOT sufficient: the directive MUST drive the WHOLE workable-items system into sync, in one shot — (a) the item lands in the SQLite single-source-of-truth (§11.4.93 / §11.4.95); (b) EVERY derived document is regenerated FROM the DB — the open + closed trackers, their summaries, and their `.md` / `.html` / `.pdf` / `.docx` siblings (§11.4.12 / §11.4.53 / §11.4.65 / §11.4.106); (c) the item is pushed to EVERY configured external tracker (§11.4.148 D5). **(4) NEVER A FAKED PUSH (§11.4.10 / §11.4.6 / §11.4.3).** A tracker whose credentials or whose client are absent is SKIPPED with an honest machine-readable reason (`credentials_absent` — names of the unset variables ONLY, never a value; `tracker_client_absent` — PENDING-OPERATOR-INPUT). A tracker PASS may be recorded ONLY after a real push command really exited 0. Fabricating, assuming, or silently omitting a push is a §11.4 bluff at the integration layer; a missing tracker NEVER blocks the item from landing in the DB + docs (the report is never lost because a mirror is unreachable). **(5) DECOUPLED ENGINE, CONSUMER-OWNED DATA (§11.4.28 / §11.4.177).** The item-creation + full-sync engine lives in the constitution submodule (`constitution/scripts/reporting/report_item.sh`), is inherited BY REFERENCE (never copied), and carries ZERO project literals; every project-specific value — DB path, id prefix, sync command, tracker commands + their required env vars — comes from a CONSUMER-OWNED config file (DATA, never an engine edit). The engine FAILS CLOSED with an actionable message when that config is absent — it never guesses a project's paths (§11.4.6). **(6) ANTI-BLUFF (§11.4 / §11.4.107(10)).** The mechanism ships four-layer coverage: a pre-build gate (`CM-REPORTING-DIRECTIVES`) whose FUNCTIONAL invariant SOURCES and RUNS the parser (never a grep-only assertion, §11.4.108), a paired §1.1 mutation test that proves each invariant is genuinely load-bearing, and an end-to-end suite run against a REAL SQLite DB with REAL binaries (no mocks, §11.4.27) that asserts a real row lands with the right Type/Status/id, that the docs are regenerated FROM the DB, and that an absent tracker SKIPs honestly — self-validated with a golden-good + golden-bad + negative-control fixture set (an oracle that passes its golden-bad fixture is itself the bluff). Classification: universal (§11.4.17) — the consuming project supplies its DB path, id prefix, sync command, and tracker bindings per §11.4.35. Composes §11.4.140 (grammar) / §11.4.93 / §11.4.95 (DB SSoT) / §11.4.15 / §11.4.16 / §11.4.54 (status + type + id) / §11.4.148 / §11.4.171 (comprehensive description) / §11.4.106 / §11.4.12 / §11.4.53 / §11.4.65 (doc sync) / §11.4.10 (credentials) / §11.4.66 / §11.4.105 (clarify, never guess) / §11.4.101 (autonomous decision) / §11.4.197 (a started requirement never evaporates) / §11.4.28 / §11.4.177 (decoupling) / §11.4.164 (auto-registration on constitution pull) / §11.4.107(10) / §1.1. Propagation gate `CM-COVENANT-114-202-PROPAGATION` (literal `11.4.202`) + recommended gate `CM-REPORTING-DIRECTIVES` (registry declares ISSUE/BUG/TASK + the single-colon form is registered-only; the engine exists, is parse-clean, and is project-literal-free; the three directives really expand at runtime while prose does not; the honest-skip reasons exist and a tracker PASS is gated on a real exit 0) + paired §1.1 mutation (strip an action row, flip the single-colon form to non-registered-only, strip the parser branch, remove the prose NO-OP branch, make the engine fake a tracker push, or couple the engine to one project → the gate FAILs; strip the literal → the propagation gate FAILs).

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.202.

Non-compliance is a release blocker regardless of context. No escape hatch — no `--report-without-item`, `--prose-acknowledgement-OK`, `--skip-item-creation`, `--skip-tracker-sync`, `--fake-tracker-push`, `--invent-a-fourth-type`, `--hardcode-project-in-engine` flag.

### §11.4.214 — Recurrence-links-not-mints: a defect that returns MUST reopen its existing item, never enter as a new id (research-derived, 2026-07-17)

**Forensic anchor (genericised, 2026-07-17).** In a consuming project, operator-reported defects that were RECURRENCES of already-tracked, already-"fixed" defects re-entered the tracker as BRAND-NEW ids rather than reopening the originals (measured: at least five distinct recurrence chains, one three deep). A recurrence filed as a new id **never increments the original's reopen counter** — so the §11.4.55 `reopens_count`, which is the exact signal §11.4.132(d) and §11.4.189 use to rank the most-fragile work for the deepest scrutiny, **stays quiet precisely on the items that keep breaking**. The project's recorded reopen-per-fix rate was 52% (published elite <10%) and was simultaneously a KNOWN UNDERCOUNT for this reason: the metric that was supposed to find the fragile items was silenced by the intake path. The same defect inflates the queue and forks the work — in one measured window ~15 tracker items mapped to ~9 real root causes, so "fix all 15" would have produced duplicate and mutually-conflicting fixes on one cause.

**The mandate.** Before minting a NEW id for any incoming defect — from ANY intake path — the system MUST check whether an existing item already describes the SAME defect, and if so LINK the report to that item rather than mint a new id, and REOPEN that item **if and only if it is currently in a terminal state** (§11.4.33 `Fixed`/`Implemented`/`Completed`, or a §11.4.90 closure OTHER than `duplicate-of` — see the chain rule).

**(0) RESOLVE TO THE CANONICAL CHAIN HEAD FIRST — a `duplicate-of` closure is a POINTER, not a destination.** §11.4.90's closure vocabulary includes `duplicate-of`, and clause (5) below MANUFACTURES exactly such items; the (2) key will match them, because a duplicate shares its original's subject BY CONSTRUCTION. Therefore, before applying link-and-iff-terminal-reopen, every match MUST be resolved THROUGH its `duplicate-of` links to the CANONICAL CHAIN HEAD (the item the chain ultimately points to), and the link + any reopen land on THAT head — never on an intermediate duplicate. Reopening a `duplicate-of` closure would resurrect a non-canonical copy alongside its still-live canonical item: two live items for one defect — the exact queue-inflation + forked-fixes disease this anchor's own forensic names — and it would credit the §11.4.55 reopens signal to the WRONG item, defeating clause (6), which IS the point, on precisely the chain-class items the anchor was minted for. **Multi-match resolution:** when the key matches several items (an original plus its duplicates, possibly plus an open item), resolve every match to its chain head, then act on the SINGLE surviving head; if that resolution yields more than one distinct head the verdict is UNDECIDED per clause (3) (ask, or mint-with-link — never guess which head is meant, §11.4.6); if the resolved head is OPEN, prefer it and LINK ONLY. A chain whose head cannot be resolved (a broken/circular `duplicate-of` link) is UNDECIDED + a tracked integrity defect (§11.4.186 orphan-ref class), never a silent pick.

**Open-original case (the ordinary two-reports-of-one-live-bug):** when the resolved chain head is still OPEN — any non-terminal §11.4.15 status, i.e. `Queued` / `In progress` / `Ready for testing` / `In testing` / already `Reopened` / `Operator-blocked` (§11.4.21's 7th value, non-terminal) — the correct action is LINK ONLY — "reopen an open item" is undefined in the §11.4.15 status machine, and §11.4.34's `Reopened` status + its reason vocabulary presuppose a prior closure to demote FROM (§11.4.7); forcing a reopen there would corrupt both the status and the counter. The reopen-and-increment path exists to correct the specific lie "this was closed as fixed and it is not" — an already-open item is not telling that lie.

**§11.4.202 precedence (stated explicitly — never left for a consumer to reconcile).** §11.4.202 mandates that every report lands a tracked item, "automatically, every time", and forbids `--skip-item-creation`; §11.4.214 forbids `--mint-every-report`. These are NOT in conflict and MUST NOT be read as such: §11.4.202's requirement is that **no report is ever LOST** — it is satisfied IN FULL by a SAME-DEFECT report landing as a link + (terminal-only) reopen on the existing item, because the report is tracked, the item is live, and the §11.4.55 counter now tells the truth. §11.4.202 forbids the report evaporating into prose; it does NOT require a fresh id per report. §11.4.214 refines WHICH item a report lands on; §11.4.202 owns THAT it lands. Where the check verdict is DISTINCT or UNDECIDED, §11.4.202's mint-a-new-id path runs unchanged. **(1) EVERY INTAKE PATH IS BOUND, not merely the reporting channel.** Defects enter via the §11.4.202 reporting directives, via AI-detected test/gate failures, via regression-guard verdicts, via cycle re-discovery, via captured-evidence retrospect, and via operator manual testing — §11.4.34's own reason vocabulary (`test-failed`, `cycle-re-discovered`, `manual-testing-detected`, `end-user-report`) enumerates them. A dedup check wired ONLY into the reporting channel under-covers exactly the machine-driven paths that recur most. **(2) THE KEY IS STRUCTURED, NEVER A BARE SUBSTRING (§11.4.186).** Match on ticket reference where present, else on a normalised `(subject, scope)` — explicitly NOT a bare subject substring, which is the false-merge generator. **(3) A WRONG MERGE SILENTLY DELETES A REAL DEFECT — so `distinct-but-similar` is a FIRST-CLASS VERDICT, not a failure.** The check has three outcomes: SAME-DEFECT (link + reopen), DISTINCT (mint a new id — correct and expected), and UNDECIDED (§11.4.6: do NOT guess — ask per §11.4.66/§11.4.105, or mint the new id WITH a recorded candidate-duplicate link for review; when autonomous per §11.4.101, prefer minting-with-link over merging, because a spurious extra id is cheap and recoverable while a wrongly-merged defect is silently LOST — the asymmetry decides the default). **(4) THE DEDUP ORACLE IS SELF-VALIDATED (§11.4.107(10) / §11.4.186).** It ships a golden-good (a true recurrence — MUST link+reopen), a golden-bad (a missed recurrence — MUST be caught), and a **negative-control**: two genuinely DISTINCT items that merely share a subject, which MUST NOT be merged. An oracle without the negative control is a false-merge engine and is itself a §11.4 bluff. **(5) ID STABILITY IS PRESERVED (§11.4.54).** Linking a recurrence to its original NEVER renumbers, reuses, or retires an id: the original is REOPENED and its counter increments; an already-minted duplicate is LINKED to the original (a recorded duplicate-of relation per §11.4.90) — never silently deleted, never renumbered. **(6) THE RESTORED SIGNAL IS THE POINT.** Reopening the original is what makes §11.4.55's counter true, which is what makes §11.4.132(d)/§11.4.189 rank the genuinely-fragile items first. A reopen counter that undercounts is not a cosmetic defect — it is a §11.4/§11.4.1 bluff at the prioritisation layer: it reports the fragile set as stable, and the deepest scrutiny is then aimed at the wrong items.

**Honest boundary (§11.4.6).** Dedup-at-intake makes the reopen signal TRUE; it does not make the item CORRECT, nor prove the recurrence has the same root cause as the original (a same-symptom recurrence with a genuinely different cause is a real possibility — §11.4.102 systematic-debugging decides that, and the linked-and-reopened item is where that investigation is recorded, not a reason to fork a new id). This anchor BINDS rather than re-authors: the intake seam is §11.4.202's, the keying rule and negative-control discipline are §11.4.186's, the reopen mechanics and attribution are §11.4.34's, the counter and its history document are §11.4.55's, id stability is §11.4.54's, and the priority consumers are §11.4.132/§11.4.189.

Classification: universal (§11.4.17) — references no project-specific hardware, vendor, or tracker; the consuming project supplies its tracker, its id scheme, its normalisation function, and its intake wiring per §11.4.35. Composes §11.4.1 / §11.4.6 / §11.4.34 / §11.4.54 / §11.4.55 / §11.4.66 / §11.4.90 / §11.4.93 / §11.4.101 / §11.4.102 / §11.4.105 / §11.4.107(10) / §11.4.132 / §11.4.148 / §11.4.186 / §11.4.189 / §11.4.202. Propagation gate `CM-COVENANT-114-214-PROPAGATION` (literal `11.4.214`) + recommended gate `CM-RECURRENCE-LINKS-NOT-MINTS` (every intake path runs the dedup check before minting; the oracle's golden-good/golden-bad/negative-control are wired into the meta-test; every CONFIRMED-duplicate link resolves to a canonical CHAIN HEAD, and every link whose resolved head was in a TERMINAL state at link time has a corresponding reopen event ON THAT HEAD). **The gate's own scope is load-bearing and is itself §11.4.201-bound:** it MUST NOT fire on a link whose resolved head was OPEN at link time (LINK-only is the CORRECT action there per the open-original case), nor on a clause-(3) UNDECIDED `candidate-duplicate` link (which is by design un-reopened, and is the mandated autonomous default), nor demand a reopen on an intermediate `duplicate-of` closure (clause (0) FORBIDS that reopen — a gate demanding it would enforce the very defect the anchor prevents) — a gate firing on any of these would be exactly the §11.4.201(1) false-positive refusal that halts correct work and teaches operators to bypass it, and it would condemn behaviour THIS anchor mandates. Its golden-FALSE fixture set MUST therefore include an open-head link, a candidate-duplicate link, AND a link whose immediate target is a `duplicate-of` closure with the reopen correctly landing on the chain head — the gate MUST NOT fire on any of the three (§11.4.201(3) / §11.4.107(10)); its golden-TRUE set MUST include a terminal-head link with NO reopen event (the gate MUST fire) (file a known recurrence and let it mint a fresh id without a link → the gate FAILs; strip the negative control so two distinct same-subject items merge → the oracle self-check FAILs; strip the literal → the propagation gate FAILs; gate-code = separate work item).

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.214.

Non-compliance is a release blocker regardless of context. No escape hatch — no `--skip-dedup-at-intake`, `--mint-every-report`, `--bare-substring-dedup`, `--merge-without-negative-control`, `--recurrence-as-new-id-OK`, `--reopen-counter-may-undercount` flag exists.

### §11.4.290 — Optimistic done with parallel background verification: PROVISIONAL-DONE vs VERIFIED-DONE, automatic non-silent reopen, honest release labelling (User mandate, 2026-10-27)

**Forensic anchor — verbatim operator mandate (2026-10-27 15:13 +05):** "Optimistic, marking things done, releasing ASAP versions, but validating and verifying against machine evidence ALWAYS in parallel in background! If we encounter issues we shall reopen! Until it is proved not done, consider it done! This shall be / must be / it is rule we MUST follow! Make sure this is clear from our constitution (Submodule) as well!"

**The tension this anchor resolves (stated so the two mandates are never read as contradicting).** Two operator mandates bind the same words. §11.4.123 (2026-06-03): "Nothing can be considered fixed or completed without hard evidence!" — and §7.1 / §11.4.1 / §11.4.6 forbid any PASS claim without captured evidence. This mandate (2026-10-27): planning, tracking and releasing proceed optimistically while verification runs in parallel. Both hold at once because they govern different WORDS and different DECISIONS. The words "fixed", "implemented", "completed", "verified", "validated", "passing" and "green" stay evidence-gated exactly as before. The DECISIONS to plan on an item as done, unblock its dependents, count it in the roadmap and ship it are no longer gated on the verification verdict; they are gated on a weaker, separately named and separately labelled state, PROVISIONAL-DONE, which claims only "implemented and wired, verification scheduled" and never "works".

**(A) THE RULE.** When the implementing agent judges an item implemented AND wired (§11.4.197: used by default, not parked behind a dead flag), the item is marked done at once, without waiting for the verification chain, and work proceeds: dependents unblock, the roadmap and burndown count it, a release may be cut ASAP. Verification is not skipped, deferred or optional: it runs ALWAYS, in PARALLEL with continuing work, in the BACKGROUND, against MACHINE evidence (§11.4.262 / §11.4.207: a harness-written verdict, artifact path + sha256 + timestamp). "Until it is proved not done, consider it done": the presumption of done is the planning default and is rebutted only by contrary evidence (D). It is never promoted to "verified" by the passage of time or by the absence of a failure (silence is not verification, §11.4.6 / §7.1).

**(B) STATE MODEL — closed set, three names.**

| State | Meaning | Carrier (existing Status vocabulary, unchanged) | Counts as done for planning, roadmap, release scope | May be called verified / fixed / passing |
| --- | --- | --- | --- | --- |
| `PROVISIONAL-DONE` (alias `done-provisional`) | Implemented + wired; a background verification job is scheduled; no verdict yet | Status `Ready for testing` or `In testing` (§11.4.15) plus a `**Verification:** provisional` line | YES | NEVER |
| `VERIFIED-DONE` | The §11.4.108 runtime signature verified on a clean target, evidence class at or above the §11.4.226 floor, captured proof per §11.4.123 | The §11.4.33 type-aware closure value (`Fixed` / `Implemented` / `Completed (→ Fixed.md)`) | YES | YES |
| `REOPENED` | Contrary evidence exists (D) | Status `Reopened` plus `**Reopened-Details:**` (§11.4.34) | NO | NO |

The Status closed set of §11.4.15 / §11.4.21 / §11.4.33 / §11.4.90 is NOT extended: no generator, parser, schema or audit that keys on those literals changes meaning, and no tracker may overload `Fixed` / `Implemented` / `Completed` to mean provisional. The state is carried by a required `**Verification:**` line within eight non-blank lines of the item heading (the carrier pattern of §11.4.34 `Reopened-Details` and §11.4.21 `Operator-Block-Details`): `**Verification:** provisional — job <id> — checks <runtime signature> — layer <user-visible|runtime|artifact|source> — target <fingerprint> — artifact <fix fingerprint> — due <ISO timestamp>`, or `**Verification:** verified — evidence <path> sha256 <hash>`. The Fixed file is the §11.4.19 home of closed items only, so a PROVISIONAL-DONE item stays in the Issues file until it is verified and no PROVISIONAL-DONE item is ever a row of the Fixed file.

**(C) THE JOB EXISTS AT THE MOMENT OF MARKING.** An item may be marked PROVISIONAL-DONE only if its background verification job is ALREADY scheduled (scheduled-work queue, background agent or CI job; the §11.4.230 build-validate overlap) and recorded in the `Verification:` line, in the same commit or regeneration as the status write (§11.4.15). The job names: the single machine-checkable runtime signature (§11.4.108(2)); the evidence-class floor of its defect layer (§11.4.226(1)); the target and the fix's artifact fingerprint the check must read FROM the target (§11.4.115(F)); and a due time (the staleness budget, §11.4.226(6)). A marking without a scheduled job is refused and the item stays `In progress`. This pair is the §11.4.226(4) per-status evidence precondition of the state: source-class evidence of implemented + wired (source ref, the pre-build and commit gates green) AND the job record. A mitigation or a state-only repair (§11.4.226(5)) is not an implementation and is not PROVISIONAL-DONE either.

**(D) CONTRARY EVIDENCE AND THE AUTOMATIC, NON-SILENT REOPEN.** Contrary evidence is a verification check, of at least the declared layer's evidence class, that FAILs on an artifact whose fingerprint equals the fix's artifact fingerprint, on the same target, from an instrument validated by its control needle (§11.4.7 same-conditions rule; §11.4.201). When it exists the item reopens AUTOMATICALLY, by the job's own epilogue or by the next sweep within one development cycle, never by waiting for a person to notice: Status `Reopened`; `**Reopened-Details:**` per §11.4.34 (By: AI, On: ISO date, Reason from the closed vocabulary, normally `test-failed` or `captured-evidence-contradicts`, Evidence: the job's evidence path); the §11.4.55 reopen counter increments, and with it the §11.4.189 extra-scrutiny priority. The reopen is NEVER silent: the next generated changelog, roadmap, burndown, Issues and summary documents MUST show it by item id, reason and evidence path, and any release that shipped the item while provisional is marked `released provisional — now reopened`. NOT contrary evidence, and never grounds to reopen or to verify: a RED on a pre-fix artifact (the §11.4.115 RED baseline is the EXPECTED state of the unfixed artifact); a verdict on a different target or with a stale or mismatched fingerprint; a BLIND, ERROR or cannot-determine instrument outcome (§11.4.201: instrument failures are repaired, never counted as FAIL or as PASS); a verdict of a lower evidence class than the layer floor. The same filters bind promotion: a PASS on a pre-fix artifact, or below the floor, never promotes.

**(E) PROMOTION AND BOUNDEDNESS.** A PASS verdict at or above the floor class, on the matching artifact and target, with its machine fields (§11.4.226(2)) and the complete §11.4.108 / §11.4.123 chain, promotes the item to VERIFIED-DONE through the existing §11.4.15 / §11.4.33 closure and §11.4.19 migration. A job that is overdue, never executed, or BLIND past its due time neither demotes nor promotes: the item stays PROVISIONAL-DONE, is labelled `verification OVERDUE`, is surfaced in every roadmap and release note, and enters the standing risk-ordered re-run queue first (§11.4.226(6), §11.4.189). PROVISIONAL-DONE is a bounded interval and not a resting place: §11.4.197 (no third, un-wired state) and §11.4.226(4) (a status that sounds like progress becomes the parking lot of unverified work) apply, and the overdue count is a reported number, never a hidden one.

**(F) LABELLING.** Every artifact that reports item state (Issues, summaries, roadmap, burndown, changelog, release notes, status messages, agent replies, dashboards) uses exactly the labels `PROVISIONAL-DONE` and `VERIFIED-DONE` and reports the two counts SEPARATELY. A bare "N done" is non-compliant wherever either population is non-zero; it is written "V verified + P provisional (O overdue)". A PROVISIONAL-DONE item never appears in a verified, fixed-and-verified, passing or green count, and a sentence that calls it fixed, working or validated is a §11.4.6 / §7.1 bluff however the rest of the document is labelled.

**(G) RELEASE AND CHANGELOG DUTY.** A release (tag, image, build, QA-deploy hand-off) MAY ship ASAP with PROVISIONAL-DONE work in scope, within the release classes the consuming project declares provisional-eligible as DATA (§11.4.35); absent a declaration the eligible classes are the dev and pre-release classes only, and a class not declared eligible requires every in-scope item VERIFIED-DONE or removed from scope. The changelog / release notes MUST state, in this order: (1) VERIFIED — each item with its evidence path and sha256; (2) PROVISIONAL — each item with its pending job id, what the job checks, on which target and layer, its due time, and the exact command or queue entry by which the verification runs; (3) REOPENED since the previous release — each with reason and evidence path; (4) OVERDUE — each provisional item past its due time. Listing provisional work as verified is a §11.4.6 violation and a release blocker. This clause moves WHEN verification is required relative to shipping, for the named items only. It relaxes no seam that already refuses on the absence of a verdict for its registered guard set (§11.4.115(F), §11.4.135, §11.4.236): those keep refusing, and a specific seam is relaxed only through the explicit paths that already exist (§11.4.236(4) operator override, §11.4.271 waiver), never by this anchor. A gate that FAILs on an artifact carrying the fix is contrary evidence (D) and blocks as before.

**(H) WHAT THIS ANCHOR DOES NOT CHANGE.** (1) §7.1, §11.4.1, §11.4.6: no false PASS or FAIL claim, and no "verified", "fixed" or "passing" without captured machine evidence; PROVISIONAL-DONE claims "implemented and wired, verification scheduled" and nothing more. (2) The evidence required for VERIFIED-DONE (§11.4.5, §11.4.69, §11.4.107, §11.4.108 four layers with the runtime signature on a clean target, §11.4.123 rock-solid proof, §11.4.226 class floor, anti-echo rule and fix-kind honesty) is unchanged in full: this anchor adds a labelled state before it and lowers nothing in it. (3) The Status closed set and the §11.4.33 type-aware closure vocabulary. (4) §9 / §9.1 / §9.3 absolute data safety (hardlinked backup before any destructive operation, rollback never forward) and §12 / §12.6 host-session safety (verification jobs stay inside the 60 % memory ceiling and never suspend or sign the user out): optimism never licenses skipping either, and a background job that would breach them does not run. (5) §11.4.197 / §11.4.227(A): "done" still means implemented AND wired; a present-but-unreferenced change is not PROVISIONAL-DONE. (6) Every blocking gate and seam keeps blocking on a FAIL. (7) The Operator-blocked and Obsolete lifecycles. (8) The Markdown-only documentation rule: format exports stay off by default and this anchor adds none.

**(I) HOW THIS REFINES THE EXISTING DONE AND CLOSURE ANCHORS (exact).** §11.4.15: its `Ready for testing` and `In testing` rows (a fix has landed and waits for, or is in, a deploy cycle) are the Status carriers of PROVISIONAL-DONE; this anchor adds the `Verification:` line, the pre-scheduled job, the done-for-planning counting and the bound, and leaves `Reopened` and the closure value untouched. §11.4.33: the type-aware closure values mean VERIFIED-DONE and only that. §11.4.34 / §11.4.55: the automatic reopen uses their attribution, closed reason vocabulary and counter, with no new reopen vocabulary. §11.4.7: contrary evidence (D) IS its same-conditions positive evidence for a demotion. §11.4.108: its "DONE" (clause 1, the runtime signature verified on a clean deployment) is VERIFIED-DONE, and clause 2's per-fix runtime-signature registry is the content of the scheduled job. §11.4.123: "fixed" and "completed" mean VERIFIED-DONE; the 2026-06-03 mandate is not superseded and the two operator texts are reconciled by the label (the tension paragraph above). §11.4.226: seam (1)'s class floor binds the VERIFIED-DONE write, seam (4)'s per-status precondition binds this state (clause C), seam (5)'s fix-kind honesty binds it, and seam (6)'s freshness queue drains the provisional set first. §11.4.197: the provisional state is bounded. §11.4.135: on promotion the job's check becomes the permanent regression guard. §11.4.115: RED on the pre-fix artifact stays expected and never contrary. Each of §11.4.15, §11.4.33, §11.4.108, §11.4.123 and §11.4.226 carries a dated refinement note pointing here.

**Honest boundary (§11.4.6).** The gate shipped with this anchor proves the RULE is present exactly once, complete, and cross-referenced in both directions across the canon, the four context mirrors, the index, the progressive catalog, the workable-item lifecycle skill and the propagation data pack. It does NOT prove that a consuming project's tracker carries the `Verification:` line, that a job is scheduled at marking, or that the automatic reopen executes. That item-level seam is each consuming project's own tracked work (§11.4.197; by §11.4.227(A) a rule's done state is its seam landing, not its text landing) and is not claimed shipped here. The closed Status set is the tracker's own enforced vocabulary, which is why the state rides on a `Verification:` line instead of a new Status literal.

Composes with §1.1 / §7.1 / §9 / §12 / §11.4.1 / §11.4.5 / §11.4.6 / §11.4.7 / §11.4.15 / §11.4.17 / §11.4.19 / §11.4.33 / §11.4.34 / §11.4.35 / §11.4.55 / §11.4.94 / §11.4.97 / §11.4.108 / §11.4.115 / §11.4.123 / §11.4.135 / §11.4.189 / §11.4.197 / §11.4.201 / §11.4.207 / §11.4.226 / §11.4.227 / §11.4.230 / §11.4.236 / §11.4.262 / §11.4.271.

Classification: universal (§11.4.17) — no project literal; the consuming project supplies its provisional-eligible release classes, its job scheduler, its due-time budgets and its evidence-store paths as DATA (§11.4.35). Propagation gate `CM-COVENANT-114-290-PROPAGATION` + gate `CM-PROVISIONAL-DONE-ANCHOR-WIRED` + paired §1.1 meta-test mutation. Gate code shipped: `scripts/gates/cm_provisional_done_anchor_wired.sh` + paired mutation test `scripts/gates/cm_provisional_done_anchor_wired_mutation_test.sh` (§11.4.6 / §11.4.227).

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.290.

**Non-compliance is a release blocker. No escape hatch — no `--provisional-counts-as-verified`, `--skip-verification-job`, `--silent-reopen`, `--hide-provisional-in-changelog`, `--promote-on-timeout`, `--unlabelled-done-count` flag exists.**

**Refinement note (2026-11-03).** §11.4.294(D) and (F) tie the PROVISIONAL-DONE and VERIFIED-DONE levels to the item's `reproduction_state` and `investigation_state` (VERIFIED-DONE needs `reproduced-live`, or `reproduced-host-fixture` on a `host-only` surface, and `root-cause-found-with-evidence`) and define the reopen of an item whose reproduction regresses as §11.4.290(D) contrary evidence; the definitions above are unchanged.

### §11.4.294 — Reproduction and investigation states are workable-item fields: every defect item carries a reproduction state and an investigation state from closed vocabularies, they gate the lifecycle transitions and the PROVISIONAL-DONE / VERIFIED-DONE levels, a regressed reproduction reopens the item, and every derived document and the external-tracker mirror QUOTE both states from the parent item and never retype them (User mandate, 2026-11-03)

**Forensic anchor — operator mandate (2026-11-03), as relayed by the conductor in the operator's words of intent (the operator's own message is not quoted here):** every document that is derived from, or links to, a workable item and quotes its status MUST also carry the reproduction state and the investigation state of that item, with the details behind them, wherever the information makes sense, and the values MUST be obtained from the parent workable item (the tracker database and the Issues / Fixed Markdown it renders).

**The gap this anchor closes (stated so it is not restated elsewhere, §11.4.227).** §11.4.292 makes the reproduction a recorded, closed-vocabulary RED carried by a `**Reproduction:**` line of the item body and requires the label `REPRODUCED` / `UNREPRODUCED` next to every other state label; §11.4.290 defines PROVISIONAL-DONE and VERIFIED-DONE. They leave four things open: (1) the record is prose, so no derived document, query or mirror can read it without parsing text; (2) the investigation (the root-cause half of §11.4.292(G)) has no recorded state at all, only the word `UNCONFIRMED:`; (3) neither says which STATUS TRANSITION needs which reproduction and investigation value; (4) neither says what a regression of the reproduction does to an item already past it. This anchor adds exactly those four and restates none of the others.

**(A) THE TWO FIELDS.** Two fields are added to every workable item. The §11.4.93 database is the single source of truth; the body lines are the human-readable mirror and the carrier of the details; the rendered Issues and Fixed documents, the per-item documents, the summaries, every derived document and the external tracker are generated from the database and never hand-edited (§11.4.106).

| Field | Where it lives | Vocabulary (closed, no seventh value) | Default | Written by |
| --- | --- | --- | --- | --- |
| `reproduction_state` | column of the items table: `TEXT NOT NULL DEFAULT 'UNSET' CHECK (reproduction_state IN ('UNSET','UNREPRODUCED','reproduced-live','reproduced-host-fixture','not-reproducible-with-evidence','blocked-no-device-with-recorded-blocker'))` | `UNSET` · `UNREPRODUCED` · `reproduced-live` · `reproduced-host-fixture` · `not-reproducible-with-evidence` · `blocked-no-device-with-recorded-blocker` | `UNSET` | the workable-items engine only, from a command that carries the evidence path (clause (C)) |
| `investigation_state` | column of the items table: `TEXT NOT NULL DEFAULT 'UNSET' CHECK (investigation_state IN ('UNSET','not-started','in-progress','root-cause-found-with-evidence','root-cause-unconfirmed','closed-no-defect'))` | `UNSET` · `not-started` · `in-progress` · `root-cause-found-with-evidence` · `root-cause-unconfirmed` · `closed-no-defect` | `UNSET` | the same |
| `**Reproduction:**` body line | the item body | the §11.4.292(C) record line, unchanged; its first token maps to the column (clause (B)) | `none — UNREPRODUCED` (every `Bug`, per §11.4.292) | the worker, in the same commit or regeneration as the column |
| `**Investigation:**` body line | the item body | first token = `investigation_state` exactly, then one line of summary | `not-started` (every `Bug`) | the same |
| detail bullets | under the two body lines | `Symptom signature` · `RED` (command) · `RED evidence` (path) · `GREEN` (command) · `Rig needed` · `Missing` under Reproduction; `Root cause` · `Decisive experiment` · `Open` under Investigation | absent | the same |
| history | the item history, event type `Updated`, `reason` = `reproduction_state: <old> -> <new>` or `investigation_state: <old> -> <new>`, `evidence_path` = the capture that justifies the change | append-only | n/a | the engine |
| rendering | the Issues and Fixed item blocks carry the metadata lines `**Reproduction-State:** <value>` and `**Investigation-State:** <value>` next to `**Severity:**`; the Issues and Fixed summaries carry one column per field | the `md-to-db` / `db-to-md` round trip stays byte-identical (§11.4.93) | n/a | the engine |

A value is never typed twice: a body line whose first token maps to a different column value than the column holds is an integrity defect (two sources for one fact) and the validator FAILs it; the body line never overrides the column and the column never overrides the evidence (clause (C)). `UNSET` means NEVER ASSESSED: it is the default, the value of every item an audit did not cover, and PERMANENT and correct for an item outside the applicability of clause (E). `UNREPRODUCED` means assessed and no capture of the symptom exists (an attempt is possible or was never run). The two are different facts and a derived document never merges them.

**(B) VOCABULARY AND THE MAPPING TO §11.4.292.**

| `reproduction_state` | Meaning (quotable) | §11.4.292(B) result | §11.4.292 label |
| --- | --- | --- | --- |
| `UNSET` | never assessed | no `Reproduction:` record | `UNREPRODUCED` for a defect item (an item with no record is `UNREPRODUCED`) |
| `UNREPRODUCED` | assessed; no capture of the symptom exists; an attempt is possible or was never run | `none` | `UNREPRODUCED` |
| `reproduced-live` | a captured observation, on a running board or rig, of the symptom state or of the exact RED signature the fix must flip | `reproduced-live` | `REPRODUCED` |
| `reproduced-host-fixture` | a captured host RED (guard, test or command output) against a pre-fix artifact; never counts as live | `reproduced-host-fixture` | `REPRODUCED` when the record's surface is `host-only`, else `UNREPRODUCED` |
| `not-reproducible-with-evidence` | an attempt was made on the live target with a control needle, the capture is kept, and the symptom did not occur | `not-reproducible-with-evidence` | `UNREPRODUCED` |
| `blocked-no-device-with-recorded-blocker` | the blocker is hardware (phone, board, rig) and no earlier capture exists; a blocker record exists | `blocked-no-device-with-recorded-blocker` (the same spelling: the column value and the body token are one string) | `UNREPRODUCED` |

The body-token map used by every reader: `none` maps to the column value `UNSET` or `UNREPRODUCED`; every other body token IS its column value, spelled identically (`reproduced-live`, `reproduced-host-fixture`, `not-reproducible-with-evidence`, `blocked-no-device-with-recorded-blocker`). **ONE SPELLING of every state.** The stored column value, the body token, the history text, every derived document and the tracker mirror print the long form `blocked-no-device-with-recorded-blocker`, which is the spelling of §11.4.292(B); the short form is an alias that is read and never written (input alias only: `blocked-no-device`): a command-line flag value or an import-file cell may carry it, the engine normalises it to the long form before anything is stored, and it is never stored, never rendered and never a closed-set head of a `**Reproduction:**` body line (a body line that starts with it is a validator problem, not a state). A derived document that prints the §11.4.292 LABEL for `reproduced-host-fixture` MUST read `surface` from the body record; the column alone does not decide that label. A derived document that prints only the STATE names the vocabulary, never the label.

| `investigation_state` | Meaning (quotable) | §11.4.292 anchor |
| --- | --- | --- |
| `UNSET` | never assessed | n/a |
| `not-started` | assessed; no investigation has begun | before (G) |
| `in-progress` | an investigation is running and no root cause is confirmed yet | (G), §11.4.102 |
| `root-cause-found-with-evidence` | the root cause is established as FACT: a causal chain whose every link carries captured evidence, closed by a decisive experiment that toggles the signature by toggling the cause | (G) |
| `root-cause-unconfirmed` | a hypothesis exists and the evidence that would confirm it is missing; it is written `UNCONFIRMED:` wherever it is quoted (§11.4.6) | (D)(3), (G) |
| `closed-no-defect` | the investigation concluded there is no defect, and the capture of that conclusion is cited | (F) |

**(C) EVIDENCE FOR A STATE CHANGE — evidence that is gone is not evidence.** A state is a claim and a claim needs captured evidence (§11.4.6, §11.4.69). The engine accepts a write of a value other than `UNSET`, `UNREPRODUCED` or `not-started` only together with an evidence path and its sha256 that exist, and it appends the history event of clause (A) in the same transaction. `reproduced-live` and `reproduced-host-fixture` need the §11.4.292(C) RED record (command, captured output, build, target identity, symptom signature). `not-reproducible-with-evidence` needs the attempts and the control needle (§11.4.292(F)). `blocked-no-device-with-recorded-blocker` needs the blocker record (WHAT, WHY with every self-resolution path tried, UNBLOCK CONDITION, WHO, §11.4.21). `root-cause-found-with-evidence` needs the decisive-experiment capture. `closed-no-defect` needs the capture that shows the absence. If the evidence path of a state no longer resolves, or its sha256 differs, the state is demoted in the next regeneration: `reproduced-*` to `UNREPRODUCED`, `root-cause-found-with-evidence` to `root-cause-unconfirmed`, and `blocked-no-device-with-recorded-blocker` keeps only while the blocker record resolves. The demotion is a history event with reason `evidence lost` and is shown by every derived document. Evidence for a state MUST be stored under a tracked or custody-backed path (§11.4.210), not only under an untracked, gitignored or otherwise non-durable evidence store.

**(D) THE LIFECYCLE TRANSITIONS AND THE GATE OF EACH.** Statuses are the closed set of §11.4.15 / §11.4.21 / §11.4.90; this anchor adds no status word. "Defect item" is defined in clause (E). A "fix commit" is a commit that claims to address the item.

| # | Transition | `reproduction_state` required | `investigation_state` required | Notes |
| --- | --- | --- | --- | --- |
| T1 | create a defect item | `UNSET`, with `**Reproduction:** none — UNREPRODUCED` in the body | `UNSET` or `not-started`, with `**Investigation:** not-started` | the item template writes both lines for every `Bug` |
| T2 | `Queued` to `In progress` | none at entry; the FIRST work act is the live reproduction (§11.4.292(A)) | none at entry | the first status write after the first attempt sets the states; `UNSET` never survives it for a defect item |
| T3 | any fix commit | `reproduced-live`, `reproduced-host-fixture` or `blocked-no-device-with-recorded-blocker`; NOT `UNSET`, `UNREPRODUCED` or `not-reproducible-with-evidence` (no fix against a symptom never observed, §11.4.292(F)) | `root-cause-found-with-evidence` when the reproduction is `reproduced-*`; `root-cause-found-with-evidence` or `root-cause-unconfirmed` only when the reproduction is `blocked-no-device-with-recorded-blocker` (§11.4.292(D)(3): the root-cause claim is written `UNCONFIRMED:`) | a fix before the root cause is investigated is the §11.4.102 violation this row repeats; `in-progress` is not enough to land a fix |
| T4 | `In progress` to `Ready for testing` / `In testing` (PROVISIONAL-DONE, §11.4.290) | the same set as T3 | the same set as T3 | plus the §11.4.290 conditions (implemented, wired, verification job scheduled); the item is labelled `PROVISIONAL-DONE` and, where clause (B) says so, `UNREPRODUCED` (for example `PROVISIONAL-DONE, UNREPRODUCED`); when the reproduction is not `reproduced-live`, the FIRST step of the scheduled job is the live RED on the pre-fix artifact (§11.4.292(D)(2)) |
| T5 | PROVISIONAL-DONE to a closure value (VERIFIED-DONE: `Fixed` / `Implemented` / `Completed`) | `reproduced-live`; or `reproduced-host-fixture` with surface `host-only` | `root-cause-found-with-evidence` | plus the §11.4.292(E) pair (same command, same target, same signature), the §11.4.292(G) live coverage test and every other closure seam; NOT reachable with `UNREPRODUCED`, `UNSET`, `blocked-no-device-with-recorded-blocker`, `not-reproducible-with-evidence` or `root-cause-unconfirmed` |
| T6 | any open status to `Reopened` | the state the contrary evidence supports (clause (F)) | the state the contrary evidence supports (clause (F)) | contrary evidence per §11.4.290(D); `Reopened-Details` per §11.4.34 |
| T7 | `In progress` to `Operator-blocked` | `blocked-no-device-with-recorded-blocker` is the usual value; the blocker record MUST resolve | any | §11.4.21: a last resort with WHAT / WHY / UNBLOCK CONDITION / WHO; a hardware blocker for the reproduction alone does NOT need the status, the fix may land provisionally (T3, T4) |
| T8 | to `Obsolete` with reason `not-reproducible` | `not-reproducible-with-evidence` | `closed-no-defect` | §11.4.292(F): the only closure a `not-reproducible-with-evidence` item has; any other §11.4.90 reason leaves the states as the evidence supports them, and no state is set to satisfy the reason |
| T9 | a non-defect item (clause (E)) | `UNSET`, permanently | `UNSET`, permanently | no gate applies; `UNSET` is correct and the validator accepts it |

A transition that fails its row is refused by the engine (exit non-zero, the status is not written) and, for an item already past it, is reported as `STATE-GATE` in every derived document and in the next changelog. **Existing items: no silent demotion, no free pass.** Items that were PROVISIONAL-DONE before this anchor and do not meet T4 keep their status (optimistic done, §11.4.290: nothing is demoted without contrary evidence); they carry the label `UNREPRODUCED` or the state value `UNSET`, are listed as reproduction debt in every roadmap and changelog, and the first step of their verification job is the live reproduction (§11.4.292(D)).

**(E) APPLICABILITY.** The two states describe a DEFECT. They apply to an item of Type `Bug`, and to a `Task` or `Feature` whose closure claims that a defect was removed (the §11.4.292(A) scope). They do not apply to a `Feature` that requests a capability, to a deployment, build, flash or documentation `Task`, to a verification-only `Task`, or to an investigation `Task` with no defect symptom: for those items both states stay `UNSET` forever (row T9), and a derived document prints `UNSET` and counts the item separately from the unaudited defect items wherever it can tell the types apart. An item is moved INTO the applicable set only by an edit of its Type or of its closure claim, in the same transaction as the first state write.

**(F) PROVISIONAL-DONE VERSUS VERIFIED-DONE, AND THE REOPEN RULE WHEN THE REPRODUCTION REGRESSES.** The matrix for a defect item ("fix may land" is row T3; "highest done level" is the highest the item may reach while the combination holds):

| `reproduction_state` | Fix may land | Highest done level | Label | Needs from `investigation_state` |
| --- | --- | --- | --- | --- |
| `UNSET` | no | none (`In progress` at most) | `UNREPRODUCED` | n/a |
| `UNREPRODUCED` | no | none | `UNREPRODUCED` | n/a |
| `reproduced-live` | yes | VERIFIED-DONE | `REPRODUCED` | `root-cause-found-with-evidence` |
| `reproduced-host-fixture`, surface `host-only` | yes | VERIFIED-DONE | `REPRODUCED` | `root-cause-found-with-evidence` |
| `reproduced-host-fixture`, surface `live-target` | yes | PROVISIONAL-DONE | `UNREPRODUCED` | `root-cause-found-with-evidence` |
| `blocked-no-device-with-recorded-blocker` | yes, only provisionally | PROVISIONAL-DONE | `UNREPRODUCED` | `root-cause-found-with-evidence` or `root-cause-unconfirmed` (written `UNCONFIRMED:`) |
| `not-reproducible-with-evidence` | no | none; closes only by T8 | `UNREPRODUCED` | `closed-no-defect` for the T8 closure; `in-progress` while the conditions are widened |

PROVISIONAL-DONE is never called verified, fixed or passing, never a row of Fixed, never in a verified count (§11.4.290). Every report prints "V verified + P provisional (O overdue)" and, beside the provisional count, how many of the P carry the label `UNREPRODUCED`. A `root-cause-unconfirmed` investigation state is a hypothesis; a report that quotes it writes `UNCONFIRMED:` in front of the cause. Three situations touch an item already past its reproduction, and only the first is contrary evidence.

1. **The symptom is observed again after the fix (the reproduction regresses).** A run of at least the layer's evidence class that reads the §11.4.292 symptom signature TRUE on an artifact whose fingerprint equals the fix's artifact fingerprint, on the same target identity, from an instrument proven by its control needle, is the §11.4.290(D) contrary evidence. The item is `Reopened` with `Reopened-Details` (reason `test-failed` or `captured-evidence-contradicts`; evidence = that run) and, in the same transaction, `reproduction_state` becomes `reproduced-live` (or `reproduced-host-fixture` when the observation was on a host fixture) with the new RED record appended and the earlier GREEN kept in the history, and `investigation_state` becomes `in-progress` (the earlier cause was not sufficient) or `root-cause-unconfirmed` (the capture contradicts the earlier cause itself; the old claim stays in the history, marked superseded). The reopened item meets T3 and T4 again before it can be provisional or verified again, and the reopens count increments, with the §11.4.189 extra-scrutiny priority that follows it (§11.4.290(D)). The reopen is recorded as `**Reproduction-Regress:** reproduction_state <old> -> <new> — signature TRUE on artifact <fingerprint> (fix artifact <fingerprint>) — target <identity> — red <path> sha256 <hash>` and `**Investigation-Regress:** investigation_state <old> -> <new> — earlier cause <one line> now <superseded | contradicted: evidence <path>>`.
2. **The state is demoted because its evidence is gone (clause (C)).** This is not contrary evidence (§11.4.290(D): absence of evidence, a wrong target, a BLIND instrument and a lower class are never contrary evidence). A PROVISIONAL-DONE item keeps its status and carries `UNREPRODUCED`; its job's first step re-captures the RED. A VERIFIED-DONE item keeps its closure value, but the combination (closure, `UNREPRODUCED`) is printed `INCONSISTENT — red evidence lost` in every derived document and a `Task` is filed to restore the capture from backup or to rebuild the pre-fix artifact and re-run the RED (§11.4.210); the status is changed only by a decision of the conductor.
3. **A `not-reproducible-with-evidence` item is reproduced later.** The state becomes `reproduced-live`; an item closed `Obsolete (not-reproducible)` is reopened (reason `cycle-re-discovered` or `manual-testing-detected`) with the new RED as its evidence; `investigation_state` leaves `closed-no-defect` for `in-progress`.

A VERIFIED-DONE closure carries `**Closure-Record:**` with three lines: the final reproduction (state, red path + sha256, green path + sha256, same command / same target / same signature each `yes`), the final investigation (`root-cause-found-with-evidence`, one-line cause, evidence path) and the live coverage test (path, determinism N of N identical verdicts, control needle path, registered guard path).

**(G) A STATE CHANGE IS NOT A STATUS CHANGE.** Writing `reproduced-live` does not move an item out of `Queued`; writing `root-cause-found-with-evidence` does not mark it done. The Status closed set is not extended (the rule §11.4.290 and §11.4.292 follow).

**(H) PROPAGATION TO DERIVED AND LINKED DOCUMENTS.** Every document that quotes the status of a workable item carries the two states of the PARENT item where it makes sense, READ from the database (the Markdown the engine renders is the same data). A derived document never decides, retypes or defaults a state; where the database cannot be read it prints `UNCONFIRMED` (§11.4.6), not `UNSET`.

| Document class | Carries the states | How |
| --- | --- | --- |
| a per-item table (roadmap row pages, per-row lists, changelog per-row tables, summaries) | yes | two plain columns at the END of the table (existing column positions do not move; the columns are never a sort key) |
| a document that lists items with a label per reference (labelled analysis documents) | yes, once per document | one derived table of the referenced defect items; the label group on each reference is not extended |
| a document that counts items (roadmap numbers-only cell, burndown, progress counters) | no | a count is a count of status; mixing a second vocabulary into a numbers-only cell breaks its contract and every parser of it; the per-row pages carry the per-state counts one level down |
| a generator input that is itself the source of a status token | no | the token is synchronised FROM the tracker; adding the states there creates a second source |
| a verification schedule (PROVISIONAL jobs) | in the job note only | the job's first step is the live RED when the state is not `reproduced-live` (T4); the schedule format is not extended with a column |
| a release changelog | yes, in the per-row testing tables of the NEXT release | one added column; a published changelog is a historical record and is never rewritten |
| an auto-generated log of agent dispatches or a request history | no | they record events, not item state |

The consuming project lists its concrete documents as DATA (§11.4.35). Enforcement for every generator follows one pattern: a generator reads the oracle (the database columns), an INDEPENDENT gate re-derives the expectation from the same oracle and shares no code with the generator, and each new behaviour has a paired mutant that the gate kills.

**(I) THE SYNC CONTRACT TO THE EXTERNAL-TRACKER MIRROR.** The database is the single source (§11.4.93); the external tracker (§11.4.148 D5) is a one-way mirror for these fields. (1) Direction: database to tracker only; an edit of the fields on the tracker side is overwritten by the next push and reported as drift, it never flows back. (2) Representation: two description header lines under the status header, `**Reproduction-State:** <value> (<REPRODUCED|UNREPRODUCED>)` and `**Investigation-State:** <value>`, the label printed only when clause (B) lets the pusher derive it; two tracker tags `repro:<value>` and `investigation:<value>` for filtering, the pusher removing the old tag of the same prefix before it adds the new one; custom fields of the same names ONLY if the tracker list defines them, the pusher never creating a field (the §11.4.112 API-cannot-create constraint of §11.4.148 D5). (3) Details travel inside the item description the pusher already sends; there is no second channel. (4) Matching and idempotence follow §11.4.148 D5 (match by the stable key, present means UPDATE, absent means CREATE); the §11.4.86 fingerprint is extended with the two state values per item, so a state change alone triggers a push and an unchanged state does not. (5) Proof: every push captures the sink-side `created=N updated=M failed=0` line (§11.4.69) and, for these fields, reads back the description header and the tags of a sample of at least three items that differ in state and compares them with the database; offline the mirror is `UNCONFIRMED`, never `PASS`. (6) Failure: an unreachable tracker or a failed push leaves the database and every derived document correct; the mirror is reported stale with the failed item ids; a mirror value that disagrees with the database is a defect of the mirror, not of the database. (7) Round trip: `md-to-db` reads the two `**…-State:**` metadata lines of the rendered blocks back into the columns and rejects a value outside the vocabulary.

**(J) WHAT THIS ANCHOR DOES NOT CHANGE.** §11.4.6, §11.4.15, §11.4.21, §11.4.33, §11.4.34, §11.4.90, §11.4.102, §11.4.115, §11.4.146, §11.4.199, §11.4.289, §11.4.290 and §11.4.292 keep their full text. This anchor adds two tracker fields, the transition gates that use them, the regression rule and the propagation and mirror contracts. It does not prove that any item carries a correct record: a reproduction proves that the symptom existed under the recorded conditions, and it does not prove the root cause, which the investigation state records separately.

**Honest boundary (§11.4.6).** The gate shipped with this anchor proves the RULE is present exactly once, complete, mirrored in the four context carriers, indexed and generated into the group, rule file and catalog, and that the shipped item template (`scripts/reporting/report_item.sh`) and the two workable-item skills carry the `Investigation:` field and the transition table. It does NOT prove that any item carries a correct state, that a transition was gated, that a derived document quotes the parent item, or that the mirror agrees with the database: those item-level seams are the recommended gates `CM-STATE-FIELDS-LIFECYCLE`, `CM-STATE-PROPAGATION` and `CM-STATE-TRACKER-MIRROR`, registered as deferrals `OWED-GATE-177`, `OWED-GATE-178` and `OWED-GATE-179` and NOT claimed implemented (§11.4.227(A)). The workable-items engine in this repository does not yet implement the two columns, the validator rules of clause (D) or the mirror of clause (I): that is consuming-project and engine work.

Composes with §1.1 / §11.4.6 / §11.4.15 / §11.4.17 / §11.4.21 / §11.4.33 / §11.4.34 / §11.4.35 / §11.4.69 / §11.4.86 / §11.4.90 / §11.4.93 / §11.4.102 / §11.4.106 / §11.4.112 / §11.4.115 / §11.4.148 / §11.4.149 / §11.4.189 / §11.4.210 / §11.4.227 / §11.4.289 / §11.4.290 / §11.4.292.

Classification: universal (§11.4.17) — no project literal; the consuming project supplies its derived-document list, its evidence-store paths, its tracker list and its state-bridge file (until the columns exist) as DATA (§11.4.35). Propagation gate `CM-COVENANT-114-294-PROPAGATION` (literal `11.4.294`, generated wrapper plus paired mutation test) + gate `CM-STATE-FIELDS-ANCHOR-WIRED` + paired §1.1 mutation test. Gate code shipped: `scripts/gates/cm_state_fields_anchor_wired.sh` + `scripts/gates/cm_state_fields_anchor_wired_mutation_test.sh` (§11.4.6 / §11.4.227). Recommended gates, registered as deferrals in `scripts/gates/gate_ledger_deferrals.tsv` and NOT claimed implemented: `CM-STATE-FIELDS-LIFECYCLE` (`OWED-GATE-177`; FAIL: a transition that violates a row of clause (D), a body line whose first token maps to another column value, a value outside a vocabulary, a state above `UNSET` with no resolving evidence path, or a closure value on an item whose states do not meet T5; golden-FALSE: a non-defect item with both states `UNSET`), `CM-STATE-PROPAGATION` (`OWED-GATE-178`; FAIL: a derived document of clause (H) that differs from what its generator renders from the database, or whose independent oracle disagrees; golden-FALSE: a numbers-only count cell with no state column) and `CM-STATE-TRACKER-MIRROR` (`OWED-GATE-179`; FAIL: a pushed task whose description header or tags disagree with the database for a sampled item; golden-FALSE: an offline run reported `UNCONFIRMED`). Paired §1.1 mutations: set `reproduction_state` to `UNREPRODUCED` on a closed item; set `investigation_state` to `root-cause-unconfirmed` on a closed item; change a body token without the column; point the evidence path of a state at a missing file; alter one state cell of a derived document; alter a summary count; change a state in the database without pushing — each MUST make the respective gate FAIL.

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.294.

**Non-compliance is a release blocker. No escape hatch — no `--fix-without-state`, `--skip-investigation-state`, `--unreproduced-counts-as-verified`, `--state-without-evidence`, `--hand-edit-state-in-derived-doc`, `--tracker-edit-flows-back` flag exists.**

**Refinement note (2026-11-05).** An item imported from a platform ticket (§11.4.296) carries the two states like any other item; the platform's `closed` state and a team member's comment are data, never evidence for either state, and the write-back words `resolved` and `done` of §11.4.296(E) are written only at the matching rung of the consumer's ladder with its evidence.

### §11.4.296 — GitHub Issues are a source of workable items: the issues assigned to a declared account are imported on a declared interval, one tracker item per issue, re-checked by content hash, answered by a guarded status write-back and proven by a fail-closed gate; the direction is GitHub to tracker only (User mandate, 2026-11-05)

**Forensic anchor — operator order (2026-11-05, BACKGROUND, CRITICAL), as relayed by the conductor in the operator's words of intent (the operator's own message is not quoted here, except for the scope ruling below):** the issues of the project's GitHub repository that are assigned to the operator's account are a source of workable items. They are pulled periodically and regularly; each one is imported into the workable-items system (the SQLite database, a workable-items document per item that points to its parent ticket, and the external-tracker boards); edits and extensions made by the team are re-checked; the item's progress, testing, resolution and done status is reflected back onto the ticket; there are no duplicates (existing duplicates are grouped); the roadmap, the burn-down charts and the progress documents stay in sync; every project that inherits the constitution acts on a new ticket as soon as it appears; all of it is documented, tested and verified deterministically against machine evidence. **Scope ruling of the same evening (2026-11-05 22:24, relayed by the conductor, quoted):** "We will be importing and maintaining already opened issues (workable items) from GitHub Issues but we will NOT import our other workable items there".

**The gap this anchor closes (stated so it is not restated elsewhere, §11.4.227).** §11.4.148 binds the database, the rendered documents and the external tracker into one integrity contract and §11.4.93 makes the SQLite database the single source of truth, but neither names an external SOURCE of items: a ticket that a team member opens on the hosting platform's issue tracker is invisible to the workable-items system until someone retypes it, and no rule says how often the platform is looked at, how a duplicate is prevented, how a team edit made after the import is noticed, how the ticket learns what became of its item, or what proves any of that. §11.4.202 files owed work as items, §11.4.294(I) mirrors items to an external tracker one way (database to tracker) and §11.4.292 binds a reproduction to every defect; none of them imports a ticket. This anchor adds the source, the key, the hash, the write-back, the response time and the gate. It does not move the single source of truth: the ticket is a source and a mirror target, never a second source of truth.

**(A) SOURCE DECLARATION AND DIRECTION.** The consuming project declares, as DATA (§11.4.35), in one tracked configuration file: the repository (`<owner>/<repo>`), the assignee account or accounts whose issues are imported, the sync interval in hours, the grace in minutes, the write-back mode (`dry-run` or `apply`, default `dry-run`) and the state of the external-tracker leg. Only an issue that ALREADY EXISTS on the platform and is assigned to a declared account is imported. The direction is platform to tracker, one way in; the operator's scope ruling is quoted above, and it means: (1) the sync tooling never creates, transfers or exports an issue (no `gh issue create`, no API call that creates an issue, no bulk export of tracker items); (2) a tracker item that did not come from an imported issue never receives a comment, a label or a state change on the platform; (3) the write-back of clause (E) touches only a tracker item whose description carries the marker line `GitHub-Issue: <owner>/<repo>#<number>` of clause (C), and only the issue that marker names; (4) a configuration that declares an unmarked-item write-back, an issue creation or an export is invalid and the gate of clause (J) fails on it.

**(B) PERIODIC SYNC AND THE RUN RECORD.** The sync runs at least once per declared interval, and the interval is at most 24 hours (the cap belongs to the rule; a project that wants a shorter interval declares it). A run has five steps in this order: `pull` (read-only; the assigned issues with title, body, state, labels, assignees, milestone and comments are saved as a snapshot whose sha256 is recorded), `plan` (the snapshot is compared with the tracker, nothing is written), `apply` (items are filed or updated in one transaction after a backup of the database, §9.2), `writeback` (clause (E); a plan only in `dry-run` mode) and `check` (the gate of clause (J) runs on the snapshot and the database). Every run writes ONE run record, also when it fails, is offline or changes nothing: run id, start and end in UTC, mode, outcome, number of issues seen, items created, items updated, duplicates found, first-response comments posted or planned, write-back mode, the state of the derived documents, the state of the external-tracker leg, the snapshot sha256 and the database sha256 before and after. A run that cannot reach the platform records the outcome `INCONCLUSIVE`, writes nothing to the tracker and is never a PASS.

**(C) ONE ITEM PER ISSUE, NO DUPLICATES.** The key of an issue is `<owner>/<repo>#<number>`, compared case-insensitively on owner and repository. The workable item imported from an issue carries, as a line of the leading header block of its description (a marker quoted later in the text is text, not a key), the marker `GitHub-Issue: <owner>/<repo>#<number>`, exactly once, together with a link to the parent ticket (`Source-Issue: <url>`). Exactly one tracker item (one identifier, §11.4.54) carries the marker of a given key; two items with one key are a duplicate and a failure. The key, never the title, decides identity: a renamed issue stays one item, and a re-import of an unchanged snapshot changes nothing (idempotent). Items that existed before the import and duplicate an issue (the same ticket filed by hand) are neither deleted nor silently merged: they are GROUPED with the canonical item through the workable-items system's own group mechanism (the logic-group column), the canonical item being the one that carries the marker.

**(D) RE-CHECK BY CONTENT HASH.** On every run the content hash of each imported issue is recomputed: the sha256 of a canonical serialisation (sorted keys, no insignificant whitespace, UTF-8) of the fields a team member can edit, which are the title, the body, the state, the labels, the assignees and the comments, leaving out what the sync itself writes (its own status labels and its own comments), directly or as the hash of the per-field hashes. The hash of the last import is stored in the leading header block of the item (the line `GitHub-Content-Sha256:`). A different hash means the team edited or extended the ticket: the item's mirror of the ticket (title, the description block, labels) is updated in the same run, one history event records the old and the new hash, and nothing the tracker side owns is overwritten (the status, the reproduction and investigation states of §11.4.294, the evidence). A closure of the issue on the platform side NEVER closes the item: it flags the item for review, because a closure needs evidence (§11.4.2). An issue that is no longer assigned to a declared account, or is deleted, keeps its item and the item is flagged; an item is never deleted by the sync.

**(E) STATUS WRITE-BACK.** The ticket learns what became of its item through ONE closed vocabulary that the consumer declares as data and that covers exactly these seven classes: `acknowledged` (imported, first response), `in-progress`, `in-testing`, `resolved`, `done`, `blocked`, `reopened`; the consumer may spell each class as its own ladder rung or label, one to one, and records the table. A status of the consumer that maps to no class is reported `unmapped` and nothing is written for it. The effect on the platform is one comment per transition whose first line is an invisible machine-readable marker naming the item identifier and the class, one status label (the previous status label is removed), a closed issue only for the class `done` (and, when the consumer's table says so, closed as not planned for an item withdrawn as obsolete, never as completed) and a reopened issue only for `reopened`. The write-back is GUARDED: (1) the default mode is `dry-run`, the plan is printed and recorded and nothing is written; `apply` needs the operator's explicit enable record (a decision id or a path) in the configuration and a confirmation flag on the command line; (2) marked items only, as clause (A)(3) says; (3) idempotent: a transition whose marker comment already exists is not posted again; (4) pre-write re-read: when the issue changed since the last pull the write is refused and the run pulls again first; (5) a declared cap on the number of writes per run; (6) a failed write is recorded as `write-failed` and is never counted as written; (7) `resolved` and `done` are written only when the item reached the matching rung of the consuming project's done ladder with its evidence (§11.4.290, §11.4.294 and the project's own ladder), and the comment names that evidence by path; (8) no comment carries a credential, a local path or a claim without evidence (§11.4.10, §11.4.2).

**(F) EXTERNAL-TRACKER LEG.** After an import the items go to the external tracker through the full sync that §11.4.148 already requires (statuses, types, assignee, sub-tasks, and the two state fields of §11.4.294(I), one way, database to tracker). When the leg cannot run (no credentials, no network, a board that does not exist, a deferral the operator ordered) the run record states `blocked` with the reason as one of the closed codes `no-credentials`, `no-network`, `no-board`, `operator-deferred`, and the verdict of that leg is `UNCONFIRMED`: never `synced`, never a PASS. A blocked leg is tracked as an item (§11.4.21, §11.4.202) and its block ends by the evidence of a real sync, not by a flag.

**(G) DERIVED DOCUMENTS STAY IN SYNC.** In the same run that created or updated an item, the consumer regenerates its derived documents (the roadmap with its counts, the burn-down charts and the progress documents, §11.4.294(H)) and runs their freshness checks; the run record states `fresh` or `stale` with the reason. A run that changed an item and left a derived document stale is a failure.

**(H) RESPONSE TIME.** A new ticket is acted on as soon as it appears, in checkable terms: (1) detection within one interval: consecutive run starts are at most the interval plus the grace apart (a run record exists even for a failed or offline run, so a gap is a missing record and a failure); (2) filing in the same run: every issue the run saw has its item when the run ends, no issue is left `unfiled`; (3) first response in the same run: for every item the run created, a first-response comment with the word `acknowledged` is posted (mode `apply`) or planned and recorded (mode `dry-run`) in that run. The rule is measured from the run records, never from intent.

**(I) THE DONE LADDER IS NOT BYPASSED.** An item imported from an issue starts at the lowest status of the consumer's set and climbs the consumer's own ladder (the PROVISIONAL-DONE and VERIFIED-DONE levels of §11.4.290, or the consumer's own replacement of them, the states of §11.4.294, the evidence). The platform's `closed` state, a team member's comment and a label on the ticket are data, never evidence of done. A ticket is closed by the write-back only after the item reached the consumer's top rung.

**(J) THE EVIDENCE GATE.** The consumer ships a fail-closed gate that proves the loop from machine evidence and never from prose. It reads the configuration, the snapshot, a read-only copy of the database and the run records and checks that the rules are wired (this anchor present in the constitution pin the project uses, the project's rule document present, the sync tool present with its sub-commands, the interval within the cap, the write-back default `dry-run`), that every issue of the snapshot assigned to a declared account has exactly one item, that no marker is duplicated or points at another repository, that the content hash stored in each item equals the hash recomputed from the snapshot, that consecutive runs are within the interval plus the grace, that the first-response comment and the state of the derived documents are recorded, that no external-tracker leg is reported `synced` while the configuration says it is blocked, that the sync tooling contains no issue-creating command and no write-back path for an unmarked item, and that no recorded write-back action touched an unmarked item. The verdicts are `PASS` only with evidence supplied and every check green, `FAIL`, `BLIND` (exit 2: the control needle of the instrument failed) and `INCONCLUSIVE` (exit 3: offline, or no snapshot or no database supplied); a result is never a PASS without evidence and a PASS names its scope (`wiring` or `full`). A control needle runs before any verdict and a paired §1.1 mutation test proves that each check fails when its condition is broken.

**(K) WHAT THIS ANCHOR DOES NOT CHANGE.** §11.4.148 (the external tracker is synchronised, the database is the single source of truth), §11.4.93, §11.4.15, §11.4.21, §11.4.33 and §11.4.90 (the status closed sets), §11.4.290 and §11.4.294 (the levels and the states), §11.4.2 and §11.4.6 (evidence, no guessing) keep their full text. This anchor adds the source, the key, the hash, the write-back words, the response time and the gate; the status sets and the verdict sets are not extended.

**Honest boundary (§11.4.6).** The gate shipped with this anchor proves the RULE is present exactly once, complete, mirrored in the four context carriers, indexed and generated into the group, rule file and catalog, and wired into the seams that carry rules. It does NOT prove that any sync runs, that a snapshot is complete, that a write-back reached the platform, or that the external-tracker credentials exist: that item-level seam is the recommended gate `CM-GITHUB-ISSUES-SYNC-EVIDENCE`, registered as deferral `OWED-GATE-181` and NOT claimed implemented here (the constitution ships no sync engine, no platform client and no run-record store; the consuming project implements it).

**Carve-out note (2026-11-24, §11.4.300).** The operator order of 2026-11-24 that §11.4.300 records is later than the scope ruling quoted above and carves out of it, and only for it, the mirror issues created by the §11.4.300 engine and recognised by their hidden footer `<!-- workable-item: ID | sha256: HASH -->` together with the engine label `wi-sync`: clauses (1), (2) and (4) of clause (A), and the issue-creation check of clause (J), do not apply to such an issue. They apply unchanged to every other issue and to every other tool, the import path (clauses (A)(3), (B) to (K)) is untouched, and the import path MUST skip an issue carrying that footer and label. See §11.4.300(H).

Composes with §1.1 / §11.4.2 / §11.4.6 / §11.4.10 / §11.4.15 / §11.4.17 / §11.4.21 / §11.4.33 / §11.4.35 / §11.4.54 / §11.4.90 / §11.4.93 / §11.4.106 / §11.4.148 / §11.4.201 / §11.4.202 / §11.4.227 / §11.4.273 / §11.4.290 / §11.4.292 / §11.4.294.

Classification: universal (§11.4.17) — no project literal; the consuming project supplies its repository, assignee accounts, interval, grace, write-back mode, status-to-word table, write cap, derived-document list and external-tracker entry point as DATA (§11.4.35). Propagation gate `CM-COVENANT-114-296-PROPAGATION` (literal `11.4.296`, generated wrapper plus paired mutation test) + gate `CM-GITHUB-ISSUES-SOURCE-ANCHOR-WIRED` + paired §1.1 mutation test. Gate code shipped: `scripts/gates/cm_github_issues_source_anchor_wired.sh` + `scripts/gates/cm_github_issues_source_anchor_wired_mutation_test.sh` (§11.4.6 / §11.4.201 / §11.4.273).

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.296.

**Non-compliance is a release blocker. No escape hatch — no `--create-issue-on-platform`, `--export-items-to-platform`, `--writeback-unmarked-item`, `--writeback-default-apply`, `--import-unassigned-issues`, `--dedupe-by-delete`, `--skip-hash-recheck`, `--external-leg-fake-synced`, `--offline-run-is-pass`, `--close-issue-before-done` flag exists.**

### §11.4.302 — Every spotted issue is fixed, never left behind: any issue, bug, defect, gap or broken test that any agent, human, gate, review or audit spots, inside or outside the current task, becomes its own tracked item and is driven to a FIXED state; tracking, a mitigation, a note or a report is never the end state; and every change reaches `main` through a pull request in the project root and in every own-org submodule, checked deterministically per repository (User mandate, 2026-12-01)

**Forensic anchor — verbatim operator order (2026-12-01, relayed by the conductor of a consuming project, ledger reference R20-669):** "Do FIX any issues we spot! No issues or bugs can be left behind or ignored! Add this very point into our root Constitution (Submodule) if there is no any! Make sure after any changes we do bring such changes to main via PRs! For main repo and for all of our Submodules (fully deterministically)."

**The gap this anchor closes (stated so it is not restated elsewhere, §11.4.227).** §11.4.197 and §11.4.202 turn a report into a tracked item; §11.4.102 starts the root-cause investigation the moment a problem is spotted; §11.4.292 makes the reproduction come first; §11.4.261(D) lets a finding end as "closed OR tracked-with-honest-mitigation"; §11.4.67 quotes an earlier operator line ("any issue we spot must be fixed") but its rule is scoped to shell-script parseability. No anchor said that a spotted issue MUST end FIXED, that "out of scope" or "pre-existing" is not an end state, or that the changes waiting outside `main` of every own repository are listed and accounted for by a deterministic check. §11.4.288, §11.4.297 and §11.4.299 say how a change lands and is pushed; they do not find the change that never got a pull request.

**(A) SCOPE.** "Spotted" means observed during any work by anyone or anything: an agent (author, reviewer, lander, auditor), a human, a gate, a test, a build, a review, an audit sweep (§11.4.261(B)), a runtime log. It covers the project root and every own-org submodule at any depth, the constitution included, and it covers issues outside the task being worked on. An issue in a third-party component is in scope as far as the project can act: the project's own workaround, pin, patch or upstream report (§11.4.28).

**(B) RECORD AT ONCE.** Every spotted issue becomes, in the same session, its own workable item (§11.4.197, §11.4.202, §11.4.148 description, §11.4.214 recurrence links to the existing item instead of a new id) carrying the spotting evidence (path, sha256, time, command). A hand-back, review, audit or session report ends with a findings list in which every spotted issue names its item id; a finding without an item id is a defect of that report. Prose acknowledgement without an item is the loss §11.4.197 forbids.

**(C) DRIVE TO FIXED.** Every such item is driven, by the spotter or through the standing work queue (§11.4.87, §11.4.103, §11.4.126), through reproduction (§11.4.292), root cause (§11.4.102), the fix, the §11.4.108 four-layer verification and a §11.4.135 permanent regression guard. The ONLY terminal states other than fixed and verified are: (1) a §11.4.112 structural-impossibility won't-fix with its evidence; (2) not reproducible with a positive control (§11.4.292); (3) a duplicate or recurrence linked to its parent item (§11.4.214); (4) obsolete, with the change that removed the defective surface named; (5) a recorded operator decision (§11.4.66) that rules the fix out, quoted on the item. "Out of scope", "pre-existing", "not my task", "known issue", "flaky", "cosmetic", "low priority", "will do later", "tracked" and "mitigated" are NOT terminal states. Under this anchor §11.4.261(D) TRACKED is an intermediate state: the finding stays open and counted until it reaches one of the terminal states above.

**(D) WHAT STAYS OPEN IS NOT LEFT BEHIND, AND NOTHING IS BYPASSED.** The fix still obeys every other rule: §11.4.293 scope discipline (the fix rides its OWN item, task branch and pull request, never an unrelated commit); a hardware surface without its hardware is recorded `blocked-no-device-with-recorded-blocker` and stays open on the queue (§11.4.292); a path owned by a human is reported to its owner and never changed, disabled or bypassed by an agent, and the item stays open and assigned (§11.4.66); a test is never changed so that it passes (§1.1). Such an item is open with a named blocker and owner, which is honest; an item closed, dropped or left unrecorded to make the list shorter is the violation.

**(E) EVERY CHANGE REACHES `main` THROUGH A PULL REQUEST, DETERMINISTICALLY, IN EVERY OWN REPOSITORY.** Every change, a fix or any other, lands on `main` of its own repository through a pull request (§11.4.297 where the project declares pull-request delivery; §11.4.288 otherwise lands it on `main`), is pushed to every upstream and read back (§11.4.299), submodule first and parent pointer after it (§11.4.299(C)), unless a recorded hold (§11.4.66) stops a step: a hold is reported with the step, never bypassed. "Deterministically" means a read-only instrument, not memory: for the root and for every own-org submodule, every branch of the hosting remote whose tip is not contained in `main` MUST have an OPEN pull request or a recorded exemption (a preserved reference, a branch closed with a reason, as DATA with a non-empty reason). A branch with changes outside `main`, no open pull request and no exemption is a §11.4.302 finding and is recorded under clause (B). The constitution ships `scripts/sync/verify_unmerged_have_prs.sh` (read-only; reads the live heads with `git ls-remote`, the open pull requests from a list or from `gh`, and the exemption TSV; per branch MERGED / OPEN-PR / EXEMPT / NO-PR / UNKNOWN; exit 0 every branch accounted for, 1 any NO-PR, 2 cannot determine, never a pass; precedence 1 over 2 over 0) with the paired mutation test `scripts/gates/cm_unmerged_have_prs_mutation_test.sh`. The item-level gate `CM-EVERY-SPOTTED-ISSUE-FIXED` is owed (`OWED-GATE-189`): the hand-back formats, the tracker and the fleet list are consuming-project DATA.

**(F) WHAT THIS ANCHOR DOES NOT CHANGE.** §11.4.102, §11.4.197, §11.4.202, §11.4.261, §11.4.288, §11.4.292, §11.4.293, §11.4.297 and §11.4.299 keep their full text; this anchor adds the fixed-is-the-end-state rule of clause (C), the record-at-once and findings-list rule of clause (B), the honest-open rule of clause (D) and the per-repository no-change-without-a-pull-request check of clause (E). Force-push stays forbidden (§11.4.113).

**Honest boundary (§11.4.6).** The instrument proves what the remote and the pull-request list answered at that moment, for the branches of one remote; changes that exist only in a local clone or in a stash are outside what it can see and are covered by clause (B) (the spotter records them). Fixing every spotted issue does not make the project flawless: an issue nobody spotted is out of reach of this anchor and stays the business of §11.4.118 discovery pressure and §11.4.261 audits.

Composes §1.1 / §11.4.6 / §11.4.17 / §11.4.28 / §11.4.66 / §11.4.87 / §11.4.102 / §11.4.103 / §11.4.108 / §11.4.112 / §11.4.113 / §11.4.118 / §11.4.126 / §11.4.135 / §11.4.148 / §11.4.197 / §11.4.202 / §11.4.214 / §11.4.227 / §11.4.261 / §11.4.288 / §11.4.292 / §11.4.293 / §11.4.297 / §11.4.299.

Classification: universal (§11.4.17) — no repository, account, host or project literal; the consuming project supplies its tracker, its fleet of own repositories, its pull-request lists and its exemption data as DATA.

**Amendment note (2026-12-07, §11.4.305 upstream contributions).** Operator mandate of 2026-12-07, quoted verbatim in §11.4.305. This note amends §11.4.302 at three points and nowhere else. (1) Clause (C): an issue root-caused to a third-party component's own code is driven to FIXED through §11.4.305 (fork, fix, contribute, return); the item reaches its fixed state by the §11.4.305(D) return or by a recorded §11.4.305(E) decision, and an open upstream contribution is an honest open item with a named blocker (clause (D)), never a terminal state. (2) Clause (E): the pull request that carries the fix to the upstream lives on the UPSTREAM repository, not on the fork. The fork sits in the declared fork namespace, which is not on the own-org list, so it is not one of the repositories clause (E) runs `verify_unmerged_have_prs.sh` on; when the instrument is run on a fork anyway, each contribution branch is listed in its `--exempt` file as `<branch>` TAB `§11.4.305 upstream contribution <URL>` (the instrument's existing EXEMPT mechanism; a row with an empty reason is refused). The fix commits reach the fork's own `main` as §11.4.305(H) states: through a pull request in the fork where the consumer's declared delivery mode is `pr` (§11.4.297), directly otherwise (§11.4.288(B)(1)); clause (E) itself does not bind the fork. (3) The read-back that the upstream contribution exists and is in a state of the §11.4.305(F) vocabulary is deferral OWED-GATE-212 (`CM-UPSTREAM-CONTRIBUTION-READBACK`), NOT claimed implemented (§11.4.6, §11.4.227(A)). Nothing else in §11.4.302 changes.

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.302.

**Non-compliance is a release blocker. No escape hatch — no `--out-of-scope-means-done`, `--tracked-is-closed`, `--pre-existing-is-fine`, `--note-instead-of-item`, `--skip-findings-list`, `--change-without-pr`, `--forgotten-branch-OK`, `--close-to-shorten-list` flag exists.**

### §11.4.303 — Sensitive data lives only in a PRIVATE nested git submodule: every key, token, credential, certificate, personal record and sensitive configuration a project keeps under version control is committed ONLY to a private own-org repository nested as a submodule at a declared path; public repositories hold its gitlink and its declaration, never the data; privacy is read back from the hosting platform before and after every push, never assumed; an absent private submodule makes every dependent build, signing and deployment refuse, never fall back; keys are encrypted at rest with a passphrase only the operator holds; a secret that reached a remote not read back as private is rotated, never purged by rewriting that remote's history (User mandate, 2026-11-30)

**Forensic anchor — verbatim operator mandate (2026-11-30):** "make sure that sensitive data goes into PRIVATE nested Git Submodule! This RULE MUST be applied / followed everywhere and part of our root Constitution (Submodule)". The operator decided (2026-11-30, relayed by the conductor of a consuming project, not verbatim) that this is a NEW anchor and not an extension of §11.4.10.

**Numbering note (§11.4.54, §11.4.227).** The relayed decision named this anchor §11.4.299. On the canonical `main` read on 2026-11-30 (tip `2c0b3ad1`), §11.4.299 (merged is not delivered until pushed, 2026-11-24) and §11.4.300 (workable-items issue mirror, 2026-11-24) were already taken, so the rule was numbered §11.4.301. By the time it could land, `main` had itself used §11.4.301 (2026-12-05, cost-tier default-deny) and §11.4.302 (2026-12-01, every spotted issue is fixed); an anchor number is never reused, so the rule lands at the next free number §11.4.303. The renumbering is operator-confirmed 2026-11-30 (§11.4.66); the earlier §11.4.301 numbering is recorded here and never reused.

**Precedence over earlier mandates (amends an earlier operator mandate; operator-confirmed 2026-11-30 (§11.4.66)).** §11.4.10 rules (1) and (2) ("Credentials NEVER live in any file that git tracks") and §11.4.30 class (4) (the verbatim operator mandate of 2026-05-15 that sensitive-data files are never versioned, applied recursively to every owned submodule) forbid committing sensitive data to any repository. This anchor requires committing it to one repository: the private submodule. The two cannot both hold for that repository. The basis for the precedence below is the operator mandate of 2026-11-30 quoted above, which is later and names the private nested submodule as the place for sensitive data. Rule: inside the private submodule, and only there, §11.4.10 rules (1) and (2) and §11.4.30 class (4) do not apply to the sensitive data this anchor places there (encrypted per clause (D)); in every other repository, the private submodule's parent included, they apply unchanged. Dated amendment notes carrying this precedence are placed in §11.4.10, §11.4.10.A(4) and §11.4.30. This amends a verbatim earlier operator mandate; the precedence is operator-confirmed 2026-11-30 (§11.4.66), limited to the declared private submodule.

**The gap this anchor closes (stated so it is not restated elsewhere, §11.4.227).** §11.4.10 keeps credentials out of every tracked file and loads them at run time from operator-populated, gitignored files; §11.4.10.A audits for prior leaks before a value is stored; §11.4.287 and §11.4.288 govern deletion and where work lives; §11.4.299(E) keeps a private repository's pushes inside its visibility; §11.4.300 makes a tracker's visibility follow its owning repository. None of them says where sensitive data that a project DOES need to keep, version and share (signing keys, release certificates, production configuration, service credentials, personal data used by the product) is kept. Left unsaid, that data ends up in a gitignored file on one host (lost with the host, invisible to every other clone, never reviewed) or in a tracked file of a public repository (published). This anchor names the one place: a private, own-org, nested git submodule.

**Terms (named once).** SENSITIVE DATA is, at minimum: private keys of any kind (signing, TLS, SSH, encryption), signing keystores and their aliases' material, access tokens, API keys, passwords and other credentials, certificates with their private parts, personal data of real people, production secrets and every configuration value whose disclosure grants access or exposes a person; the consumer may add classes as DATA (§11.4.35), never remove these. NOT sensitive data under this anchor: contributor identity metadata that git and the hosting platform record by design (commit author and committer names and addresses, account names in a delivery or review configuration such as §11.4.297's reviewer list), and data a person published about themselves; a person's request to keep such metadata private is an operator question (§11.4.66), not a silent exception. A NON-EXPORTABLE KEY is a key held in a hardware security module, a hardware token or a platform-managed signing service that cannot be exported; it is never committed anywhere, and the private submodule holds only a REFERENCE to it (key identifier, slot, provider resource name), never the key. A PUBLIC REPOSITORY is any repository, submodule or mirror whose hosting-platform visibility is not read back as private (public, internal, unknown and unreadable all count as public here). The PRIVATE SUBMODULE is an own-org repository (§11.4.288 Terms) whose every declared upstream (§11.4.299(A)) reads back as private, nested as a git submodule of the consuming repository at a path the consumer declares (for example `private/`). The path must not be matched by any `.gitignore` pattern of the parent: measured 2026-11-30 with git 2.53.0, `git submodule add` refuses a path a `.gitignore` pattern matches ("The following paths are ignored by one of your .gitignore files"), and the §11.4.30 class (4) pattern `secrets/` matches the path `secrets`; forcing the add past that refusal is not allowed. The DECLARATION is the consumer's tracked file (DATA, §11.4.35) naming the private submodule's path, its repository URL (with no credential in it), the sensitive-data classes it holds and the build, signing and deployment steps that need it; it names classes and steps, never a value. Item names (variable and file names) may be listed in the declaration or, where a name itself tells an attacker where to look, only in a list kept inside the private submodule.

**(A) ONE PLACE FOR SENSITIVE DATA.** Sensitive data a project keeps under version control is committed ONLY inside the private submodule. It is never committed to the consuming repository, to any public submodule, to the constitution or to a hub engine, and never put in a public tracker, a public issue, a pull request on a public repository, a log, an evidence file or a document of a public repository. Pull requests, issues and documents of the private submodule itself, on platforms whose visibility reads back `PRIVATE` (clause (B), §11.4.300), may carry its data. The private submodule never nests a public repository that carries its data, and never holds a copy of the public code. WHAT THE PUBLIC REPOSITORY STILL SHOWS: it never holds the data, but it does hold and publish the private submodule's `.gitmodules` entry (path, URL, and so the organisation and repository name), its gitlink (commit identifiers, and from the parent's history the cadence of changes), its `helix-deps.yaml` entry (§11.4.31) and the declaration (classes, steps and, unless kept in the private submodule, item names). That metadata is public by design; a consumer for whom it is itself sensitive keeps the item names inside the private submodule and records any remaining exposure as an operator decision (§11.4.66). INTERPRETATION (the author's reading, UNCONFIRMED by the operator): an operator's local, never-committed runtime file allowed by §11.4.10(3) (a gitignored `.env` on one host) stays allowed as a local working copy of values whose versioned home is the private submodule; it is never the only copy of data the project needs, and it is never committed anywhere.

**(B) PRIVACY IS READ BACK, NEVER ASSUMED.** The visibility of EVERY declared upstream of the private submodule (§11.4.299(A)) is read back from its hosting platform through that platform's own interface (for example a repository-metadata query) and recorded with the platform, the repository, the answer and the time: (1) before the private submodule is first added; (2) immediately before every push to an upstream, for that upstream; (3) immediately after every push, for that upstream. The closed verdict per upstream is `PRIVATE`, `NOT-PRIVATE` (public, internal or any other visibility) or `UNKNOWN` (no answer, no permission to read, unsupported platform). Only `PRIVATE` passes. On `NOT-PRIVATE` or `UNKNOWN` before a push, no push is made to that upstream (§11.4.299(D): reported BLOCKED, never bypassed). The reading after the push closes the race in which visibility changes between the reading and the push: if it is not `PRIVATE`, every value in the pushed commits is treated as published and clause (H) applies at once. A repository name, an organisation setting, a URL shape or an earlier reading is never a visibility read-back. A LOCAL step (build, test, signing on the host) does not change what a remote shows, so it does not need a fresh visibility reading: it uses the initialised private submodule as it is, and reports the age and verdict of the last recorded reading (report only, never a refusal on visibility alone). An offline or air-gapped host therefore builds and signs from an initialised private submodule; it does not push to the private submodule until a fresh reading of every upstream is `PRIVATE`. The visibility of the private submodule's upstreams decides only whether a push to them is allowed; it is never a condition of a build, a test, a signing or a release step, which clause (C) governs.

**(C) FAIL CLOSED WHEN THE PRIVATE SUBMODULE IS ABSENT.** A build, signing, packaging, deployment or release step that needs sensitive data reads it only from the initialised private submodule (or from a value derived from it at run time). When the private submodule is absent, uninitialised, at a gitlink the clone cannot fetch, unreadable, or when a key in it cannot be decrypted, the step refuses with a non-zero exit and a reason that names the missing item by NAME, never by value (§11.4.252). It never falls back to a plaintext copy, to a value in the public tree, to an environment default, to a debug or test key presented as a release key, or to a stub, mock or generated stand-in (§11.4.289). A test that needs the data and cannot get it records an honest SKIP (§11.4.3, §11.4.289(E)) naming the variable or file only, never a PASS; a release step that cannot get it is BLOCKED, never green. SKIP reason code: the §11.4.69 closed set (`geo_restricted`, `operator_attended`, `hardware_not_present`, `topology_unsupported`, `network_unreachable_external`, `feature_disabled_by_config`, `artifact_not_yet_built`) has no member for an absent credential, and `credentials_absent`, which §11.4.289(E) and some tools cite, is NOT in it, so a helper that enforces the closed set rejects it at call time. No member of the set may be used to misstate the cause (§11.4.6). Until the operator decides whether to add a credential member to §11.4.69 (§11.4.66; owed, tracked), such a test does NOT call an enforcing closed-set SKIP helper (it would reject every code). It records its SKIP outside that helper, in the runner's own SKIP record, with the marker `no-closed-set-code`, the cause `credentials_absent` and the variable name only; it never records a PASS, and the runner counts it as a SKIP, never as a PASS. Where the runner has no way to record a SKIP outside the helper, the test exits non-zero naming the cause (fail closed), and the gap is reported in both cases. A CLONE WITHOUT ACCESS to the private submodule (ABSENT BY ACCESS): the instruments that check every declared submodule fail or report BLIND on such a clone as they are written today: the §11.4.233(G) preflight (classes ABSENT/UNINITIALISED and UNFETCHABLE fail closed), the §11.4.299(F) parity check (an uninitialised own submodule is exit 2) and §11.4.299(H) latest check, and the §11.4.31 manifest gate (a manifest is required in every own-org repository declared in `.gitmodules`). `git clone --recurse-submodules` also fails: measured 2026-11-30 with git 2.53.0, a submodule whose URL cannot be reached made the recursive clone exit 1, and setting `update = none` for that submodule in `.gitmodules` made it skip the submodule ("Skipping submodule") and exit 0; that measurement used an unreachable local URL, not a hosting platform refusing access, so behaviour against a real private remote is UNCONFIRMED. Recognising a DECLARED private submodule that is absent by access as a state of its own, in which only the declared sensitive steps refuse and the instruments above report it by name instead of failing the whole clone, is owed work (contract of `CM-SECRETS-ABSENT-FAILS-CLOSED`, below). Until it lands, a clone without access is NOT claimed to build or to pass those checks; it reports which checks failed and which steps it cannot run.

**(D) KEYS ARE ENCRYPTED AT REST; THE PASSPHRASE IS THE OPERATOR'S.** Private keys and signing keys inside the private submodule are stored encrypted with a tool the consumer declares as DATA. The passphrase or decryption key is held ONLY by the operator: it is never committed to any repository (the private submodule included), never written to an environment file, a log, an evidence file, agent memory or a transcript, and never typed by an agent from memory. A step that needs it runs operator-attended or through an operator-provided agent or keyring that exposes the operation, not the passphrase. Other sensitive-data classes are encrypted at rest as well unless a recorded operator decision (§11.4.66) names the class and accepts plaintext inside the private submodule. A non-exportable key is used where it lives (the module, token or signing service performs the operation); only its reference is in the private submodule. DECRYPTED MATERIAL AT RUN TIME lives only in process memory, or, when a tool needs a file, in a file of mode 0600 inside a directory of mode 0700 owned by the user running the step on a memory-backed file system (tmpfs) (§11.4.10(6)); never on persistent disk, never inside a repository's working tree, never in a container image layer, a build cache or an artifact; it is removed when the step ends, on failure as well as on success (for example through an exit trap). A host that has no memory-backed file system for this refuses the step and names the reason. The private submodule's privacy (clause (B)) is a second barrier, never a replacement for encryption of keys.

**(E) NEVER PRINTED, LOGGED OR COMMITTED (§11.4.10).** No agent, script, hook, test or tool prints, logs, echoes, records or commits a sensitive value; reports, gates and inventories name the item, its class and its path only. A command line that would carry a value (an argument, a URL with a token) is replaced by a file descriptor, an environment variable read by name, or the platform's credential helper.

**(F) THE PRIVATE SUBMODULE FOLLOWS THE WORK-ON-MAIN AND PUSH RULES.** Its changes are made on its `main` and land there (§11.4.288); the consuming repository's gitlink records a commit reachable from the private submodule's `main` on every one of its upstreams (§11.4.288(D)); the parent pointer moves only after the private submodule's merged `main` is read back on every upstream (§11.4.299(C)), and every one of those upstreams must read `PRIVATE` under clause (B). It is listed in the consuming repository's `helix-deps.yaml` like any own-org dependency (§11.4.31; this anchor adds no key to that closed schema; its private status is carried by the declaration). Pull-request delivery (§11.4.297), where declared, applies to it unchanged, on its own private platform; those pull requests carry its data and are therefore allowed only where clause (B) reads the platform `PRIVATE`. Its workable items, if mirrored, go only to trackers whose visibility reads private (§11.4.300).

**(G) EXISTING SENSITIVE DATA: INVENTORY BY NAME, THEN MIGRATE BY REVIEWED CHANGE.** On adoption, and whenever a new class is declared, every own repository (the project root and every own-org submodule) is scanned, in its tracked tree and in its whole history, with a control-needled instrument (§11.4.273: a known-present synthetic needle must be found and a fabricated one must not). The inventory records, for each finding, the repository, the path, the commit range, the class and the item NAME, never the value, and is itself tracked only inside the private submodule when it names locations an attacker could use. Each item is then moved into the private submodule and removed from the public tree by an ordinary reviewed change (§11.4.142, §11.4.209; a pull request where §11.4.297 is declared), one tracked item per migration (§11.4.197). An item found in history that reached a public remote is also handled under clause (H). An item found in the history of a repository whose upstreams all read back `PRIVATE` but which is not the declared private submodule (for example a private parent) has not been published, but it was readable by every account with access to that repository and was not encrypted per clause (D): it is migrated forward as above and rotation is RECOMMENDED; leaving it unrotated needs a recorded operator decision (§11.4.66) that accepts the exposure, by item name.

**(H) A SECRET THAT REACHED A NON-PRIVATE REMOTE IS COMPROMISED: ROTATE IT, NEVER REWRITE THAT REMOTE'S HISTORY.** (1) A value that reached any remote whose visibility was not read back `PRIVATE` at that time (a push to a public repository or mirror, a push to an upstream that read `NOT-PRIVATE` or `UNKNOWN`, a private upstream whose visibility later changed, or a public tracker, issue, pull request or log) is compromised from that moment: clones, forks, caches and mirrors keep it. A rotatable value is rotated or revoked at its issuer (§11.4.10(7)), the new value goes only into the private submodule, the old one is removed from the tree by a forward commit, and the rotation is recorded by item name. The history on that remote is NOT rewritten: no filter-repo, no BFG, no non-fast-forward overwrite of any remote ref, with or without approval (§11.4.113 is absolute). Where §11.4.10.A(4) mentions a history purge followed by a force-push, §11.4.113 governs and that route is closed (dated note in §11.4.10.A(4)). (2) A value committed only to LOCAL commits that have never reached any remote is not published. Before any push, it is removed from those unpushed commits: first a §9.2 backup of the repository (the local commits included), then the unpushed commits are rewritten so that the value is absent and every other change they carry is kept, then a control-needled scan (§11.4.273) of the range about to be pushed shows the value is gone. No remote ref is overwritten, so §11.4.113 does not apply: §11.4.113 covers only pushed history (operator-confirmed 2026-11-30 (§11.4.66)). §11.4.113 step 3 forbids a rebase, reset or `--allow-unrelated-histories` that could drop commits while integrating work that is to be published (per §9 no-commit-loss); the rewrite here is not that case, because it touches only commits that exist on no remote, keeps every change they carry except the value, and the §9.2 backup keeps the original commits retrievable, so nothing is lost. A commit that has reached any remote, even a private one, is never rewritten. (3) A value of a class that cannot be rotated or revoked (personal data of real people, biometric data, a person's identity record) that reached a non-private remote cannot be made safe: rotation does not exist for it. It is removed forward from the tree, every related value that can be rotated is rotated, and the incident is reported to the operator and recorded as an operator decision (§11.4.66). Whether a notification or erasure duty under applicable law follows is UNCONFIRMED and is an operator question, never an agent's judgment. Nothing in this clause undoes a publication.

**(I) WHAT THIS ANCHOR CHANGES AND WHAT IT DOES NOT.** CHANGED, by dated amendment notes in the amended text itself (precedence above; operator-confirmed 2026-11-30 (§11.4.66)): §11.4.10 rules (1) and (2) and its `.gitignore` pre-commit check, and §11.4.30 class (4) and its pre-commit audit (`CM-GITIGNORE-PRECOMMIT-AUDIT`), do not apply inside the private submodule to the sensitive data this anchor places there; §11.4.10 rule (3) may load values from the initialised private submodule (decrypted per clause (D)); the history-purge route of §11.4.10.A(4) is closed for any value that reached a remote (clause (H)). NOT CHANGED, full text kept: §11.4.10 rules (4) to (7), §11.4.10.A (1) to (3) and (5), §11.4.30 classes (1) to (3) and (5) to (7) (which bind the private submodule like any repository), §11.4.31, §11.4.69, §11.4.113, §11.4.233(G), §11.4.252, §11.4.287, §11.4.288, §11.4.289, §11.4.297, §11.4.299 and §11.4.300. INTERPLAY OWED, not changed here: §11.4.233(G), §11.4.299(F)/(H) and §11.4.31 have no state for a declared private submodule that is absent by access (clause (C)); §11.4.69 has no reason code for an absent credential, and §11.4.289(E) names one it does not contain (clause (C)). This anchor adds the single place of clause (A), the visibility read-back of clause (B), the fail-closed rule of clause (C), the encryption, passphrase and run-time rule of clause (D), the inventory and migration of clause (G) and the rotation rule of clause (H).

**Honest boundary (§11.4.6).** A private repository protects data only as far as the hosting platform's access control and the accounts that can read it; it is not encryption, which is why clause (D) requires keys to be encrypted. A visibility read-back is a reading at a time: a change between two readings is caught only at the next reading, which is why clause (B) reads before and after every push. The public repository publishes the private submodule's location, name, commit identifiers, change cadence and declaration (clause (A)); only the data itself is kept out. A scan of trees and history finds the patterns and needles it is given; a secret in an unknown shape can be missed, and an empty result is evidence only with its control needle (§11.4.273). Whether every hosting platform a consumer uses supports private repositories and exposes their visibility to a read-only query is UNCONFIRMED per platform; a platform that cannot answer yields `UNKNOWN` and therefore no push. Nothing in this anchor recovers a secret already published: for a rotatable value, rotation ends the old value's use; for personal data and other values that cannot be rotated, nothing in this anchor limits the damage. The precedence over §11.4.10 and §11.4.30 amends an earlier operator mandate; it is operator-confirmed 2026-11-30 (§11.4.66) and applies inside the declared private submodule only. The gate shipped with this anchor proves only that the rule is present exactly once and identical in every carrier; the mechanism gates named below are owed.

Composes §1.1 / §9.2 / §11.4.3 / §11.4.6 / §11.4.10 / §11.4.10.A / §11.4.17 / §11.4.30 / §11.4.31 / §11.4.35 / §11.4.54 / §11.4.66 / §11.4.69 / §11.4.113 / §11.4.142 / §11.4.197 / §11.4.201 / §11.4.209 / §11.4.227 / §11.4.233(G) / §11.4.252 / §11.4.273 / §11.4.287 / §11.4.288 / §11.4.289 / §11.4.297 / §11.4.299 / §11.4.300.

Classification: universal (§11.4.17) — no repository, account, host, path or project literal; the consuming project supplies the private submodule's path and URL, its sensitive-data classes, its encryption tool and the steps that need the data as DATA (§11.4.35). Propagation gate `CM-COVENANT-114-303-PROPAGATION` (literal `11.4.303`, generated wrapper plus paired mutation test). Recommended mechanism gates, registered as deferrals `OWED-GATE-194` to `OWED-GATE-197` and NOT claimed implemented (§11.4.6, §11.4.227(A)): `CM-SENSITIVE-DATA-IN-PRIVATE-SUBMODULE` (no sensitive item in any public tree or in history about to be pushed to a non-private upstream; a control needle proves the scan sees; local-only commits cleaned per clause (H)(2) before a push), `CM-PRIVATE-SUBMODULE-VISIBILITY-READBACK` (every upstream of the declared private submodule read back `PRIVATE` from its platform before the first add and before and after every push, recorded with time; a reading after a push that is not `PRIVATE` opens a clause (H) incident; local steps report the last reading and never refuse on it), `CM-SECRETS-ABSENT-FAILS-CLOSED` (every declared step refuses with a named reason when the private submodule is absent or a key cannot be decrypted, and never succeeds on a fallback; decrypted material only in memory or a 0600 tmpfs file removed after the step; a clone without access recognised as absent by access, refusing only the declared sensitive steps), `CM-SENSITIVE-INVENTORY-BY-NAME-ONLY` (the inventory and every report carry names, classes and paths, never a value). Paired §1.1 mutations: a synthetic secret placed in the public tree, an upstream of the private submodule reported public or unreadable before or after a push, the private submodule removed before a signing step that then succeeds on a fallback key, decrypted key material left on persistent disk after the step, a value written into the inventory, each MUST make its gate FAIL; golden-FALSE per §11.4.201(1): a clone without access that refuses only the declared sensitive steps and names them, and an offline local build from an initialised private submodule with no fresh visibility reading, MUST NOT fire any.

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.303.

**Non-compliance is a release blocker. No escape hatch — no `--secrets-in-public-repo-OK`, `--assume-private`, `--skip-visibility-readback`, `--fallback-to-plaintext`, `--stub-key-when-absent`, `--unencrypted-signing-key`, `--commit-passphrase`, `--print-secret`, `--rewrite-pushed-history-to-remove-secret`, `--force-push-secret-purge`, `--inventory-with-values`, `--decrypted-key-on-disk`, `--force-add-ignored-submodule-path` flag exists.**

