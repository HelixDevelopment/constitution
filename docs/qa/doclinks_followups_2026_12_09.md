# Doc-links vehicle: follow-ups to file (review rounds 1 to 4)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-09 |
| Last modified | 2026-12-17T00:13:04Z |
| Status | active |

These are findings from the independent reviews of the doc-links vehicle (CM-DIR-INDEX-LISTS-EVERY-DOC,
§11.4.212). The vehicle does not fix them. Each one needs its own tracked item, filed through the
workable-items engine (§11.4.202, §11.4.302). No ids are allocated here: the engine assigns them.

**Why none is filed yet (named blocker).** The id allocator these items need has not landed on `main`. Until it does, no item can get a stable id, so the
vehicle's commits keep the trailer `Roadmap-Item: UNFILED - owed` and every entry below stays owed.
Each entry is written so it can be filed as-is once the allocator exists.

## FU-1 (review round 2, N7): 15 documents whose fenced block never closes

- **Scope.** 15 fences never close. In 14 of the documents the fence is "closed" by a line that
  carries an info string, such as ` ```bash `. Under CommonMark, and on GitHub, such a line does not
  close the fence. In 1 document (`docs/scripts/sync_wizard_ui_block.md`, fence at line 57) there is no
  closing line at all. In every case everything after the opening line renders as code, and any link
  there is not a link.
- **Measurement.** On the tree of this vehicle, the review's `unclosed.py` instrument lists these
  documents (open line, then links swallowed after it):

| Document | Fence opens at line | Links after |
| --- | --- | --- |
| `docs/multi_subscription/EXTENSION_OWNERSHIP.md` | 39 | 1 |
| `docs/scripts/retrieval_bench.md` | 44 | 0 |
| `docs/scripts/host_guard.md` | 67 | 0 |
| `docs/scripts/fc_entry.md` | 56 | 0 |
| `docs/scripts/sync_wizard_ui_block.md` | 57 | 0 |
| `docs/qa/codegraph_lumen_2026-12-05/README.md` | 127 | 0 |
| `docs/qa/codegraph_lumen_2026-12-05/APPLY.md` | 25 | 0 |
| `docs/qa/con034_con036_con047_con066_2026_12_06/CON-066.md` | 22 | 0 |
| `docs/mission/v77/SPEC002_READY.md` | 21 | 0 |
| `docs/mission/v77/RISKS_NEW.md` | 27 | 0 |
| `docs/mission/v77/UNBUILT_PROMISES.md` | 39 | 0 |
| `docs/mission/v77/FORGOTTEN.md` | 63 | 0 |
| `docs/mission/v77/TEST_COVERAGE.md` | 18 | 0 |
| `docs/mission/v77/SPECKIT_STATE.md` | 34 | 0 |
| `docs/mission/v77/LLM_CATALOG_STATE.md` | 42 | 0 |

- **Cause.** The reviewer attributes it to commit `10c6110a`, "polish: fence language … (MD040)", which
  added the info string to the closing line as well as the opening one. That attribution is
  UNCONFIRMED by this vehicle.
- **Effect today.** The gate reads these documents as CommonMark does, so a link inside a swallowed
  region does not count. One real link is affected: `msub-identity-defect.md` in
  `EXTENSION_OWNERSHIP.md`.
- **Acceptance.**
  - Each closing line is a bare fence.
  - A guard refuses a fence-closing line that carries an info string.
  - The instrument reports 0.

## FU-2 (review round 2, N8): the vehicle has no Roadmap item

- The commits carry `Roadmap-Item: UNFILED - owed`, which is not an item id (§11.4.293(A)).
- CON-653 is the git-env census and does not fit.
- **Acceptance.** An item is filed for "CM-DIR-INDEX-LISTS-EVERY-DOC gate and directory-index orphan
  links (§11.4.212)", and the landing names its id.

## FU-3 (review round 2, N10): `--quiet` together with BLIND

- **Status.** Closed in this vehicle by case Y4, which kills reviewer mutant RM13.
- **Why it is still listed.** So that its closure is recorded. No item is needed unless the review
  disagrees.

## FU-4 (round 1 and 2 hand-backs): the entrypoint gate still has its own link reader

- **Scope.** `scripts/gates/cm_readme_doc_entrypoint_complete.sh` strips fenced code only. It does not
  use `scripts/lib/md_links.py`, so the forms that library handles are read differently by the two
  gates: comments, code spans, titles, reference links, percent-encoding and data-href.
- **Acceptance.** The entrypoint gate reads links through the shared library, with its paired mutation
  test extended.

## FU-5 (round 2 hand-back): sweep row CM-ZERO-FINDINGS-SWEEP-SELFTEST has no paired test

- **Scope.** On `main`, the row in `config/constitution_rules_sweep.tsv` has paired_test `-`. The
  sweep's CONST-035 anti-bluff check therefore fails. The failure predates this vehicle.
- **Acceptance.** The row names a real paired mutation test, and CONST-035 passes.

## FU-6 (round 1 and 2): link forms the shared reader does not read (closed in round 4)

- **Scope.** Indented (4-space) code blocks are not stripped. A destination containing a balanced
  `(...)` pair is not read. A reference definition with its destination on the next line is not read.
- **Measurement.** The review's census (2026-12-09) found 0 real instances of each, and each zero is
  backed by a control needle.
- **Acceptance.** The forms are read, or a guard refuses them in `docs/`.
- **Status (round 4).** Closed in this vehicle. The round-4 reader (`scripts/lib/md_links.py`, one
  left-to-right pass in CommonMark block and inline order) reads all three forms. Cases
  `c01_indented_code` and `n12_tab_indented_code` (indented code), `c30_paren_dest` and
  `n20_dest_nested_parens` (balanced parentheses) and `c10_refdef_title` (its `[r3]` definition has the
  destination on the next line) in
  `scripts/lib/test_md_links_differential.py` pin each one against pandoc 3.11 `-f gfm`.

## FU-7 (round 3): `--ratchet` erases the baseline file's history comments

- **Scope.** `scripts/gates/cm_readme_doc_entrypoint_complete.sh --ratchet` rewrites the baseline file
  with three fixed comment lines and the new value. Every dated history comment is dropped. On
  2026-12-09 it dropped the 2026-12-07 "207 -> 18" note, which this vehicle restored by hand.
- **Acceptance.** The ratchet keeps the existing comment lines, appends a dated line, and a test
  covers it.
- **Status (round 4).** Fixed in this vehicle. The writer now keeps every comment and blank line,
  drops only the old value line, appends `# <date>: ratchet <old> -> <new> (--ratchet)` and the new
  value, and replaces the file through a temporary file. Case T6 of
  `scripts/gates/cm_readme_doc_entrypoint_complete_mutation_test.sh` covers it: it failed on the old
  writer ("ratchet dropped the first history comment", rc=1) and passes on the new one, twice with
  identical output.

## F8 (round 3): CM-README-DOC-ENTRYPOINT-COMPLETE is too slow for the sweep

- **Scope.** The gate is registered as too slow for the rules sweep in
  `config/constitution_rules_sweep_unregistered.tsv` (line 110), so nothing runs it on a schedule. On
  the base of this vehicle it failed (61 found against a baseline of 18) and nobody noticed.
- **Acceptance.** Either the gate runs on a declared schedule and its result is read, or it is made fast
  enough for the sweep (for example by reading links through `scripts/lib/md_links.py`, which is FU-4)
  and its row moves into the registered sweep.

## Round 4 convergence assessment (§11.4.276(E))

- **Class.** Rounds 2 and 3 each found link forms the reader read differently from CommonMark, and each
  round fixed the reported instances one at a time. The class is "reader rules that diverge from
  CommonMark and GFM".
- **Structural change.** Round 4 replaced the reader instead of adding rules. It is one left-to-right
  pass: block structure first (containers, fences, HTML blocks, indented code, paragraphs), then
  reference definitions, then one inline pass (escapes, code spans, autolinks, raw HTML, the bracket
  stack). A fence inside an HTML comment (F3) falls out of the order and needs no rule of its own.
- **Ground truth.** A differential case set (`scripts/lib/test_md_links_differential.py`, 81 cases)
  stores the link set pandoc 3.11 `-f gfm` and markdown-it-py 3.0.0 produce for each case, checks the
  reader against the stored sets every run, and re-renders with both tools when they are installed
  (it prints `REFERENCE-SKIP` when they are not, never a pass from a stub).
- **Class enumeration.** All 16 F4 divergence classes map to cases. 15 are read as pandoc reads them.
  One (L1, an HTML comment that never closes) is a known limit, pinned by its own case so a change in
  behaviour is seen.
- **Reviewer mutants.** V1 to V12 are in the gate's mutation test: V5, V6, V8 and V12 verbatim, the
  others re-expressed because the code they edited was replaced. Each is killed by a named case.
- **Honest limit.** The new reader was written before the differential test, so this round does not
  show test-first order. The RED was captured afterwards, on the old reader at the vehicle's base: 35 of
  the differential cases fail there.

## Merge review (head 8f66fe33): owed items

The second review of the merge of `main` into the vehicle returned GO-with-follow-ups on head
`8f66fe33`. The entries below are its findings. Each one is owed and has no item id, for the blocker
named above. F4, F5 and F8 here are the merge review's numbers, carried over from its first round; F8
here is not the "F8 (round 3)" entry above. Line numbers are those at `8f66fe33`.

## Merge review F4: code paths the tests never exercise

- **Severity.** minor. **finding_layer.** test-instrumentation.
- **Location.** `scripts/lib/md_links.py` and `scripts/gates/cm_dir_index_lists_every_doc.sh`, as below.
- **Reproduction.** Apply one mutation to a copy of the gate and run its mutation test with
  `--cases-only --gate <copy>`. Each of these mutants survives:

| Mutant | Location | Change | Effect |
| --- | --- | --- | --- |
| A | `md_links.py:695` | `links.extend(_html_hrefs(raw))` becomes `pass` | hrefs inside HTML blocks are dropped |
| B | `md_links.py:198` | `k == "href"` becomes `k.endswith("href")` | `data-href` becomes a link (false PASS) |
| C | `md_links.py:713` | `if kind not in kinds` becomes `if True` | `strip_carriers` blanks every span kind |
| E | `md_links.py`, scheme check | check dropped | caught only by the self-test |
| K | `md_links.py:255` | a `---x` line also closes front matter | |
| L | gate line 59 | the claim regex accepts an indented claim | |
| O | `md_links.py:558` | `if not label.strip():` becomes `if not label:` | `[ ]: x.md` defines a link |

- **Note.** A, B and O were re-run on `8f66fe33` and still survive. The live gate is unaffected
  (PASS 18 0).

## Merge review F5: `$…$` math is not treated as a carrier

- **Severity.** minor. **finding_layer.** source-defect (false-PASS direction).
- **Location.** `scripts/lib/md_links.py`; the case is not among limits L1 to L8.
- **Reproduction.** `$a [x](x.md) b$`: the reader returns `[x.md]`, pandoc 3.11 `-f gfm` returns `[]`
  (it applies `tex_math_dollars`), markdown-it returns a link.
- **Effect today.** One junk link at `docs/prompts/setup/followups/01_verify_incorporation.md:38`, with
  no gate effect.

## Merge review F8: the ratchet write is not robust

- **Severity.** nit to minor. **finding_layer.** process-doc / robustness.
- **Location.** `scripts/gates/cm_readme_doc_entrypoint_complete.sh:256-264`.
- **Reproduction (by reading the code).**
  - `{ awk …; printf; printf; } > tmp && mv -f` tests only the status of the last `printf`, so a failed
    `awk` loses the history comments and the file is still replaced.
  - `mv -f` replaces a symlinked baseline with a regular file and drops its mode.
  - "baseline lowered" is printed and `base=` is set even when the write or the `mv` fails. The verdict
    is unaffected, but the output claims a ratchet that did not happen.

## Merge review R2-1: front-matter links that pandoc hides are read

- **Severity.** minor. **finding_layer.** source-defect (false-PASS direction, fail-open).
- **Location.** `scripts/lib/md_links.py`, `_fm_value_ok` and `_FM_KEY`.
- **Reproduction.** A valid front-matter mapping that holds `c: "[a](a.md)"` plus one of these shapes:
  the reader returns `[a.md]`, `pandoc -f gfm` returns `[]`.

| Shape | Example line |
| --- | --- |
| alias | `b: *x` |
| anchored key | `&a k: v` |
| tagged key | `!!str k: v` |
| complex key | `? k` followed by `: "[a](a.md)"` |

- **Cause.** `_fm_value_ok` returns False for a value starting with `*`, and `_FM_KEY` does not accept
  `&`, `!` or `?` at the start of a key. L8 does not document these shapes. Effect on today's corpus: 0.
- **Acceptance.** The shapes are accepted or added to L8, and cases pin them.

## Merge review R2-2: a blank second label is read as a collapsed reference

- **Severity.** minor. **finding_layer.** source-defect (false-PASS direction), pre-existing.
- **Location.** `scripts/lib/md_links.py:656`, which takes a whitespace-only label as `[]`.
- **Reproduction.** `[a][ ]` with `[a]: a.md` (also with a tab or a newline as the label): the reader
  returns `[a.md]`, pandoc and markdown-it return `[]`.
- **Note.** The defect is also in `09443f07`, where the `after` flag hid it directly after `]`.

## Merge review R2-3: part of the front-matter check is not pinned

- **Severity.** minor. **finding_layer.** test-instrumentation (false-FAIL direction).
- **Location.** `scripts/lib/md_links.py`, the plain-scalar check under the `# MUT:fm-yaml` marker.
- **Reproduction.** Change `return ": " not in plain and not plain.endswith(":")` to `return True`: the
  whole case suite still passes. No mutant is registered for the marker.
- **Acceptance.** A case such as `k: a: b` is added and a mutant is registered.

## Merge review R2-4: the new oracle rule is undocumented

- **Severity.** minor. **finding_layer.** process-doc / test-instrumentation.
- **Location.** `docs/scripts/test_md_links_differential.md` and the docstring of
  `scripts/lib/test_md_links_differential.py`.
- **Reproduction (by reading).**
  - The guide still says the static set must equal the stored pandoc set. It does not say that when
    pandoc refuses a document (stored `None`), markdown-it decides.
  - Guide and docstring say every set was captured on 2026-12-09, but the 14 newest cases are later.
  - markdown-it has no front-matter support, so cases f6c to f6f pin a policy, not an independent
    oracle. What GitHub does with invalid YAML front matter is UNCONFIRMED.

## Merge review R2-5: revision headers not bumped after the merge

- **Severity.** nit. **finding_layer.** process-doc (§11.4.44).
- **Location.** `docs/findings/README.md`, `docs/qa/README.md`, `docs/mission/README.md`,
  `docs/README.md`.
- **Reproduction.** At `8f66fe33` the headers did not reflect the merged content, and `docs/README.md`
  carried a rounded time later than its commit.
- **Status.** Fixed in the commit that adds this section.

## Merge review R2-6: the plan row sits under a paragraph that does not describe it

- **Severity.** nit. **finding_layer.** process-doc.
- **Location.** `docs/README.md`, "Records the area indexes do not cover".
- **Reproduction.** At `8f66fe33` the introduction named only release-area documents and qa
  verification records; the plan document is neither.
- **Status.** Fixed in the commit that adds this section.
