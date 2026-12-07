# CON-270 verification — the named gate is now a REGISTERED DEFERRAL

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:57:06Z |
| Status | active |

## Table of contents

- [The claim under test](#the-claim-under-test)
- [Captured evidence (measured 2026-12-04, in this working tree)](#captured-evidence-measured-2026-12-04-in-this-working-tree)
- [Verdict](#verdict)
- [Non-claims (§11.4.6)](#non-claims-1146)
- [Method and limits](#method-and-limits)

## The claim under test

CON-270 ("README-link review F2", Type Task) states, in its own body:

> `CM-README-DOC-ENTRYPOINT-COMPLETE` is named in the corpus but **neither implemented nor a registered deferral**.
> Register a deferral in `scripts/gates/gate_ledger_deferrals.tsv` and `docs/owed_gate_implementations.md`, or
> implement it. **Acceptance: the name is implemented or registered.**

The item is therefore stale when its acceptance clause is satisfied: the gate name is either implemented, or
registered as a deferral in BOTH named files.

## Captured evidence (measured 2026-12-04, in this working tree)

```text
$ grep -n "CM-README-DOC-ENTRYPOINT-COMPLETE" scripts/gates/gate_ledger_deferrals.tsv
543:CM-README-DOC-ENTRYPOINT-COMPLETE	OWED-GATE-192	bulk-registered 2026-12-04: a named gate with no executable
     seam yet; each needs a real detector before it can be implemented, tracked in
     docs/owed_gate_implementations.md §OWED-GATE-192

$ grep -n "CM-README-DOC-ENTRYPOINT-COMPLETE" docs/owed_gate_implementations.md
1510:- `CM-README-DOC-ENTRYPOINT-COMPLETE`

$ grep -n "OWED-GATE-192" docs/owed_gate_implementations.md
1302:## OWED-GATE-192 — named gates with no executable seam (266 gates)

$ ls scripts/gates/ | grep -i "readme_doc_entrypoint\|doc_entrypoint"
(no output — no implementing gate script exists)
```

## Verdict

**STALE-FIXED.** Both files the item names as the required registration sites now carry the gate name:

* `scripts/gates/gate_ledger_deferrals.tsv` line 543 registers it as `OWED-GATE-192` (a tracked §11.4.227(A)
  registered deferral), which is one of the two outcomes the item's own acceptance clause names.
* `docs/owed_gate_implementations.md` carries the matching `OWED-GATE-192` section (line 1302) and lists the gate
  inside it (line 1510), which is the other half of the registration the item required ("Register a deferral in
  `scripts/gates/gate_ledger_deferrals.tsv` **and** `docs/owed_gate_implementations.md`").

The complaint the item names — "neither implemented nor a registered deferral" — is no longer true of the tree.
Closed as a Task with the type-aware terminal status `Completed (→ Fixed.md)` (§11.4.33).

## Non-claims (§11.4.6)

* This closure proves the **registration** outcome only. It does **not** claim `CM-README-DOC-ENTRYPOINT-COMPLETE`
  is implemented: no gate script of that name exists (evidence above), and §11.4.212 README reachability remains
  UNENFORCED. The enforcement work is now owned by the `OWED-GATE-192` deferral, not by this item.
* This closure does **not** claim the underlying review finding is fixed. CON-269 ("164 docs/*.md are not linked
  from README") is the item that carries the actual reachability defect and it **remains open** — measured
  2026-12-04: CON-269 status is `Queued`.
* Whether `OWED-GATE-192`'s bulk registration (266 gates, dated 2026-12-04) is itself an adequate §11.4.227(A)
  disposition is not assessed here and is UNCONFIRMED by this verification.

## Method and limits

The verdict rests on reading two files the item itself names and on the absence of an implementing script. No
runtime behaviour is asserted, so no test was run and none would have added evidence for this particular claim
(the claim is about registration, not behaviour). The `grep` null for an implementing script is a
presence-absence check on a directory listing, not a §11.4.273-needled search of the whole corpus; it is quoted as
a supporting observation only, and the verdict does not depend on it.
