# Release pipeline — eight phases, the evidence gate, and the publish read-back

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2027-01-01T16:00:00Z (revision 3: `non_generated_changes` cited by function name); 2027-01-01T13:11:00Z (revision 2: allow-list names the CHANGELOG twins); 2026-12-05T01:24:33Z |
| Status | draft |
| Scope | The executed release pipeline: the eight phases of `scripts/release/release_all.sh`, every abort and skip edge between them, the FULL-versus-PROVISIONAL evidence gate, the publish read-back and its three verdicts, and the final verdict/exit-code tree. |
| Authority | Documentation only; no new anchor. §11.4.258 (the four diagram classes) governs; the release *state* vocabulary and the id lattice are drawn in [lifecycles.md](lifecycles.md) §4 and are not repeated here. |
| Grounding | Every phase, edge and exit code below was re-read from `scripts/release/release_all.sh` on **2026-12-05**, cited by line. Where a behaviour is surprising it is stated as measured, not inferred. Zero `UNCONFIRMED` claims about this repository; the one external-target uncertainty (how a hosting web UI renders a release object) is labelled in place. |

## Table of contents

- [What changed in this revision (and why the previous one was stale)](#what-changed-in-this-revision-and-why-the-previous-one-was-stale)
- [How to read this document](#how-to-read-this-document)
- [1. The eight phases, with every skip and abort edge](#1-the-eight-phases-with-every-skip-and-abort-edge)
  - [Source of truth](#source-of-truth)
- [2. State machine: the FULL-versus-PROVISIONAL evidence gate](#2-state-machine-the-full-versus-provisional-evidence-gate)
  - [The two halves, and who may write them](#the-two-halves-and-who-may-write-them)
  - [What is refused](#what-is-refused)
- [3. The publish fan-out: ten platforms, four verdicts, three definitions of "published"](#3-the-publish-fan-out-ten-platforms-four-verdicts-three-definitions-of-published)
  - [Source of truth](#source-of-truth)
  - [The gate-to-release seam this phase does *not* close](#the-gate-to-release-seam-this-phase-does-not-close)
- [4. Sequence: the publish read-back](#4-sequence-the-publish-read-back)
  - [The five checks, and the verdict each can produce](#the-five-checks-and-the-verdict-each-can-produce)
  - [Source of truth](#source-of-truth)
  - [What is refused](#what-is-refused)
- [5. What is refused](#5-what-is-refused)
- [Rendering verification](#rendering-verification)
- [What is deliberately not drawn here](#what-is-deliberately-not-drawn-here)


## What changed in this revision (and why the previous one was stale)

The previous revision of this document was accurate when it was written (2026-12-04) and became wrong
within a day: three commits landed in `release_all.sh` and the file grew from 1030 to 1662 lines
(`git log --since=2026-12-04T20:00 -- scripts/release/release_all.sh`). The measurement, so a reader can
re-run it:

| What was stale | Previous revision | Now |
| --- | --- | --- |
| Every `release_all.sh` line citation | `:197` for the reused-tag refusal, `:909` for the validation refusal, `:964-988` for the publishers | the code moved; the reused-tag refusal is `:220`, the validation refusal `:1465`, the publishers `:964-1330` |
| **A whole mechanism: the FULL-versus-PROVISIONAL evidence gate** | absent from the document entirely | `require_full_release_evidence` (`:367`), called at `:1469`; drawn as §2 below |
| **A whole mechanism: the publish read-back** | "`200/201` → PASS" | a create's status is no longer the verdict; every release-object platform is read back and judged (`:650`), drawn as §4 below |
| The publish result classes | three (`PASS` / `SKIP` / `FAIL`) | four — `UNCONFIRMED` was added (`:56-60`, counted at `:1561`) |
| The verdict tree | `nfail` / `PUSH_INCOMPLETE` only | also `npass=0 and nunconf=0 and nskip>0` ⇒ `NOTHING PUBLISHED`, plus a named `NOT PROVEN PUBLISHED` list (`:1640-1656`) |
| Phase 2's forbidden-artefact guard | cited at `:807` | `:1355-1357` |
| Phase 8's next-cycle heading | `changelog_edit.py promote` wording | `changelog_edit.py handover` via a Python editor, with a named WARNING when it is missing (`:1614-1618`) |

None of this was a documentation error when written; it is drift. Recording it here is the point: a
diagram that silently describes the previous week's engine is a §11.4.6 bluff in picture form.

## How to read this document

[lifecycles.md](lifecycles.md) §4 draws the release **states** (`candidate` →
`hardening-in-background` → `closed-out`) and the **id lattice** (`-dev-` groups, decimal carry). This
document draws what that one collapses into a single box: the eight phases a release actually *executes*,
the evidence gate that decides whether it may wear a FULL label, the edges that skip or abort them, and the
read-back that decides whether a platform release may be called published.

The distinction matters because the halves fail differently. A wrong id makes two artifacts share one
identity; a skipped phase makes a release claim a gate it never ran; and a create reported as published
without a read-back is a success claimed on a status code.

---

## 1. The eight phases, with every skip and abort edge

`release_all.sh` logs exactly eight phases (`:469, :1348, :1371, :1445, :1475, :1499, :1534, :1609`). Two of
them are reachable in `--publish-only` mode, six are not (`:1344`, `:1607`), and six arrows leave the
pipeline entirely. Five of the six aborts fire before the tag; the sixth is the only point at which the
repository can end up tagged-but-not-delivered.

```mermaid
flowchart TD
    S["start: release_all.sh"] --> P1["1/8 PREFLIGHT<br/>:469<br/>resolve current tag, next tag, release tag, class,<br/>enumerate targets from config or git remotes.<br/>A target is usable only if its token variable is set<br/>(codecommit also needs the aws CLI)<br/>:469-508"]
    P1 --> N1{{"no tag matches the prefix,<br/>a release half or -dev- group is not dotted digits,<br/>or --publish-only names no existing tag"}}
    N1 -->|yes| X2["die 2 — refusing to guess a version<br/>:178, :190, :216"]
    N1 -->|no| PO{"--publish-only?"}
    PO -->|yes| C1["consent prompt (same prompt as a full release)<br/>:510-542"]
    PO -->|no| C2["consent prompt, read from /dev/tty so a piped stdin works<br/>:510-542"]

    C2 -->|"answered no"| X1["die 1 — aborted by the operator,<br/>nothing was changed  :535"]
    C2 -->|"no answer"| X2b["die 2 — no answer on the prompt,<br/>nothing was changed  :534"]
    C2 -->|"pre-granted by --yes"| P2["2/8 COMMIT pending work  :1348<br/>stage everything, but FIRST refuse<br/>forbidden artefacts: .env, keys, node_modules,<br/>build output, logs  :1355-1359"]

    P2 -->|"a forbidden artefact is staged"| X1b["die 1 — refusing to commit/publish<br/>forbidden artefacts (§11.4.30)  :1357"]
    P2 --> P3["3/8 PREPARE release artefacts  :1371<br/>promote the CHANGELOG entry, bump doc revisions,<br/>regenerate trackers then summaries, README doc links,<br/>suite manifest + guide census, ONE final export pass,<br/>docs/changelogs/TAG.md, badges LAST  :1378-1443"]

    P3 --> P4["4/8 VALIDATE  :1445<br/>badges --check, suite manifest --verify,<br/>and only with --with-retest the heavy retest"]
    P4 -->|"any leg failed"| X3["die 1 — validation failed,<br/>refusing to tag  :1465"]
    P4 --> P4G{"class is release<br/>(--production) ?"}
    P4G -->|"yes"| EG["require_full_release_evidence  :1469<br/>see §2 — two halves, both must be VALID"]
    EG -->|"either half absent or stale"| X3b["die 1 — FULL release refused:<br/>§11.4.40/§11.4.185 evidence absent or stale  :1432"]
    EG -->|"both halves VALID"| P5
    P4G -->|"no (prerelease, the default)"| P5["5/8 COMMIT + PUSH the prepared release  :1475<br/>push_all_upstreams.sh --apply  :1483-1488"]
    P5 -->|"the push helper fails"| X4["die 1 — a release whose commits are<br/>not on every upstream is not released<br/>(§11.4.299)  :1489"]
    P5 -->|"helper absent: git push --all, and it fails"| W1["PUSH_INCOMPLETE=1 — the run continues<br/>to tag and publish  :1493"]
    P5 --> P6["6/8 TAG  :1499<br/>tag_and_release.sh pushes the tag to one<br/>remote per distinct push URL  :1503-1524"]

    P6 -->|"tree dirty and no --allow-dirty"| X5["die 1 — tree is dirty at tag time  :1501"]
    P6 -->|"tagger absent: git tag + push origin,<br/>and the push fails"| W1
    P6 --> P7["7/8 PUBLISH platform releases  :1534<br/>one branch per target, ten publisher functions,<br/>every release object READ BACK  :976-1330"]
    P7 --> P8["8/8 HANDOVER  :1609<br/>open the next cycle in the CHANGELOG,<br/>commit the evidence report, push every upstream  :1611-1631"]
    C1 --> P7

    P8 --> V{"final verdict tree<br/>:1639-1662"}
    W1 --> V
    V -->|"nfail=0, PUSH_INCOMPLETE=0,<br/>npass=0, nunconf=0, nskip>0"| R2["RELEASE COMPLETE — tagged and pushed<br/>NOTHING PUBLISHED — n skip(s)<br/>exit 0  :1641-1646"]
    V -->|"nfail=0, PUSH_INCOMPLETE=0,<br/>and nunconf>0"| R5["RELEASE COMPLETE, plus<br/>NOT PROVEN PUBLISHED on n platform(s)<br/>exit 0  :1647-1655"]
    V -->|"nfail=0, PUSH_INCOMPLETE=0"| R1["RELEASE COMPLETE  exit 0  :1647"]
    V -->|"PUSH_INCOMPLETE=1"| R3["RELEASE PARTIAL — tagged locally,<br/>NOT on every upstream (§11.4.299)<br/>exit 1  :1657-1659"]
    V -->|"nfail>0"| R4["RELEASE PARTIAL — tagged and pushed,<br/>n platform(s) failed<br/>exit 1  :1661-1662"]

    classDef stop fill:#fdd,stroke:#900,color:#000
    classDef warn fill:#ffd,stroke:#a80,color:#000
    class X1,X2,X2b,X1b,X3,X3b,X4,X5 stop
    class W1,R3,R4,R5 warn
```

Four behaviours in that graph are easy to misread, so they are stated explicitly:

- **A dry run validates nothing.** Phase 4 is wrapped in `if [ "$DO_IT" -eq 1 ]` (`:1446`); with `DO_IT=0`
  the badges/manifest/retest legs are not executed and the dry-run branch merely prints what it *would*
  run (`:1472`). A dry run therefore reports the id it would mint and the targets it would publish to — it
  says nothing about whether the gates would pass, and the evidence gate is not evaluated at all.
- **The evidence gate is evaluated AFTER validation, deliberately.** `:1466-1467` says why: so the refusal
  message reports what is actually missing rather than what a flag asked for.
- **Phase 7 runs even in `--publish-only`.** The publish block at `:1534-1552` is outside the
  `if [ "$PUBLISH_ONLY" -eq 1 ] … else … fi` guard on phases 2–6, which is what makes re-publishing an
  existing tag possible without a second commit or a second tag.
- **`UNCONFIRMED` is not a failure and not a success.** It exits 0 (the tag is published and nothing was
  refused) but it is named individually in the summary, never folded into the count of verified targets
  (`:1649-1655`).

Phase 3 and phase 4 are the two that are *conditional on the project, not on this repository*: each step is
gated on the script existing (`if [ -f … ]`, `if [ -x … ]`, `:1381`), which is the §11.4.96 latent-binding
pattern — a consuming project without the tooling skips those steps instead of failing.

### Source of truth

| What | Where |
| --- | --- |
| Phase banners, in execution order | `:469, :1348, :1371, :1445, :1475, :1499, :1534, :1609` |
| Version derivation refuses rather than guesses | `:178` (no tag matches the prefix), `:190` (`-dev-` group not dotted digits), `:216` (`--publish-only` names no existing tag) |
| `bump_version` — the decimal carry | `:194-201` |
| `next_version_of` — bumps the owned half only | `:202-216` |
| Reusing a version is refused | `:220` (`die 1 "tag $TAG already exists — refusing to reuse a version (§11.4.151)"`) |
| The next cycle is the version after the released one | `:231` (`HANDOVER_TAG`) |
| The eight phases, and the dry-run default | `:96-97` (`DO_IT=0` default), phases as above |
| Release class: `prerelease` is the default, `--production` sets `release` | `:97` (`CLASS="prerelease"`), `:107` (`--production) CLASS="release"`), `:108` (`--prerelease`) |
| Consent: `--yes` pre-grants it; a dry run never prompts; no answer and "no" are distinct named failures | `:510-542` (`:512` dry-run return, `:534`, `:535`) |
| Phase 2 inspects the staged set before committing it | `:1348-1359` |
| Forbidden-artefact class refused at commit | `:1355-1359` |
| Phase 3 step order (mutating doc writers before the single export pass, badges last) | `:1378-1443`; the reason is recorded at `:1400-1406` |
| Phase 4 legs, the refusal, and the evidence gate | `:1445-1472` (`die` at `:1465`, gate at `:1468-1470`) |
| Phase 5 push, hard failure, and the softer fallback | `:1475-1497` |
| Phase 6 tag-time guards and the tagger | `:1499-1531` |
| Phase 7 dispatch table | `:1534-1552` |
| Phase 8 handover, its editor and its push | `:1609-1636` |
| Evidence report written **before** the handover commit | `$REPORT` at `:1559`, body `:1579-1600`, publish-only commit `:1603-1609`, full-run commit `:1611-1623` |
| Final verdict tree and exit codes | `:1639-1662` |

---

## 2. State machine: the FULL-versus-PROVISIONAL evidence gate

This is the newest mechanism in the engine and the one with the most consequence: it decides whether a tag
may be labelled FULL (`--production`) or must be called provisional (`--prerelease`, the default). It exists
because the label was previously derived from a flag and nothing else — the header records that v73.8 could
ship labelled FULL while the retest it implies was still Queued (CON-381), and the engine's own comment
states the rule the gate now enforces: *"A label the engine cannot back is a bluff, so the absence of a
verdict now blocks exactly as a FAIL does (§11.4.236)"* (`:326-330`).

Two independent **halves** must each be VALID for a FULL label. Each half is judged by the same four
questions, in this order, and each has its own failure state:

1. the evidence file exists (`:373`, `:397`);
2. for the retest half only, it records `"rc":0` (`:374`);
3. it names a commit (`evidence_commit`, `:353-357`) that is an **ancestor of HEAD** (`:378`, `:402`);
4. **nothing but generated documents has changed since that commit** (the function `non_generated_changes` in `release_all.sh`;
   ruled at `:382-388`, `:406-412`). The generated-path allow-list is `docs/`, `CHANGELOG.(md|html|pdf|docx)`,
   `README.(md|html|pdf)`, `VERSION`, `Stats.*`, `LICENSE` (`:437`).

```mermaid
stateDiagram-v2
    direction LR
    [*] --> Unproven: no evidence for this half

    Unproven --> Unproven: a release may still go out as PROVISIONAL —<br/>truthful, always permitted
    Unproven --> Proven: prove it — --with-retest records the retest half,<br/>or a HUMAN writes the QA record

    Proven --> Proven: only generated documents changed since<br/>(docs/, CHANGELOG, README, VERSION, Stats, LICENSE)
    Proven --> Stale: any non-generated path changed since the commit

    Stale --> Stale: more code changes — still stale
    Stale --> Proven: re-prove on the NEW commit —<br/>re-run the retest or re-confirm the QA
    Stale --> Unproven: the evidence file is removed

    Proven --> [*]: consumed by a FULL label

    state "UNPROVEN — no evidence file, or one naming no usable commit" as Unproven
    state "PROVEN for commit C — file present, rc 0 (retest half),<br/>C is an ancestor of HEAD, no non-generated change since C" as Proven
    state "STALE relative to HEAD — real evidence for code we no longer carry" as Stale
```

Four distinct situations assign `UNPROVEN`, and the code reports them with the same refusal but distinct
messages: the file is absent (`:373`, `:397`); the retest file does not record `"rc":0` (`:374`); the commit
field is empty or is not an ancestor of HEAD — one branch, `[ -z "$c" ] || ! merge-base --is-ancestor`
(`:377-379`, `:401-403`); or the recorded commit is an ancestor but the tree has moved on (`:382-388`,
`:406-412`). They are **not** drawn as separate states here, because the code does not distinguish them as
states — only as messages.

The **gate decision** is a total function of (both halves, class). It is drawn separately because the
interesting part is not what it permits but what it refuses:

```mermaid
flowchart TD
    A["release attempt"] --> B{"class == release<br/>(--production given?)"}
    B -->|no| PR["PROVISIONAL label<br/>tagged and pushed normally<br/>no evidence consulted  :1470"]
    B -->|yes| C{"retest half VALID?<br/>:373-389"}
    C -->|"ABSENT / NO-COMMIT /<br/>NOT-ANCESTOR / STALE"| R["die 1 — FULL release refused<br/>:1432"]
    C -->|yes| D{"manual-QA half VALID?<br/>:397-413"}
    D -->|"ABSENT / NO-COMMIT /<br/>NOT-ANCESTOR / STALE"| R
    D -->|yes| FULL["FULL label permitted<br/>:1469 returns 0"]

    R --> O1["option 1 — prove it:<br/>--with-retest records the retest half<br/>:1456-1459"]
    R --> O2["option 2 — do not claim it:<br/>--prerelease is truthful  :1424-1426"]
    R --> O3["the human half is never written<br/>by this engine  :1419-1422"]

    classDef stop fill:#fdd,stroke:#900,color:#000
    class R stop
```

### The two halves, and who may write them

| Half | File | Written by | Anchors |
| --- | --- | --- | --- |
| §11.4.40 heavy retest | `docs/qa/release-evidence/retest-latest.json` | `record_retest_pass`, called **only** after `run_full_suite.sh --include-heavy` exited 0 (`:359-364`, call site `:1459`); or imported from a finished log by `--record-retest-evidence` (`:440-466`) | §11.4.40, §11.4.236 |
| §11.4.185 manual QA | `docs/qa/release-evidence/manual-qa-latest.confirmed` | **a human only.** The engine prints the exact command and never writes the file (`:1419-1422`, `:403`) | §11.4.185 |

Evidence is keyed on the **commit that was retested, not on `HEAD^{tree}`**, and the code explains why:
phase 2 commits pending work *before* phase 4 validates, so a tree id captured before a run does not survive
the run, while a commit id does (`:333-339`).

### What is refused

- **A FULL label with either half absent** — including the case that motivated the gate: the retest exists
  but for an older commit (`:376`).
- **A FULL label with a half that is STALE** — present, naming an ancestor, but the code changed since. A
  change under any non-generated path voids the evidence (`:382-388`, `:406-412`). Changing only `docs/`,
  `CHANGELOG.md` (or its `.html`/`.pdf`/`.docx` twins), `README`, `VERSION`, `Stats` or `LICENSE` does **not** void it; that is the deliberate
  narrow allowance that lets phase 3's own document writes coexist with the evidence.
- **A recorded evidence file that is not a real PASS on the current commit.** `--record-retest-evidence`
  refuses, each with its own message: no such log (`:441`), a log with **no `RESULT:` line** — "so it proves
  nothing" (`:447`), a verdict that is not PASS (`:448`), a log that does not record the commit it ran
  against (`:450`), a log run against a **different HEAD** ("recording it would assert a retest of code that
  was not retested", `:452`), and a **dirty tree** ("a retest of a clean commit cannot vouch for uncommitted
  changes", `:454`).
- **An imported record does not weaken the gate.** It writes only the retest half and then says so:
  "a FULL label still additionally requires the HUMAN §11.4.185 record" (`:463-464`).

**The failure that fails most dangerously** is not a refusal — it is the *stale-but-ancestor* case. A retest
that genuinely passed three commits ago still names an ancestor, so only the `non_generated_changes` check
stands between a real PASS and a false FULL claim on code it never covered. That check is therefore the
load-bearing line in the gate, and the honest boundary is stated in the code: the claim it permits is
"retested this commit" **plus** "nothing but generated documents has changed since" (`:336-338`).

**Gate-code status, measured.** There is no `CM-*` gate asserted over this mechanism in the gate registry;
the enforcement is the engine's own `die` at `:1432`. That is a real seam (it refuses), but it is not a
registered gate, and it is not paired with a §1.1 mutation test.

---

## 3. The publish fan-out: ten platforms, four verdicts, three definitions of "published"

Phase 7 walks the target table and calls one of the publisher functions (`:1539-1551`). Seven of them
create release objects and are then **read back** (§4); three providers have no release object at all and
verify the *tag* instead, saying so in their own PASS text.

```mermaid
flowchart LR
    T["target row<br/>platform / base / slot / token var"] --> W{"token variable present?"}

    W -->|no| SK["SKIP — token variable absent<br/>never a failure  :321-325"]
    W -->|yes| F{"platform"}

    F -->|github| GH["gh release create, then REST POST<br/>fallback on any gh failure  :964-1018"]
    F -->|gitlab| GL["POST /api/v4/projects/ENC/releases<br/>:1019-1055"]
    F -->|codeberg, m3w| GT["POST /api/v1/repos/../releases<br/>Gitea family, one function  :1056-1095"]
    F -->|gitflic| GF["POST /project/../release<br/>title capped, 8000-byte body  :1096-1146"]
    F -->|gitverse| GV["POST with the mandatory media type  :1147-1216"]
    F -->|gitee| GE["POST ../releases?access_token=<br/>token in the QUERY, not a header  :1306-1330"]
    F -->|bitbucket| BB["no release object exists:<br/>GET refs/tags/TAG must be 200  :1217-1247"]
    F -->|azuredevops| AZ["no release object exists:<br/>GET the refs filtered to tags/TAG  :1248-1278"]
    F -->|codecommit| CC["no release object exists:<br/>aws codecommit list-tags-for-resource  :1279-1305"]

    GH --> RB["READ BACK the created object<br/>rb_fetch_* then read_back  :976-1330"]
    GL --> RB
    GT --> RB
    GF --> RB
    GV --> RB
    GE --> RB
    RB --> V{"judged against the claim<br/>see §4"}
    V -->|"all checks verified"| PASS["PASS"]
    V -->|"read-back contradicted the claim"| FAIL["FAIL"]
    V -->|"read-back impossible"| UNC["UNCONFIRMED"]

    BB --> PASS2["PASS — 'tag present',<br/>stated as such  :1227"]
    AZ --> PASS2b["PASS — 'tag present'  :1263"]
    CC --> PASS2c["PASS — 'tag present'  :1295"]

    CRE{"create answered"} -.->|"200 / 201"| RB
    CRE -.->|"already exists<br/>(422 / 409 / 400 duplicate)"| SKIPo["SKIP — idempotent re-run,<br/>not a failure  :1004"]
    CRE -.->|"401 / 403"| FAILT["FAIL — token rejected"]
    CRE -.->|"anything else"| FAILE["FAIL"]
```

The three tag-only providers are the ones a reader is most likely to mis-credit. `bitbucket` reports
`PASS "tag present (Bitbucket has no release objects; tag verified)"` (`:1227`) and a `404` is a **FAIL**
with the cause named — the git push did not land. `azuredevops` reports `PASS "tag present (Azure Repos has
no release objects; tag verified)"` (`:1263`). `codecommit` reports the same shape through the AWS CLI
(`:1295`) and SKIPs with the tooling reason when `aws` is absent. None of the three creates a release
object, and none claims to.

`rec()` (`:545-549`) is the single recording point: every publisher appends `(platform:slot, STATUS,
detail)` to two parallel arrays, which is what the evidence report counts (`:1561-1602`) and what the final
verdict branches on (`:1639-1662`).

### Source of truth

| What | Where |
| --- | --- |
| `rec` — one verdict line per target, kept in two arrays | `:545-549` |
| Targets come from config rows or the git remotes; an unmappable remote is reported, not dropped | `add_target` `:238-244`, `url_host_slot` `:245-272`, `derive_from_remotes` `:273-313` |
| A target is "usable" only with its token variable set; codecommit needs `aws` | `want_platform` `:136-141`, `tok_state` `:321-325` |
| github: `gh` first (absent ⇒ REST), REST fallback on any `gh` failure, `422/409 already_exists` ⇒ SKIP | `:964-1018` (`:500` gh probe, `:1004` duplicate) |
| gitlab: REST only, `409` and a duplicate `400` ⇒ SKIP | `:1019-1055` |
| gitea family: one function for two platform names | `:1056-1095`, dispatch `:1541-1542` |
| gitflic: `Authorization: token`, no `/api/v1`, title capped at 48 chars, body capped at 8000 bytes | `:1094` (title), `:1104` (body limit), `:1096-1146` |
| gitverse: mandatory `Accept: application/vnd.gitverse.object+json;version=1`; an empty-body `422` is the duplicate signature, re-probed before classification | `:1138`, `:1145`, `:1147-1216` |
| gitee: token as a query parameter | `:1322`, `:1306-1330` |
| bitbucket / azuredevops / codecommit: tag verification, PASS text says so | `:1217-1247`, `:1248-1278`, `:1279-1305` |
| Notes body: generated from git history, two fallbacks, then a refusal on empty or placeholder | `make_notes` `:550-604` (`die` at `:591`) |
| Notes truncated rather than failed on an oversized body | `:594-599` |
| Release class reaches the payload as `prerelease` | `RB_PRE` `:972`; payloads at `:993`, `:1070`, `:1109`, `:1171` |

### The gate-to-release seam this phase does *not* close

Phase 7 publishes a tag whose phase 4 validated badges, the suite manifest and — only under
`--with-retest` — the heavy retest, plus (for a FULL label) the evidence gate of §2. It does **not** read a
verdict store, so a platform release can be created for a tag whose §11.4.135 verdict coverage was never
checked. That is the same measured gap [lifecycles.md](lifecycles.md) §5 records at the tag seam, seen from
the publish side; the gate that would close it (`CM-RELEASE-VERDICT-COVERAGE`) is a registered deferral, not
code.

---

## 4. Sequence: the publish read-back

The mechanism the header calls out as the reason this engine exists in its current shape: *"A successful
create is a CLAIM, not proof. `gh release create` exits 0, and every REST path answers 200/201, for a
release that is a DRAFT (invisible to every reader), for one created at a DIFFERENT tag, and for one whose
body the provider silently dropped"* (`:606-610`).

```mermaid
sequenceDiagram
    autonumber
    participant P as publish_* function
    participant A as provider API
    participant F as rb_fetch_provider
    participant J as read_back (judge)
    participant R as rec

    P->>A: create the release (POST, or gh)
    alt create refused
        A-->>P: 401 / 403 / other
        P->>R: FAIL — the provider refused
    else already exists (422 / 409 / duplicate 400)
        A-->>P: duplicate signature
        P->>R: SKIP — idempotent re-run, not a failure
    else create accepted (200 / 201, or gh exit 0)
        P->>F: fetch the object back
        F->>A: GET the release by tag (bounded retries)
        alt no HTTP answer
            A-->>F: nothing
            F-->>P: UNCONFIRMED — the create may have landed
        else answered with an error code
            A-->>F: e.g. 404 or 500
            F-->>P: UNCONFIRMED — the read-back GET answered HTTP N
        else 200 with the object
            A-->>F: the release object
            F-->>J: judge this payload against what was sent
            J->>J: tag matches EXACTLY?
            J->>J: not a DRAFT?
            J->>J: body non-empty and within the tolerant band?
            J->>J: pre-release flag agrees with the class?
            alt any check contradicted
                J-->>P: FAIL — with the specific contradiction
            else something could not be checked
                J-->>P: UNCONFIRMED — verified X, NOT verifiable: Y
            else every check verified
                J-->>P: PASS — read back: the verified list
            end
            P->>R: record that verdict and its detail
        end
    end

    Note over F,A: GitHub case: a DRAFT is invisible to<br/>GET /releases/tags/TAG, so a 404 is NOT<br/>proof of absence — the list page is searched<br/>and a draft found becomes the object under test  :780-806
```

### The five checks, and the verdict each can produce

| Check | Contradicted ⇒ | Not checkable ⇒ |
| --- | --- | --- |
| Tag matches exactly (a different tag is a different release) | `FAIL` | `UNCONFIRMED` if the field is absent |
| Not a draft (a draft is not released, whatever the status said) | `FAIL` | `UNCONFIRMED` where the provider has no draft field |
| Body non-empty, and within `len < sent*0.5` or `len > sent*2+4096` | `FAIL` (empty or off-band) | `UNCONFIRMED` if what was sent cannot be measured |
| Pre-release flag agrees with the release class | `FAIL` | `UNCONFIRMED` where the provider has no such field |
| (github only) draft-invisibility fallback: search the list page for a draft of this tag | `FAIL` (it is a draft) | `UNCONFIRMED` if the list cannot be read |

The field map per provider is explicit because the APIs differ: `tag_name`/`body`/`draft`/`prerelease` for
github, gitea, gitverse and gitee; `tag_name`/`description` and **no** draft or pre-release field for gitlab;
`tagName`/`description`/no-draft/`preRelease` for gitflic (`:663-670`). A `None` in that table is what makes
a check `UNCONFIRMED` rather than invented.

### Source of truth

| What | Where |
| --- | --- |
| The rule, and the three ways a status code lies | `:606-621` |
| Verdict vocabulary and its defaults — `RB_VERDICT` starts `UNCONFIRMED`, never `PASS` | `:626-629`, `:651-653` |
| Bounded, opt-in retries so propagation lag is not a false FAIL (§11.4.201(1)) | `RB_TRIES`/`RB_DELAY` `:623-625`, loop `:639-648` |
| The judge | `read_back` `:650-763` |
| Per-provider field map, with `None` for absent fields | `:663-670` |
| The five checks | `:717-754` |
| Verdict aggregation: any FAIL ⇒ FAIL; else any unverified ⇒ UNCONFIRMED; else PASS | `:750-754` |
| A verdict that cannot even be computed is `UNCONFIRMED` | `:756-762` |
| Per-provider fetchers: they only fetch, the judge is shared | `:766-902` |
| The GitHub draft-invisibility workaround | `:780-806` |
| Each publisher records `RB_VERDICT`, not the status code | `:980-981`, `:1001-1002`, `:1039-1040`, `:1079-1080`, `:1119-1120`, `:1180-1181`, `:1326-1327` |

### What is refused

- **Reporting PASS from a status code alone.** This is the refusal the mechanism exists for; a 200/201 (or a
  zero exit from `gh`) leads to the read-back, never to `rec PASS`.
- **Reporting PASS when the read-back could not be performed.** No answer, an error code, a non-JSON body, a
  body that is not a release object, or a missing tag field all yield `UNCONFIRMED` — *"absence of proof is
  not proof"* (`:620-621`).
- **Counting an `UNCONFIRMED` target as published.** It exits 0 but is named individually in the summary
  (`:1649-1655`) and appears as its own row class in the evidence report.
- **Trusting a single read when a provider may lag.** Retries are bounded and opt-in; the more likely error
  (declaring a slow provider failed) is what the retry exists to prevent, while an INVENTED PASS is what the
  `UNCONFIRMED` default prevents (`:621-623`).

**The failure that fails most dangerously** is the one this layer *cannot* fix: an `UNCONFIRMED` platform is
indistinguishable, in the exit code, from a fully verified one — both exit 0. Only the printed summary and
the evidence report distinguish them. A consumer that parses the exit code and ignores the report therefore
treats "created but unreadable" exactly like "verified", which is why the count of unconfirmed targets is
printed on its own line (`:1652-1654`) rather than being left to a reader to infer.

---

## 5. What is refused

The load-bearing part of this pipeline is the set of things it will not do.

- **It will not guess a version.** A tag whose `-dev-` group is not dotted digits is refused rather than
  normalised (`:190`). Normalising would silently rename a `-dev-` counter and break the §11.4.230(F.1)
  continuity.
- **It will not reuse a version.** `:220` refuses an existing tag before any write. This is the refusal
  that matters most: a reused tag makes two artifacts share one identity and invalidates every verdict
  recorded against the earlier one.
- **It will not grant a FULL label without both halves of evidence for this tree** (§2), and it will not
  import an evidence file that is not a real PASS on the current commit (`:441-455`).
- **It will not write the human half of that evidence** (`:403`, `:1419-1422`).
- **It will not commit or publish a forbidden artefact.** `.env`, private keys, `node_modules`, build
  output and logs abort the release at phase 2 (`:1355-1359`), before the tree is pushed to every upstream
  and published.
- **It will not tag after a failed validation leg** (`:1465`), including the heavy retest when asked for.
- **It will not tag a dirty tree** unless `--allow-dirty` (`:1501`).
- **It will not report a partial delivery as complete.** A push failure inside the helper is a hard `die`
  (`:1489`); a push failure on the fallback path, or a tag that was created but not pushed, sets
  `PUSH_INCOMPLETE` and the run ends `RELEASE PARTIAL`, exit 1 (`:1493`, `:1657-1659`).
- **It will not count a skip as a success.** When every configured target was skipped for lack of a
  credential, the verdict says `RELEASE COMPLETE` for the tag *and* `NOTHING PUBLISHED` in the same breath
  (`:1641-1646`), and phase 1 warned about exactly that before doing anything.
- **It will not count an `UNCONFIRMED` publish as verified** (`:1649-1655`).
- **It will not publish a blank release body** (`:591`).

**The failure that fails most dangerously across the whole pipeline** is the one the exit codes make visible
but the pipeline cannot prevent: `PUSH_INCOMPLETE` is set and the run *continues* to tag and publish
(`:1493`). The tag then exists locally and on whichever upstream answered, while the platform releases it
created are real and public. The final verdict does report `RELEASE PARTIAL` and exits 1, but only after the
public artefacts exist — which is why §11.4.299 puts the read-back in `push_all_upstreams.sh` before the
tag, and why the hard `die` at `:1489` is the path actually taken whenever the helper is present.

---

## Rendering verification

- All Mermaid blocks in this revision were rendered with **`mmdc` (mermaid-cli)** on this host, and the
  whole set was rendered in the same pass: **35 blocks across `docs/diagrams/`** (up from 32 before this
  revision) in a repository-wide sweep of **84 blocks in 1067 Markdown files**. That sweep is now a gate,
  `scripts/gates/cm_mermaid_renders.sh` (CM-MERMAID-RENDERS), which fails on any block that does not render.
- The oracle is `mmdc`'s **exit status plus a non-degenerate SVG**, and that oracle was control-needled
  before it was trusted: a valid block renders (`rc=0`, SVG written) and a deliberately malformed block
  fails (`rc=1`, no SVG written). A first "broken" fixture was *not* actually broken — it rendered its
  text as a label and correctly exited 0 — which is why the needle was re-chosen rather than trusted.
- One **carrier false-match was found and excluded**: the emitted SVG contains a stylesheet that defines an
  `.error-icon` class even for a clean diagram, so grepping the SVG for `error-icon` reports an error on a
  perfectly good render. The verdict therefore uses the exit status, not an SVG text grep (§11.4.201(7)(a)).
- The sweep **found four blocks in the repository that did not render at all** and had passed every previous
  check, because every previous check read links rather than pixels: `docs/guides/setup_script.md` (an edge
  label containing `--init-git`, where `--` is Mermaid's own edge-label delimiter),
  `docs/guides/action_prefix_system/DIAGRAMS.md`, `docs/jev/diagrams.md` and
  `docs/optimization/SPECKIT004_SUPERPOWERS_ANALYSIS.md` (a bare `;` inside a `sequenceDiagram` message, which
  breaks Mermaid's message lexer). All four are fixed in this revision and the sweep is green at 84/84.
- Not verified: how GitHub, GitLab or the repository's own Pandoc-based renderer displays these blocks.
  `UNCONFIRMED` for those targets — only `mmdc` was executed.

---

## What is deliberately not drawn here

- **The release *state* record** (`candidate` / `hardening-in-background` / `closed-out`) and the id
  lattice with its decimal carry: [lifecycles.md](lifecycles.md) §4, whose measurement stands — no file in
  this tree computes that state.
- **`tag_and_release.sh`'s own atomics** (how one tag is pushed to one remote per distinct push URL,
  `release_all.sh:1503-1524`): that is a separate script with its own behaviour; only its call site and its
  refusal semantics are drawn here.
- **The data-flow view of a release** (source → tag → published release, and where the evidence report
  lives): [data_flow.md](data_flow.md) §4.
- **The gate → evidence → release sequence**: [lifecycles.md](lifecycles.md) §5.
- **The `--record-retest-evidence` import flow as its own diagram.** It is six sequential refusals and three
  writes; it is drawn as prose in §2 with every line cited, because a state machine of six `die`s would be
  decoration. The reader who needs it gets the exact refusals instead of a picture.
