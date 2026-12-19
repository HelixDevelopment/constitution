# Proposal — SERVER-SOFTWARE release class (new clause (I) of §11.4.298)

**Revision:** 1
**Last modified:** 2026-12-19

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19 |
| Status | draft |
| Status summary | PROPOSAL, not landed: `Constitution.md` is NOT edited by this document. Split out of the HLBA-2 proposal (revision 2) after two NO-GO rounds so it can be reviewed and landed on its own. INTERPRETATION (UNCONFIRMED): no operator decision about this class was found in any record. Needs independent review (§11.4.142, §11.4.209) and operator sight. |
| Issues | Roadmap-Item: CON-PENDING-SLSA-HOSTED-GAP (placeholder: no tracker item exists for the server class; one is to be filed through §11.4.202 before landing, §11.4.302(B)) |
| Issues summary | No item yet; filing is a landing precondition. |
| Fixed | — |
| Fixed summary | — |
| Continuation | Operator decides open question 1; file the item; review; land the text between the marker lines and the re-pin together. |

## Table of contents

- [Why this exists](#why-this-exists)
- [Class inventory](#class-inventory)
- [Marks and decision sources](#marks-and-decision-sources)
- [Proposed text: SERVER-SOFTWARE class (new clause (I) of §11.4.298)](#proposed-text-server-software-class-new-clause-i-of-114298)
  - [Which clauses this changes](#which-clauses-this-changes)
  - [Clause (I)](#clause-i)
- [Proposed gate rows and reconciliation with registered deferrals](#proposed-gate-rows-and-reconciliation-with-registered-deferrals)
- [Landing steps](#landing-steps)
- [Open questions for the operator](#open-questions-for-the-operator)
- [Disposition of the round-1 and round-2 findings](#disposition-of-the-round-1-and-round-2-findings)

## Why this exists

§11.4.298 gates every deployment and tag of a deployable build on a full live run on connected physical target hardware of its product. A product that is server software has no hardware of its own: it runs in whatever environment the customer provides. Clause (H) gives one narrow class (hosted static files) its own live runs, and (H1) says (H) applies to that product kind "and for no other product". A server class therefore needs its own clause, not an extension of (H). The idea was proposed in the HLBA-2 proposal revisions 1 and 2 and was found defective twice for the same reasons (see [Class inventory](#class-inventory)).

## Class inventory

| Class | Instances (rounds 1 and 2 of the shared proposal) | Closure by construction here |
| --- | --- | --- |
| K3. Contradiction with canon or between clauses | R1-09, R2-07 | The section [Which clauses this changes](#which-clauses-this-changes) lists, clause by clause, how §11.4.298 reads for this class and what stays. The clause text carries no "changes no other clause" sentence. |
| K4. A control without its enforcement | R1-10, R2-07, R2-12 | Each control of the clause maps to a field of the gate record (clause (F) as read for the class), and the registered deferral OWED-GATE-185 is amended in the same landing. The comparability key is defined as bytes. |
| K2. A text cites a clause its own anchor forbids citing | R2-13 | The clause cites nothing from (H); it states its own rules. |
| K6. Scope creep | R1-09 | One subject: this class. The scanner text and the HLBA-2 note are separate proposals. |

## Marks and decision sources

INTERPRETATION (UNCONFIRMED) — the whole class, including whether it is wanted. Revision 1 of the shared proposal claimed an "operator decision of 2026-12-18" for it; that statement was withdrawn in revision 2 and stays withdrawn. The decision record (session memory 2026-12-18) has no entry about a server class.

## Proposed text: SERVER-SOFTWARE class (new clause (I) of §11.4.298)

Only the text between `BEGIN PROPOSED TEXT` and `END PROPOSED TEXT` is proposed for `Constitution.md`.

BEGIN PROPOSED TEXT

### Which clauses this changes

**(I) governs a product of the SERVER-SOFTWARE class only.** For such a product, §11.4.298 reads as follows. Every clause not listed is unchanged.

| Clause of §11.4.298 | Reading for the SERVER-SOFTWARE class |
| --- | --- |
| (A) | A DEPLOYABLE BUILD is the set of component images or packages that the product's declared topology names; a DEPLOYMENT is putting any of them anywhere but the topology of its own live run. |
| (B) | Replaced by (I)(3) and (I)(4): the live run is on the declared topology, not on physical target hardware. |
| (C) | "Its own target hardware" is read as "its own declared topology". |
| (D) | Unchanged: four states, no fifth. `BLOCKED-NO-HARDWARE` is the state when the topology cannot be stood up; the gate record carries the reason `topology-not-standable` and the failing component. |
| (E) | Unchanged. |
| (F) | The "target identity read from the hardware" of the gate record is, for this class, the topology identity: the sha256 of the topology file in its canonical form ((I)(3)) and the component digests read back from the running components. |
| (G) | Unchanged. |
| (H) | Not cited for this class and not changed. |

### Clause (I)

**(I) SERVER-SOFTWARE class.**

1. **Membership is recorded, never self-declared.** A product is of this class only by a recorded operator decision (§11.4.66) that names the product, its topology file and the date. A product with target hardware of its own is never of this class.
2. **What is given up.** Proof about any specific physical machine, about the customer's production environment, and about every property the declared topology does not contain.
3. **The live target is a declared topology.** The topology is a consumer DATA file (§11.4.35) in TSV form, one row per component with the columns `component`, `kind`, `digest`, `version`, `resource_profile`, `config_values`, sorted by `component`, newline-terminated, UTF-8. It names every component with its image or package digest (§11.4.264) and every real dependency (real database, real broker, real downstream services, no test doubles, §11.4.289) and every configuration value that changes behaviour. Boot-time invariants of each component are asserted and recorded (§11.4.254). The CANONICAL FORM of a topology file is the same bytes with the `digest` column of the row of the product under test replaced by the literal `PRODUCT_UNDER_TEST`. The COMPARABILITY KEY of the §11.4.293 comparison is the equality of three values: the sha256 of the canonical form, the test suite identity (version and sha256), and the harness command. If any differs, the comparison is `INCOMPARABLE-BASELINE-MISSING`.
4. **Live run and gate.** The run executes every existing test of the suite against the running topology, deterministically (§11.4.50), and the §11.4.293 no-worse comparison against the previous release's run on the same comparability key is required for `RELEASABLE`.
5. **No fifth state.** When the topology cannot be stood up (a component missing, a digest unfetchable, a dependency unavailable, a boot invariant failing), the state is `BLOCKED-NO-HARDWARE` with reason `topology-not-standable`; it deploys and tags nothing and is never reported as passed. First-baseline acceptance stays an operator decision; without a recorded decision the state is `BLOCKED-NO-BASELINE`.
6. **Deployment is progressive and verified after.** Deployment of a candidate follows §11.4.265 (traffic-shifted rollout with automated abort on SLO and business metrics, thresholds being consumer DATA); after deployment the deployed component digests are read back from the production target and compared to the tested topology (§11.4.200), and a smoke check is a fail-closed precondition of traffic (§11.4.265(E)). A candidate shown to fail after deployment is `REFUSED-REGRESSED` and is restored to the previous known-good digest (§11.4.264(E)). A waiver for any condition of this clause follows §11.4.271 only.
7. **Honest boundary.** A topology run proves the server behaves on that topology, not in the customer's environment. It does not relax §11.4.185 manual QA or §11.4.264 build-once-promote.

END PROPOSED TEXT

## Proposed gate rows and reconciliation with registered deferrals

Ids are assigned at landing. Gate code is a separate work item and is not claimed shipped (§11.4.6, §11.4.227).

| Existing row | Disposition |
| --- | --- |
| `CM-RELEASE-GATE-PER-PRODUCT` (OWED-GATE-185, line 325 of `scripts/gates/gate_ledger_deferrals.tsv`) | AMENDED at landing, in the same commit. Its contract requires that the live run was on physical target hardware of the product identified from the target at run time, never an emulator, a host run, a replayed record or another product's hardware. Added: "except a product of the SERVER-SOFTWARE class (§11.4.298(I)), whose run is on its declared topology identified by the canonical-form sha256 and the component digests read back from the running components". Added golden-FALSE: a server-class product with a recorded membership decision and a topology run is `RELEASABLE` and does not fire; golden-TRUE: a product with no recorded membership decision that presents a topology run instead of hardware is refused. |
| `CM-RELEASE-GATE-ANCHOR-WIRED` (`scripts/gates/cm_release_gate_anchor_wired.sh`) | RE-PINNED at landing: see Landing steps. |

| Gate name | Contract |
| --- | --- |
| `CM-SERVER-RELEASE-TOPOLOGY-LIVE` | Triggers on a gate record whose `class` field is `server-software`. FAIL when the product has no recorded membership decision, the topology file has no digests, the run used a test double, the comparability key differs from the baseline's yet the verdict is not `INCOMPARABLE-BASELINE-MISSING`, the component digests read back differ from the topology, or the state is `RELEASABLE` while a component could not be stood up (must be `BLOCKED-NO-HARDWARE` with reason `topology-not-standable`). Golden-FALSE-with-carrier: a hardware product whose release note says "no server component was changed". |

Paired §1.1 mutation: run against a fixture server; change one config value without changing the key; report `RELEASABLE` with a component down; drop the membership record.

## Landing steps

1. File a tracker item for the class through §11.4.202 and replace the placeholder trailer; publish through `scripts/release/land_vehicle.sh prepare --item-id <new id>`; no history rewrite, no force-push.
2. Edit the §11.4.298 block of `Constitution.md` (clause (I), and every place that lists the clauses as (A) to (H)) and every mirror block (`CLAUDE.md`, `AGENTS.md`, `QWEN.md`, `GEMINI.md`) in lockstep (§11.4.157, §11.4.227(B)).
3. Re-pin `scripts/gates/cm_release_gate_anchor_wired.sh` in the SAME commit: `PIN_CANON` and `PIN_CARRIER` (the sha256 of the whitespace-free text of the canon block and of the mirror block, lines 188-189 when this was written) are recomputed with the script's own `digest` function, never hand-edited; its list of clause headings ("(A) to (H)", line 166) and the matching mutation test change to include (I). Without this the gate FAILs on the landed text.
4. Amend the OWED-GATE-185 row and register the gate row above in `scripts/gates/gate_ledger_deferrals.tsv`.
5. Run the anchor-wired gate, its mutation test, the block-integrity and lockstep gates, a clause-letter reference check, `CM-DOC-REACHABILITY` and the README link gates.

## Open questions for the operator

1. Is the server-software class wanted at all, and which products belong to it (a recorded decision per product)? INTERPRETATION: no decision was found.
2. Is reuse of `BLOCKED-NO-HARDWARE` with the reason `topology-not-standable` acceptable, or does a name that says "hardware" mislead for this class? (The text keeps four states because §11.4.298(D) says there is no fifth.)
3. Are the §11.4.298(I)(3) columns right for the topologies in use?

## Disposition of the round-1 and round-2 findings

| Finding | Disposition |
| --- | --- |
| R1-09 | Fixed: new clause letter (I) (free: (A) to (H) exist), no fifth state, (H) not cited, the clause table says what is read differently. |
| R1-10 | Fixed: recorded membership, what is given up, post-deploy read-back, §11.4.265, §11.4.254, §11.4.271. |
| R1-11 | Fixed: the operator-decision claim is withdrawn; INTERPRETATION mark. |
| R2-07 | Fixed: the clause table states the changes for (A), (B), (C), (F) and "(I) governs this class only"; "changes no other clause" is removed; OWED-GATE-185 is amended with the contract text above. |
| R2-12 | Fixed: canonical form defined as bytes with a fixed placeholder. |
| R2-13 | Fixed: no citation of (H8); the clause states its own rules. |
| R2-16 | Fixed: landing step 3 re-pins the §11.4.298 sha256 values and the clause-letter list in the same commit. |

Not verified by this revision: the sha256 pins and the clause-heading list of `cm_release_gate_anchor_wired.sh` were read (lines 166, 188, 189) but the gate was not run against a mutated block; whether the topology columns suit real server products; nothing about customer environments.
