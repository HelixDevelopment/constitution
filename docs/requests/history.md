# Operator request history — this repository

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:28:20Z |
| Status | active; **reconstruction** (see §1) |
| Anchor | §11.4.208 (project-local, append-only, newest-first operator-request ledger) with §11.4.210 (capture must be mechanical) |
| Scope | Requests the operator made **to this repository** (HelixDevelopment/HelixConstitution, the helix constitution canon). Requests the operator made to a *consuming* project about this repository are recorded by that project and summarised here only where this repository's own record cites them |
| Tracked items | `CON-645` (the capture hook is not wired, which is why §1 exists) |

## Table of contents

- [1. What this file is, and the boundary of the reconstruction](#1-what-this-file-is-and-the-boundary-of-the-reconstruction)
- [2. The ledger (newest first)](#2-the-ledger-newest-first)
- [3. What this ledger proves about the project](#3-what-this-ledger-proves-about-the-project)
- [4. Append protocol (for the next row)](#4-append-protocol-for-the-next-row)


## 1. What this file is, and the boundary of the reconstruction

This file is the operator-request ledger for this repository: one row per operator request, newest
first, with the request's content, the timestamp **including an explicit timezone**, the track that
processed it, the alias that took the work, and the model + effort used. `[VERIFIED]`

**It is a reconstruction, written 2026-12-05, and its boundary is this:** before this date no ledger
existed. `docs/requests/history.md` was absent from the tree, there is no `.claude/settings.json` in
this repository, and no `UserPromptSubmit` writer anywhere appends operator prompts — grepping
`UserPromptSubmit` across `scripts/` returns only `action_prefix_expand.sh`, `credscan_hook.py`,
`cm_label_sync_hooks.sh` and their tests, none of which writes a request row. So for the whole history
of this project the operator's prompts were captured only **indirectly**: as verbatim quotations inside
anchor text, as quoted mandates in `CHANGELOG.md`, as relayed-decision records under
`docs/operator_decisions/`, as request-ids inside `docs/requests/constitution_requests.md`, and as
commit messages. `CON-645` tracks the wiring; this file records what those secondary sources prove and
marks everything else `UNKNOWN`. `[VERIFIED]`

**Consequently, most rows below have `track`, `alias`, `model` and `effort` = `UNKNOWN`.** That is not
laziness and it is not a placeholder: those fields were never recorded at the time, and §11.4.6 forbids
inventing a timestamp, an alias or a model. Where a source states a time *with* a zone, the zone is
quoted; where a source states only a date, the time is `UNKNOWN`; where a source says a request was
relayed from an interactive answer, it is marked **relayed, not verbatim**.

Expectation for the reader: a ledger that is honest about a systematic capture gap is worth more than
one that back-fills plausible values. `[VERIFIED]`

## 2. The ledger (newest first)

Columns: **ID** · **Request** (content, with the verbatim excerpt where one survives and its source) ·
**Accepted** (date, time, zone) · **Track** · **Alias** · **Model / effort** · **Where it went**.

| ID | Request | Accepted | Track | Alias | Model / effort | Where it went |
| --- | --- | --- | --- | --- | --- | --- |
| `R-2026-12-05` (time unknown) | Create the four mandated-but-absent artefacts — the SLSA level record, the capability matrix, the production-readiness tracker and this ledger — honestly, with measured facts, `UNKNOWN` where a fact cannot be established, and a tracked item for every gap. Roadmap item `CON-670`. (Relayed brief to a dispatch agent; the operator's own wording is not in this repository — **relayed, not verbatim**) | `2026-12-05`, time `UNKNOWN` (the dispatch time was not recorded; the measuring clock read `2026-12-05T09:23:34+01:00`, zone `Europe/Belgrade`) | `UNKNOWN` (no track recorded for the dispatch) | `UNKNOWN` (agent dispatch; the alias in force was not reported to the agent) | `UNKNOWN` model; effort `UNKNOWN` — the Agent-tool dispatch path could not set or report effort (§11.4.231(F.2)) | `CON-641`–`CON-650`; the four documents themselves |
| `R-2026-12-03-175939` | "write every such request down in durable form, as workable items of this repository, so the work can continue here without the consumer's conductor" — asked again after the 2026-11-25 row, per the backlog's own account | `2026-12-03T17:59:39` **MSK (Moscow, UTC+3)** — the id encodes local time in the consumer's zone | consumer conductor lane; this repository's intake (`CON-600`, `CON-601`–`CON-628`) | `UNKNOWN` | `UNKNOWN` | `docs/requests/constitution_requests.md` (Revision 1); items `CON-600`–`CON-628` |
| `R-2026-11-25-222334` | First request that consumer-side requests about this repository be recorded durably as items here (same backlog, cited as the earlier of the two) | `2026-11-25T22:23:34` **MSK (UTC+3)** | consumer conductor lane | `UNKNOWN` | `UNKNOWN` | `docs/requests/constitution_requests.md` |
| `R-2026-11-17-210500` (id approximate, see note) | "merge every open pull request as PROVISIONAL with findings filed, then cut" — one of the four relayed release answers recorded in the v73.4 waiver | `2026-11-17` about `21:05` **CET (UTC+1)** (the record says "about") | release vehicle (`CON-PENDINGrel2`) | `UNKNOWN` | `UNKNOWN` (relayed answers do not record the recipient's model) | `docs/operator_decisions/2026-11-18_waiver_v73.4.md` |
| `R-2026-11-17` (evening, time unknown) | Cut v73.4 PROVISIONAL from current `main`; an agent review comment with GO for the exact head is the pull-request gate (GitHub refuses an approval by the author); merge commits only; §11.4.40 retest listed as **owed** | `2026-11-17` evening, time `UNKNOWN` (`UNKNOWN` zone in the record; the operator's zone that week was CET per the neighbouring row) | release vehicle | `UNKNOWN` | `UNKNOWN` | same waiver record |
| `R-2026-11-16-235000` (id approximate) | "manual QA after the release" for v73.4 and, separately, the landing mode for the rest of the queue: **fast-forward push to every upstream, no pull requests**; pull-request mode applies after the release | `2026-11-16` about `23:50` **CET (UTC+1)** | release queue | `UNKNOWN` | `UNKNOWN` | `docs/operator_decisions/2026-11-16_release_landing.md` (`OPD-2026-11-16-PR-DELIVERY`) |
| `R-2026-11-11` | Thirteen decisions in one relayed answer set, including: review rounds continue until GO with every round past `R_max` 5 structural; the v73.4 release; and a §11.4.271 waiver for the agent-roster QA with authoriser `milosvasic` and a 30-day expiry | `2026-11-11T14:49:17Z` (record's own `Last modified`; **UTC**) | `UNKNOWN` | `UNKNOWN` | the **recorder** was a "lander subagent (Opus 5.5)" — the answering model is `UNKNOWN` | `docs/operator_decisions/2026-11-11_relayed_decisions.md`; items `CON-030`, `CON-033`, `CON-046`, `CON-146`…`CON-240` |
| `R-2026-10-26` | (a) every format-export decision delegated to one switch, default **off**, because exports were being produced and demanded inconsistently; (b) all work on `main`, recursively, for the root and every own-org submodule | `2026-10-26`, time `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | (a) `config/formats_export.conf` + `scripts/formats_export_lib.sh` (their headers name the order); (b) §11.4.288 |
| `R-2026-10-13` | Ship the HelixQA/Vision UI-QA mandate as **PROPOSED** with evidence pending rather than claiming it proven | `2026-10-13`, time `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | §11.4.278 status line |
| `R-2026-10-12-195857` | "We MUST ALWAYS HAVE QUICK VISIBLE RESUTLS!" — deliver flashable images as fast as possible, keep testing/fixing/polishing in parallel, track progress to full production readiness; every check deterministic, no bluff (verbatim, with the operator's own typos preserved in the anchor) | `2026-10-12T19:58:57` (the id encodes local time; **zone `UNKNOWN`** — the anchor quotes the id, not the zone) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | §11.4.230(E) (verbatim excerpt), `CON-`items of that round |
| `R-2026-10-09` | "As group by group of tasks from issues_01 gets done, we MUST create flashing image in the background, flash it to all available … devices … and perform LIVE testing … We MUST after each flashing image we build and deploy … regularly increase version or version code! Remember that once we get to 9 at some position we switch it to 0 and first left one we increse by one!" (verbatim) | `2026-10-09`, time `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | §11.4.235(E) |
| `R-2026-10-05` | "Make sure we never ever get to such extremely high never ending review rounds count! Determine exact causes …" — the 5–7 round review budget (verbatim; later tightened to 5 by the 2026-10-30 mandate) | `2026-10-05`, time `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | §11.4.276, §11.4.276(G) |
| `R-2026-10-04` | "If we do not have access to Opus model for some reason but only to Sonnet, we MUST USE what we have! … We MUST BE maximally efficient! Work MUST BE performed with all means we have at particular moment!" — the sanctioned Sonnet review fallback (verbatim) | `2026-10-04`, time `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | §11.4.209(A), §11.4.211(A), §11.4.231(E) |
| `R-2026-09-26` | "Main model to use is Sonet, reviews and other heavy stuff have to be done by Opus instead of Fable!!! Fix this permanently on all levels!" (verbatim, `CRITICAL`) — withdrew Fable from every role | `2026-09-26`, time `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | §11.4.209, §11.4.211, §11.4.231(A) |
| `R-2026-07-15-223759` | The earliest request in the consumer backlog that names this repository; content of the specific ask is `UNKNOWN` here (the backlog lists the id; its row text is in the consumer's ledger, not this repository) | `2026-07-15T22:37:59` **MSK (UTC+3)** (id-encoded) | `UNKNOWN` | `UNKNOWN` | `UNKNOWN` | `docs/requests/constitution_requests.md` row list only |

**Note on the two approximate ids.** `§11.4.54` requires a stable id per row. Rows marked *approximate*
have no id in any source; the form `R-<date>-<HHMMSS>` was minted here from the time the source states,
and is marked approximate so no reader mistakes it for a recorded capture. Every other id is copied
from its source verbatim. `UNKNOWN` never stands for "not checked" — for every `UNKNOWN` above, the
sources named in the row were read and do not contain the value.

## 3. What this ledger proves about the project

1. **The operator's words survive in the anchors, not in a ledger.** Fourteen rows could be
   reconstructed because a mandate was quoted verbatim into an anchor, a changelog or a decision
   record. That is a form of capture, but a lossy one: the 98 request-ids in
   `docs/requests/constitution_requests.md` are consumer-side ids, and most of the operator's prompts to
   this repository have no row anywhere.
2. **Every row's `track`, `alias`, `model` and `effort` is `UNKNOWN`.** The §11.4.182 label discipline
   and the §11.4.196 alias policy are well specified in the corpus, but for this repository's own
   operator intake there is no record of which stream took the work. That is the same systematic
   absence `CON-645` records.
3. **The times are mostly date-only.** Nine of fourteen rows have no time-of-day anywhere in the
   sources, and only three carry an explicit zone (MSK ×3, CET ×2, Z ×2 across the set). §11.4.208
   requires the zone to be explicit *on the row*; it is explicit here because it was explicit in the
   source, and it says `UNKNOWN` where the source was silent.

## 4. Append protocol (for the next row)

Add a row at the **top** of §2, never rewrite an existing row, and fill it in this order of preference:

1. **Content** — the operator prompt verbatim if captured; otherwise the relayed meaning marked
   **relayed, not verbatim**; otherwise a faithful summary plus the source pointer.
2. **Accepted** — ISO date, time, and an **explicit zone** every time. If any part is unrecorded, write
   `time UNKNOWN` / `zone UNKNOWN` for that part. A date-only source yields `time UNKNOWN`, never a
   guessed time.
3. **Track** — the track id/name that processed it, or `UNKNOWN`.
4. **Alias** — the alias in force (§11.4.196), or `UNKNOWN`.
5. **Model / effort** — the model actually reported by the dispatch path and the effort if the path can
   set it (§11.4.231(F.2)); `UNKNOWN` otherwise, never a recollection.
6. **Where it went** — the item ids and the documents the request landed in.

**When `CON-645` lands**, rows 2–5 are populated mechanically at capture time by a `UserPromptSubmit`
hook and this manual protocol becomes the fallback for back-fill only. Until then, the manual step is
the only capture there is — and a manual step is exactly what §11.4.210 forbids as the primary
mechanism, which is why the item exists. `[VERIFIED]`
