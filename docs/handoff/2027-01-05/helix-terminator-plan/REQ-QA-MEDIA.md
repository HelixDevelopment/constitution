# REQ-QA-MEDIA — exhaustive screenshots + full-length video of all clients and flows

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Date: 2026-12-31. Status: DRAFT, documentation only (no code, no builds, no scans). Placeholder ids only (never mint CON ids).

## 1. Requirement (verbatim, typos kept)
BACKGROUND :: CRITICAL, 2026-12-31 20:30 CET: "For Helix Terminator ince it is done fully during full Helix QA test sessions we MUST OBTAIN exhaustove screenshots of all clients and all existing flows with full length video recordings! Make sure we have documented in main README exact location of such materials and have them fully incorporated jnto any existing documentation and matwrials and fully referwnced and embedded!"

## 2. Clients in scope (from PLAN.md / OPEN-QUESTIONS.md; list UNCONFIRMED until the operator answers OPEN-QUESTIONS #2)
Server stack (admin/API surfaces if any UI or CLI is exposed) and the Flutter clients: Android, iOS, desktop, web. Each client is a separate media subject; one client's media never stands for another's.

## 3. Derived testable requirements
- R1 Screenshots: one per client x screen x state (loading/empty/error/populated) x {light, dark} (§11.4.158, §11.4.219 catalogue, §11.4.162).
- R2 Video: one full-length recording per flow per client, start to end of the flow, no cuts (§11.4.158/.159/.160); window-scoped recording per run (§11.4.154/.159), not a whole-device rolling blob.
- R3 Source: recorded during full Helix QA sessions (§11.4.278) against the real artifact on a real target (§11.4.289); emulators or hosted simulations are labelled as such and never stand in for a real-device claim.
- R4 Per-frame evidence: every screenshot and video segment has a sha256, capture timestamp, client, build/artifact fingerprint read from the target, device identity, theme, flow id, and the verdict that cites it (§11.4.262).
- R5 Vision validation: frames read by a Vision model with a fresh `llmctl require-validated <profile>` PASS under strict mode, model identity recorded (§11.4.277, §11.4.278(L)); expected-content spec written before the run.
- R6 Redaction: no credential, token, key, personal data or private host visible in any frame; OCR/vision redaction check before storage; typing is seen-then-verified, never blind (§11.4.10, §11.4.193, §11.4.303).
- R7 Naming: project-prefixed, deterministic filenames (§11.4.155), for example `helix_terminator-<client>-<flow>-<screen>-<state>-<theme>-<build>.png|mp4`, lowercase snake/kebab (§11.4.29).
- R8 Coverage: every entry of the screen-and-flow catalogue (§11.4.278(B)) has media, or a recorded non-PASS reason from the closed set (`topology_unsupported`, `operator_attended`, `structurally_impossible`, `waived`); a gap is listed, never silent.
- R9 Determinism: capture procedure scripted and repeatable (N>=3 identical flow results per §11.4.50; media may differ in pixels, verdicts may not).

## 4. Storage layout and location (PROPOSAL, honest trade-offs)
Large media must not bloat the main repository (§11.4.30: no versioned build artifacts; history is permanent and never rewritten, §11.4.113).
- Proposed layout: `docs/qa/media/<release>/<client>/<flow>/` holding only a tracked MANIFEST (`manifest.tsv` or JSON: path, sha256, size, client, flow, screen, state, theme, build fingerprint, device id, verdict ref, capture time) plus small poster thumbnails; the heavy files live in the media store.
- Option A, Git LFS in a dedicated own-org media submodule (e.g. `helix_terminator_qa_media`): versioned, pointer-based; cost: LFS quota/bandwidth on the host, extra clone setup, all upstreams must support LFS (UNCONFIRMED per upstream).
- Option B, external object store/file server with the tracked manifest as the contract: no repo bloat; cost: availability and retention are outside git, links can rot, needs its own backup (§9.2).
- Option C, plain tracked files in a dedicated media submodule: simplest, works on every upstream; cost: permanent history growth (videos are large), clones slow, history cannot be shrunk without a force-rewrite which is forbidden.
- Recommendation: B or A with the manifest tracked in the main repo; C only for small thumbnails. Sizes are not measured here (no scans this pass): size per release UNKNOWN until the first capture run.
- Private data: recordings may show private content, so the store must be read back private where the content is not scrubbed (§11.4.303 read-back), public otherwise.

## 5. Main README and documentation embedding
- Main README gets a "QA media" section (near the top navigation, §11.4.212) with the exact location(s): manifest path, media store URL/path, naming scheme, release index, and how to regenerate. Reachability from README to every media index is mandatory.
- Embedding: manuals, guides, FAQ, Status docs and screen catalogues embed the relevant screenshots inline (relative link to the stored file or its poster) and link the full video; every embed cites the manifest row. Exports (md/html/pdf/docx, §11.4.65/.168) must render the images (PDF/DOCX embed images; video appears as poster plus link). Diagrams stay per §11.4.258.
- Docs Chain (§11.4.106): a new capture run regenerates the index and README section; stale links are a refusal at commit.

## 6. Manifest gate ideas (recommended, not shipped)
- every flow in the catalogue has media or an honest non-PASS reason;
- every embedded or linked media path resolves (store reachable, file present);
- sha256 and size match the manifest; manifest rows unique;
- media fingerprint matches the tested build fingerprint;
- redaction scan clean; vision verdict record present and fresh for every frame;
- README section present and lists the current locations; paired mutations (delete a file, alter a byte, drop a flow, break a link: each must FAIL; golden-FALSE: complete set passes).

## 7. Regeneration and retention
- Regeneration: one scripted command per client runs the HelixQA bank, records window-scoped video, extracts screenshots from the same run, writes the manifest, runs redaction and vision validation, then regenerates the doc embeds. Any change to a screen or flow invalidates only its own media.
- Retention (proposal, operator to decide): keep full media for every released tag and the latest build per client; older non-release builds may be pruned from the store while their manifest rows remain with state `pruned`, never silently deleted (§9.2, §11.4.122).

## 8. Proposed placeholder items (never CON ids)
CON-PENDING-T-QAMEDIA-1 capture procedure and file naming; -2 per-client screenshot matrix; -3 per-flow full-length video; -4 manifest format and gates; -5 storage decision and setup; -6 README section and doc embeds; -7 redaction and privacy review; -8 vision validation record wiring; -9 regeneration command per client; -10 retention policy.

## 9. Open operator decisions
1. Storage location and mechanism: LFS submodule, external store, or plain submodule (section 4).
2. Retention window and what may be pruned.
3. Which real devices/emulators count per client (feeds §11.4.298 and the device matrix).
4. Privacy review of recordings before publication; public vs private store.
5. Whether media of the server stack's CLI/admin surfaces is in scope.
6. Confirmation of the client list (OPEN-QUESTIONS #2).
