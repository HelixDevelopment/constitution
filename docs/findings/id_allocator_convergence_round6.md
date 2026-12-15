# Id allocator: structural replacement after review round 5 (revision 6)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-09 |
| Last modified | 2026-12-15 |
| Status | active (PROVISIONAL: independent review of revision 6 returned GO-with-follow-ups on 2026-12-15, /mnt/DATA7TB/claude-tmp/reviews/review_id_allocator_r1.md; follow-ups in [`id_collisions_con_2021_2026.md`](id_collisions_con_2021_2026.md)) |
| Tool | `scripts/workable-items/id_allocator.py` (revision 6) |
| Review budget | review round 5 returned NO-GO at R_max 5; this is the structural replacement of §11.4.276(E)(3) with a fresh budget of 5 rounds; round 1 (revision 6) GO-with-follow-ups, round 2 (revision 7) NO-GO, round 3 is the structural round of revision 8 ([`id_allocator_convergence_round8.md`](id_allocator_convergence_round8.md)) |
| Roadmap item | CON-2001 |

## Table of contents

- [Why a structural replacement](#why-a-structural-replacement)
- [What was replaced](#what-was-replaced)
- [Findings of review round 5 and their fate](#findings-of-review-round-5-and-their-fate)
- [Decoder-branch census](#decoder-branch-census)
- [RED and GREEN](#red-and-green)
- [Mutants](#mutants)
- [Owed and UNCONFIRMED](#owed-and-unconfirmed)

## Why a structural replacement

Review round 5 (report `review_idalloc_r5.md`, sha256 60cf6367...c2d, evidence
`/mnt/DATA7TB/claude-tmp/rv-idalloc-r5.gY36LE/`) found that three members of one class survived
revision 5's point closures: content that the extractor approximated instead of reading. The
big-endian wide views were a one-byte-shifted little-endian decode (O1), a PDF stream that raised
`zlib.error` was skipped as if it were an image (O2), containers were found only by magic at
offset 0 (O3), and every view of a blob was built at once with no budget (O5, about 10x the input
measured). Patching each member again would be the round-6 point fix §11.4.276(E) forbids. The
extraction layer was therefore replaced, not patched.

## What was replaced

`_bounded`, `expand`, `_wide` and the old `texts()` are gone. In their place:

1. A code-unit-exact projection (`project()`): each UTF-16/UTF-32 code unit, in its declared byte
   order and alignment, becomes its ASCII byte when below 128 and 0xFF otherwise. An id is ASCII,
   so this finds exactly what a decoder finds, cannot raise, and never pairs a digit with the high
   byte of the next character (O1).
2. Containers found by parsing: a gzip member parser with CRC-32 and size checks, xz header CRC,
   tar header checksum, the zip end-of-central-directory record with an exact comment length, ar
   members, PDF streams decoded by their declared `/Filter` chain (Flate with Adler-32 checked,
   ASCIIHex, ASCII85, RunLength; image filters read raw; any other filter CANNOT READ), and
   validated candidates at every offset (O2, O3). A damaged stream keeps what did decode
   (`_Partial`), which is read, and is then CANNOT READ.
3. One `Budget` per blob, charged by every view, transform and expansion and shared by every
   nesting level (RZ8), sized from `MemAvailable // 16`; `ID_ALLOCATOR_MEMORY_BUDGET` can only
   lower it. Views are generators, built one at a time (O5). A blob above the budget is streamed
   raw by `cat_file_batch` and reported CANNOT READ.
4. Transforms that revision 5 listed nowhere (O6) are now read: base64 (both alphabets, every
   alignment), quoted-printable, PDF `TJ` kerning, pretty-printed markup, bare zlib.
5. `DECODER_BRANCHES` and `_hit()`: every decoder branch records a hit, so a census can show
   which branches a corpus reaches.

## Findings of review round 5 and their fate

| Id | Finding (round 5) | Fate in revision 6 | Behaviour test |
| --- | --- | --- | --- |
| O1 | BE wide views shifted from LE lose a digit before a character above U+00FF | replaced: `project()` per declared encoding and alignment | `test_r6_wide_id_followed_by_a_character_above_u00ff`, `test_r6_projection_is_code_unit_exact` |
| O2 | PDF Flate `zlib.error` skipped as free, Adler-32 not decided by `/Filter` | replaced: filter chain from the stream dictionary; a failing stream keeps its decoded part and is CANNOT READ; unknown filter CANNOT READ; image filters raw | `test_r6_pdf_flate_with_wrong_adler_is_read_then_unknown`, `test_r6_pdf_flate_garbage_is_unknown`, `test_r6_pdf_image_filter_is_not_unreadable`, `test_r6_damaged_streams_are_unknown_decoded_part_kept` |
| O3 | containers only by magic at offset 0 | replaced: tar, ar, zip end-of-central-directory parsing; validated candidates at every offset | `test_r6_container_inside_a_wrapper_is_read`, `test_r6_damaged_container_at_an_offset_is_unknown` |
| O4 | RZ2, RZ4, RZ5, RZ6, RZ8, RZ9 survive | each has a behaviour test; ported into the mutant list and run verbatim against revision 5 (below) | see [Mutants](#mutants) |
| O5 | all views built at once, about 10x memory, raw blobs uncharged | replaced: lazy views, one `Budget` per blob from `MemAvailable`, every view charged, blobs over the budget streamed raw then CANNOT READ | `test_r6_views_are_lazy`, `test_r6_views_are_charged_to_the_budget`, `test_r6_budget_is_derived_from_memavailable`, `test_r6_budget_shared_across_nesting_levels`, `test_r6_blob_above_the_budget_is_unknown_raw_still_read` |
| O6 | base64, quoted-printable, bare zlib, TJ kerning, pretty-printed XML missing from Limits | handled (read), with the residue listed in the guide's Limits | `test_r6_transfer_encodings_are_read`, `test_r6_pdf_tj_kerning_split_is_read`, `test_r6_pretty_printed_markup_is_read` |
| O7 | RZ13 survives (fails closed) | behaviour test with an id found elsewhere: USED must stay 1 | `test_r6_encrypted_zip_with_a_found_id_is_used` |
| O8 | RZ7 equivalent | its site (`unconsumed_tail` check) is gone; budget overrun is tested directly | n/a |
| N9 | `Roadmap-Item: UNFILED - owed` | this commit carries `Roadmap-Item: CON-2001` (the open bug this tool answers, in the vehicle's tracker); the earlier commits keep their trailer (history is not rewritten) | n/a |
| N4 | conservative default, operator confirmation owed | conservative default kept (a prunable path without `.git` reads "cannot tell"); operator confirmation of N4 is UNCONFIRMED: the decision relayed with revision 6 (link the CON-681/CON-652 collisions, never renumber, next free id CON-2021) is about collisions and numbering, not about N4. Corrected in revision 2 of this record (review of revision 6, F7); the "next free CON-2021" was stale when written, see [`id_collisions_con_2021_2026.md`](id_collisions_con_2021_2026.md) | existing N4 tests |

Found during revision 6 (not in review round 5): the PDF stream keyword also matched the tail of
`endstream`, so the first draft of revision 6 reported EVERY well-formed PDF as CANNOT READ after
reading its first stream. Tests that assert USED did not see it (the id is found before the
error); the decoder-branch census did. Fixed (`(?<![A-Za-z])stream` and a stream must follow its
dictionary); RED on the draft and GREEN on the fix in `r6_pdf_redgreen.log`; new test
`test_r6_valid_multi_stream_pdf_is_not_unreadable` asserts a FREE control. Each of the two
checks alone closes the defect (the text before an `endstream` match always ends in `end`, so the
dictionary-adjacency check rejects it), so a mutant removing either one is equivalent and is not
listed; removing both is the draft, which is RED.

## Decoder-branch census

The unit census (`test_r6_decoder_branch_census`) reaches every branch in `DECODER_BRANCHES`
except `zstd` (needs Python 3.14), `oversized` and `unreadable-format` (both covered by their own
behaviour tests). Its negative control (plain text reaches only `raw`) and its static check
(every `_hit("...")` literal is in the registry) pass.

Tree census: revision 6's `texts()` over every file of `git archive 25a3ad53` (14644 files),
run in-process under `env -i` and `nice -n 10`, on one host, in one run, under load (load average
58 to 76):

| Measure | Value |
| --- | --- |
| CANNOT READ | 0 |
| wall time | 1984.8 s (IO-bound under host load; the process was mostly in D state) |
| peak RSS | 80 MiB |
| branch hits | raw 18394, markup 13370, qp 6159, kerning 5239, pdf-flate 3370, wide 2700, base64 294, zlib 21, zip 4, gzip 1 |
| bare zlib candidates that did not inflate (`container_candidates_unverified`) | 4589 |
| distinct numbers found | 1784 |
| positive needles (custody numbers 781, 1045, 2124, 4873; and 1) | all found (`docs/custody.db`, `CHANGELOG.html`) |
| negative needle 987654 | INVALID as a control: it was found, because tracked files on this tree mention it (for example `docs/findings/id_allocator_convergence_round5.md` and `scripts/workable-items/tests/test_id_allocator_real.sh`). No valid negative control was run over the tree; the unit census's negative control is the only one. |

Evidence: `/mnt/DATA7TB/claude-tmp/r6-idalloc/out/` (not in the repository), sha256 in
`out/SHA256SUMS` (tool copy 4b9dc2fc...eb83, census log a4e31d7e...83e2).

## RED and GREEN

GREEN: the whole suite (132 tests) at commits f64a7f13 and e8d0dbe0 (same outcome hash both times), from a `git archive` copy, under
`bwrap --unshare-net --clearenv` (HOME unset, no network), `nice -n 10`, run twice: 132 ok,
0 failed, both runs; outcome hash (sorted test name and result) identical,
14e2a08a...5a6f. The first two runs at c6b05dab failed one test twice with an identical hash
(54d097fe...e748): `test_r6_views_are_lazy`, whose 3x bound did not hold on random bytes (the
quoted-printable and markup transforms fire) and did not separate lazy from eager views; the test
was corrected (data no transform fires on, bound 3.5x: lazy measured 2.6x, eager 4.8x) and the
eager mutant `R6-wide-views-eager` added.

RED: the Round6 tests against revision 5 (`git show 25a3ad53`, `ID_ALLOCATOR=`), same sandbox:
26 failures and 3 errors over the O1, O2, O3, O5 and O6 tests (each wide BE id before a
character above U+00FF, every wrapper and transfer encoding, every PDF stream case, the budget
and laziness tests, the census). The tests that pin the RZ survivors (RZ2, RZ4, RZ5, RZ6, RZ9,
RZ13 witnesses, and the budget-shared test of RZ8) PASS on revision 5: the reviewer showed that
revision 5 had those behaviours with no test pinning them, so they are not RED by design; they are
shown to kill the reviewer's mutants verbatim against revision 5 (see [Mutants](#mutants)). The
multi-stream PDF test passes on revision 5 as well: the `endstream` defect was introduced by the
revision-6 draft, not inherited. The PDF `endstream` defect of the revision-6 draft is RED on
the draft and GREEN on the fix (`r6_pdf_redgreen.log`).

Evidence: `/mnt/DATA7TB/claude-tmp/r6-idalloc/out/` (`suite_run1.log`, `suite_run2.log`,
`suite_outcome*.txt`, `suite_rc.txt`, `red_round6_on_rev5.log`), sha256 in `out/SHA256SUMS`.

## Mutants

Named mode (`test_id_allocator_mutation.sh`, each mutant against its named tests), at commit
e8d0dbe0, from a `git archive` copy under `bwrap --unshare-net --clearenv`: baseline green;
**154 killed, 0 survived** (`final_mutation_named.log`). The list holds the 123 mutants of
revision 5 (18 of them PORTED to the new code; RZ-era finds that still occur kept as they are),
the seven review-round-5 reviewer mutants (RZ6 and RZ9 as written, RZ2, RZ4, RZ5, RZ8, RZ13
PORTED) and 24 R6-* mutants. The first named run, at f64a7f13, left three survivors; each was
investigated, not tuned away (`mutation_named_f64a7f13.log`):

| Survivor | Cause | Fate |
| --- | --- | --- |
| RZ2-no-utf32-alignment-2-PORTED | for ASCII-only text the UTF-32BE projection at offset 3 reads the same low bytes as UTF-32LE at offset 2 | witness now has U+0131 after the id, which the BE view reads as the digit 1; killed |
| R5-no-pdf-PORTED | its only named test used a Flate stream, which the bare-zlib candidate path also reads | also names the ASCIIHex and LZW PDF tests, which only the PDF parser reads; killed |
| R6-endstream-read-as-stream | EQUIVALENT: the dictionary-adjacency check subsumes the lookbehind | removed from the list, recorded in `id_allocator_mutants.py` |

Verbatim review-round-5 mutants (`tests/id_allocator_rz_verbatim.py`): each find text applied
exactly once to revision 5 (`git show 25a3ad53`), the revision-6 test run against the unmutated
revision 5 and against the mutant: **7 of 7 killed on behaviour** (baseline PASS, mutant FAIL) for
RZ2, RZ4, RZ5, RZ6, RZ8, RZ9 and RZ13 (`rz_verbatim.log`).

Full mode (the WHOLE suite against every mutant) was NOT run: one suite run takes about 5 to 6
minutes on this host under load, so 154 mutants is about 13 to 15 hours. It is owed (below).

## Owed and UNCONFIRMED

Updated in revision 3 of this record (2026-12-15, review r2 G9). Done since revision 2: the
independent review of revision 6 ran (round 1 of the fresh budget, GO-with-follow-ups,
`/mnt/DATA7TB/claude-tmp/reviews/review_id_allocator_r1.md`); its follow-ups made revision 7,
whose review (r2) returned NO-GO; revision 8 answers it, see
[`id_allocator_convergence_round8.md`](id_allocator_convergence_round8.md). The whole-tool run
over every tip was measured twice on an alternates-shared ref mirror with scratch copies of the
worktree databases: 14 min 37 s by the reviewer of revision 6 and 13 min 33 s for
[`id_collisions_con_2021_2026.md`](id_collisions_con_2021_2026.md). The host now runs Python
3.14.4, which has `compression.zstd`, so the zstd test runs and the suite skips no test (to be
read from the run logs of revision 8). Still owed:

- The full-mode mutation run (the whole suite against all mutants).
- A valid negative needle over the real tree: 987654 was invalid (tracked files mention it).
- Peak memory of revision 6 on 16 MiB and 64 MiB blobs (the reviewer's round-5 probe) was not
  re-measured; measured only: tracemalloc 2.6x the blob for the wide views of a 4 MiB blob with no
  transform, and 80 MiB peak RSS over the whole tip tree. A random blob on which the
  quoted-printable and markup transforms fire peaked at 3.7x (15686204 bytes traced for a 4 MiB
  blob, measured twice by the first form of `test_r6_views_are_lazy` at c6b05dab; those run logs
  were overwritten by the later runs, the figure is from this record only). The
  budget bounds what is charged, not every transient: UNCONFIRMED that peak RSS stays within the
  budget for every input shape.
- `MEMORY_DIVISOR` (16) is a chosen value, not derived from a measurement.
- The decoder-branch census above was made without a zstd reader; whether it reaches the zstd
  branch on Python 3.14 was not re-measured.
- The residue of shapes still not read is listed in the guide's Limits; base64 with a line break
  inside the encoded prefix was measured missing at 3 of 103 positions of one run.
- Earlier commits of the vehicle keep `Roadmap-Item: UNFILED - owed` (history is not rewritten).
- Everything owed in the round-5 record that revision 6 did not touch (wiring into `add --prefix`,
  `report_item.sh` and `remint_ids.py`, shared reservations, the audit gate) stays owed, and so
  does the wiring of the engine's `subtask-add` child ids (guide, Departure 6, found by the review
  of revision 6).
