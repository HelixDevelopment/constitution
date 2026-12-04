# Release pipeline — eight phases and the publish fan-out

**Revision:** 1
**Last modified:** 2026-12-04T19:52:34Z

| Field | Value |
|---|---|
| Status | draft |
| Scope | The executed release pipeline: the eight phases of `scripts/release/release_all.sh`, every abort and skip edge between them, the ten platform publishers and what each one actually proves, and the final verdict/exit-code tree. |
| Authority | Documentation only; no new anchor. §11.4.258 (the four diagram classes) governs; the release *state* vocabulary and the id lattice are drawn in [lifecycles.md](lifecycles.md) §4 and are not repeated here. |
| Grounding | Every phase, edge and exit code below was read from `scripts/release/release_all.sh` on 2026-12-04, cited by line. Where a behaviour is surprising it is stated as measured, not inferred. |

## How to read this document

[lifecycles.md](lifecycles.md) §4 draws the release **states** (`candidate` →
`hardening-in-background` → `closed-out`) and the **id lattice** (`-dev-` groups, decimal carry). This
document draws what that one collapses into a single box: the eight phases a release actually *executes*,
the edges that skip them, the edges that abort them, and the seven-limb publish fan-out in phase 7.

The distinction matters because the two halves fail differently. A wrong id makes two artifacts share one
identity; a skipped phase makes a release claim a gate it never ran.

---

## 1. The eight phases, with every skip and abort edge

`release_all.sh` logs exactly eight phases (`release_all.sh:304, 792, 796, 819, 893, 914, 938, 973, 1034`).
Two of them are reachable in `--publish-only` mode, six are not, and four arrows leave the pipeline
entirely. All four aborts fire before the tag except one, and that one is the only point at which the
repository can end up tagged-but-not-delivered.

```mermaid
flowchart TD
    S["start: release_all.sh"] --> P1["1/8 PREFLIGHT<br/>:304<br/>resolve current tag, next tag, release tag, class,<br/>enumerate targets from config or git remotes,<br/>count a target usable only if its token variable is set<br/>(codecommit also needs the aws CLI)<br/>:304-336"]
    P1 --> N1{{"no tag matches the prefix,<br/>or a -dev- group is not dotted digits,<br/>or --publish-only names no existing tag"}}
    N1 -->|yes| X2["die 2 — refusing to guess a version<br/>:155, :164, :167, :193"]
    N1 -->|no| PO{"--publish-only?"}
    PO -->|yes| C1["consent prompt (same prompt as a full release)<br/>:659-662"]
    PO -->|no| C2["consent prompt, read from /dev/tty so a piped stdin works<br/>:345-378, :794"]

    C2 -->|"answered no"| X1["die 1 — aborted by the operator,<br/>nothing was changed  :377"]
    C2 -->|"no answer"| X2b["die 2 — no answer on the prompt,<br/>nothing was changed  :376"]
    C2 -->|yes| P2["2/8 COMMIT pending work  :796<br/>stage everything, but FIRST refuse<br/>forbidden artefacts: .env, keys, node_modules,<br/>build output, logs  :803-812"]

    P2 -->|"a forbidden artefact is staged"| X1b["die 1 — refusing to commit/publish<br/>forbidden artefacts (§11.4.30)  :807"]
    P2 --> P3["3/8 PREPARE release artefacts  :819<br/>promote the CHANGELOG entry, bump doc revisions,<br/>regenerate trackers then summaries, README doc links,<br/>suite manifest + guide census, ONE final export pass,<br/>docs/changelogs/&lt;tag&gt;.md, badges LAST  :826-891"]

    P3 --> P4["4/8 VALIDATE  :893<br/>badges --check, suite manifest --verify,<br/>and only with --with-retest the heavy retest"]
    P4 -->|"any leg failed"| X3["die 1 — validation failed,<br/>refusing to tag  :909"]
    P4 --> P5["5/8 COMMIT + PUSH the prepared release  :914<br/>push_all_upstreams.sh --apply  :920-926"]
    P5 -->|"the push helper fails"| X4["die 1 — a release whose commits are<br/>not on every upstream is not released<br/>(§11.4.299)  :925"]
    P5 -->|"helper absent: git push --all, and it fails"| W1["PUSH_INCOMPLETE=1 — the run continues<br/>to tag and publish  :932"]
    P5 --> P6["6/8 TAG  :938<br/>tag_and_release.sh pushes the tag to one<br/>remote per distinct push URL  :942-963"]

    P6 -->|"tree dirty and no --allow-dirty"| X5["die 1 — tree is dirty at tag time  :940"]
    P6 -->|"tagger absent: git tag + push origin,<br/>and the push fails"| W1
    P6 --> P7["7/8 PUBLISH platform releases  :973<br/>one branch per target, seven publisher functions"]
    P7 --> P8["8/8 HANDOVER  :1034<br/>open the next cycle in the CHANGELOG,<br/>commit the evidence report, push every upstream  :1036-1054"]
    C1 --> P7

    P8 --> V{"final verdict tree<br/>:1060-1081"}
    W1 --> V
    V -->|"nfail=0, PUSH_INCOMPLETE=0,<br/>npass=0 and nskip&gt;0"| R2["RELEASE COMPLETE — tagged and pushed<br/>NOTHING PUBLISHED — n skip(s)<br/>exit 0  :1067-1071"]
    V -->|"nfail=0, PUSH_INCOMPLETE=0"| R1["RELEASE COMPLETE  exit 0  :1072"]
    V -->|"PUSH_INCOMPLETE=1"| R3["RELEASE PARTIAL — tagged locally,<br/>NOT on every upstream (§11.4.299)<br/>exit 1  :1076-1078"]
    V -->|"nfail&gt;0"| R4["RELEASE PARTIAL — tagged and pushed,<br/>n platform(s) failed<br/>exit 1  :1080-1081"]

    classDef stop fill:#fdd,stroke:#900,color:#000
    classDef warn fill:#ffd,stroke:#a80,color:#000
    class X1,X2,X2b,X1b,X3,X4,X5 stop
    class W1,R3,R4 warn
```

Two behaviours in that graph are easy to misread, so they are stated explicitly:

- **A dry run validates nothing.** Phase 4 is wrapped in `if [ "$DO_IT" -eq 1 ]`
  (`release_all.sh:894-910`); with `DO_IT=0` the badges/manifest/retest legs are not executed and the
  dry-run branch merely prints what it *would* run (`:910`). A dry run therefore reports the id it would
  mint and the targets it would publish to — it says nothing about whether the gates would pass.
- **Phase 7 runs even in `--publish-only`.** The publish block at `:974-992` is outside the
  `if [ "$PUBLISH_ONLY" -eq 1 ] … else … fi` that guards phases 2–6 (`:790-971`), which is what makes
  re-publishing an existing tag possible without a second commit or a second tag.

### Source of truth

| What | Where |
|---|---|
| Phase banners, in execution order | `release_all.sh:304, 792, 796, 819, 893, 914, 938, 973, 1032/1034` |
| Version derivation refuses rather than guesses | `:155` (no tag matches the prefix), `:164` (release half not digits), `:167` (`-dev-` group not dotted digits), `:187` (cannot compute) |
| `--publish-only` requires an existing tag | `:190-194` (`die 2` at `:193`) |
| Reusing a version is refused | `:197` (`die 1 "tag $TAG already exists — refusing to reuse a version (§11.4.151)"`) |
| Consent: `--yes` pre-grants it; a dry run never prompts; no terminal is a named failure, not a silent abort | `:345-378` (`:346`, `:347`, `:372`, `:376`, `:377`) |
| Phase 2 inspects the staged set before committing it | `:797-813` |
| Forbidden-artefact class refused at commit | `:805-807` |
| Phase 3 step order (mutating doc writers before the single export pass, badges last) | `:826-891`; the reason is recorded at `:849-853` — badges written before exports published a stale `twins` row that made the tagger refuse |
| Phase 4 legs and the refusal | `:893-910`, `die` at `:909` |
| Phase 5 push, hard failure, and the softer fallback | `:920-933` |
| Phase 6 tag-time guards and the tagger | `:938-968` |
| Phase 7 dispatch table | `:973-992` |
| Phase 8 handover and its push | `:1034-1056` |
| Evidence report written **before** the handover commit | `$REPORT` at `:999`, body `:1001-1020`, publish-only commit `:1022-1027`, full-run commit `:1045-1050` |
| Final verdict tree and exit codes | `:1062-1081` |

Phase 3 and phase 4 are the two that are *conditional on the project, not on this repository*: each step
is gated on the script existing (`if [ -f … ]`, `if [ -x … ]`), which is the §11.4.96 latent-binding
pattern — a consuming project without the tooling skips those steps instead of failing.

---

## 2. The publish fan-out: ten platforms, three different definitions of "published"

Phase 7 walks the target table and calls one of seven publisher functions
(`release_all.sh:974-989`). The seven functions serve ten platform names because `codeberg` and `m3w`
share the Gitea-family publisher (`:981-982`). The important, non-obvious fact is that **"published" does
not mean "a release object exists" on all ten**: three of the providers have no release object at all and
the publisher verifies the *tag* instead, and says so in its own PASS text.

```mermaid
flowchart LR
    T["target row<br/>platform / base / slot / token var"] --> W{"token variable present?"}
    W -->|no| SK["SKIP — token variable absent<br/>:446, :492, :524, :569, :613, :678, :709, :764"]
    W -->|yes| F{"platform"}

    F -->|github| GH["gh release create, then REST POST<br/>fallback on any gh failure  :441-486"]
    F -->|gitlab| GL["POST /api/v4/projects/&lt;enc&gt;/releases<br/>:487-519"]
    F -->|codeberg, m3w| GT["POST /api/v1/repos/…/releases<br/>Gitea family  :520-555"]
    F -->|gitflic| GF["POST /project/…/release<br/>title capped, 8000-byte body  :556-602"]
    F -->|gitverse| GV["probe GET releases/tags/&lt;tag&gt; FIRST,<br/>then POST with the mandatory media type  :603-668"]
    F -->|gitee| GE["POST …/releases?access_token=<br/>token in the QUERY, not a header  :758-789"]
    F -->|bitbucket| BB["no release object exists:<br/>GET refs/tags/&lt;tag&gt; must be 200,<br/>then attach the notes as a download  :669-699"]
    F -->|azuredevops| AZ["no release object exists:<br/>GET the refs filtered to tags/&lt;tag&gt;  :700-730"]
    F -->|codecommit| CC["no release object exists:<br/>aws codecommit list-tags-for-resource  :731-757"]

    GH --> R{"HTTP or CLI answer"}
    GL --> R
    GT --> R
    GF --> R
    GV --> R
    GE --> R
    R -->|"200/201"| PASS["PASS"]
    R -->|"already exists<br/>(422 / 409 / 400 duplicate)"| SKIP["SKIP — idempotent re-run,<br/>not a failure"]
    R -->|"401 / 403"| FAIL["FAIL — token rejected"]
    R -->|"anything else"| FAIL
    BB --> PASS2["PASS — 'tag present',<br/>stated as such"]
    AZ --> PASS2
    CC --> PASS2
```

The three tag-only providers are the ones a reader is most likely to mis-credit. `bitbucket` reports
`PASS "tag present (Bitbucket has no release objects; tag verified)"` (`:679`) and `404` is a **FAIL**
with the cause named — "the git push did not land" (`:680`). `azuredevops` reports `PASS "tag present
(Azure Repos has no release objects; tag verified)"` (`:715`). `codecommit` reports the same shape through
the AWS CLI (`:747`) and SKIPs with the tooling reason when `aws` is absent (`:734`). None of the three
creates a release object, and none claims to.

`rec()` (`:380-384`) is the single recording point: every publisher appends `(platform:slot, STATUS,
detail)` to two parallel arrays, which is what the evidence report counts at `:1000-1007` and what the
final verdict branches on.

### Source of truth

| What | Where |
|---|---|
| `rec` — one `PASS` / `SKIP` / `FAIL` line per target, kept in two arrays | `:380-384` |
| Targets come from config rows or the git remotes; an unmappable remote is reported, not dropped | `:210-282` |
| A target is "usable" only with its token variable set; codecommit needs `aws` | `:314-329` |
| github: `gh` first, REST fallback on any `gh` failure, `422/409 already_exists` ⇒ SKIP | `:441-486` |
| gitlab: REST only (no `glab` leg is needed), `409` and a duplicate `400` ⇒ SKIP | `:487-519` |
| gitea family: one function for two platform names; a malformed token variable NAME is a SKIP, not a crash | `:520-555`, dispatch `:981-982` |
| gitflic: `Authorization: token`, no `/api/v1`, title capped at 48 chars, body capped at 8000 bytes; a `500` on a missing field is *not* read as a duplicate | `:556-602` |
| gitverse: mandatory `Accept: application/vnd.gitverse.object+json;version=1`; a `422 "Request body must not be empty"` is the duplicate-tag signature and is re-probed before being classified | `:603-668` |
| gitee: token as a query parameter, body capped at 60000 bytes | `:758-789` |
| bitbucket / azuredevops / codecommit: tag verification, PASS text says so | `:669-699`, `:700-730`, `:731-757` |
| Notes body: generated from git history, then two fallbacks, then a refusal on empty or placeholder | `:385-439` (`die` at `:426`) |
| Notes truncated rather than failed on an oversized body | `:430-436` |
| Release class reaches the payload as `prerelease` | `:75`, `:88` (`CLASS` default `prerelease`, `--production` for `release`) |

### The gate-to-release seam this phase does *not* close

Phase 7 publishes a tag whose phase 4 validated badges, the suite manifest and — only under
`--with-retest` — the heavy retest. It does **not** read a verdict store, so a platform release can be
created for a tag whose §11.4.135 verdict coverage was never checked. That is the same measured gap
[lifecycles.md](lifecycles.md) §5 records at the tag seam, seen from the publish side; the gate that would
close it (`CM-RELEASE-VERDICT-COVERAGE`) is a registered deferral, not code.

---

## 3. What is refused

The load-bearing part of this pipeline is the set of things it will not do.

- **It will not guess a version.** A tag whose release half is not dotted digits, or whose `-dev-` group is
  not dotted digits, is refused rather than normalised (`:164`, `:167`). Normalising would silently rename
  a `-dev-` counter and break the §11.4.230(F.1) continuity.
- **It will not reuse a version.** `:197` refuses an existing tag before any write. This is the refusal
  that matters most: a reused tag makes two artifacts share one identity and invalidates every verdict
  recorded against the earlier one.
- **It will not commit or publish a forbidden artefact.** `.env`, private keys, `node_modules`, build
  output and logs abort the release at phase 2 (`:807`), before the tree is pushed to every upstream and
  published.
- **It will not tag after a failed validation leg** (`:909`), including the heavy retest when asked for.
- **It will not tag a dirty tree** unless `--allow-dirty` (`:940`).
- **It will not report a partial delivery as complete.** A push failure inside the helper is a hard `die`
  (`:925`); a push failure on the fallback path, or a tag that was created but not pushed, sets
  `PUSH_INCOMPLETE` and the run ends `RELEASE PARTIAL`, exit 1 (`:932`, `:965`, `:1076-1078`).
- **It will not count a skip as a success.** When every configured target was skipped for lack of a
  credential, the verdict says `RELEASE COMPLETE` for the tag *and* `NOTHING PUBLISHED` in the same breath
  (`:1067-1071`), and phase 1 warned about exactly that before doing anything (`:330-333`).
- **It will not publish a blank release body** (`:432`).

**The failure that fails most dangerously** is the one the exit codes make visible but the pipeline cannot
prevent: `PUSH_INCOMPLETE` is set and the run *continues* to tag and publish (`:932`, `:965`). The tag then
exists locally and on whichever upstream answered, while the platform releases it created are real and
public. The final verdict does report `RELEASE PARTIAL` and exits 1, but only after the public artefacts
exist — which is why §11.4.299 puts the read-back in `push_all_upstreams.sh` before the tag, and why the
hard `die` at `:925` is the path that is actually taken whenever the helper is present.

---

## Rendering verification

- Both blocks were rendered with **`mmdc` (mermaid-cli)** on this host, one block per file, so the syntax
  is proven to parse and produce an SVG rather than asserted to.
- Not verified: how GitHub, GitLab or the repository's own Pandoc-based renderer displays these blocks.
  `UNCONFIRMED` for those targets — only `mmdc` was executed.

```text
blocks extracted: 2
b1: 39 lines, opener='flowchart TD'   -> RENDER OK (56 KB svg)
b2: 28 lines, opener='flowchart LR'   -> RENDER OK (44 KB svg)
```

---

## What is deliberately not drawn here

- **The release *state* record** (`candidate` / `hardening-in-background` / `closed-out`) and the id
  lattice with its decimal carry: [lifecycles.md](lifecycles.md) §4, whose measurement stands — no file in
  this tree computes that state.
- **`tag_and_release.sh`'s own atomics** (how one tag is pushed to one remote per distinct push URL,
  `release_all.sh:944-958`): that is a separate script with its own behaviour; only its call site and its
  refusal semantics are drawn here.
- **The data-flow view of a release** (source → tag → published release, and where the evidence report
  lives): [data_flow.md](data_flow.md) §4.
- **The gate → evidence → release sequence**: [lifecycles.md](lifecycles.md) §5.
