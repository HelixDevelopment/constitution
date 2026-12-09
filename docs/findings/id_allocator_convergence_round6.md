# Id allocator: structural replacement after review round 5 (revision 6)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09 |
| Status | active (PROVISIONAL: revision 6 has no independent review verdict yet) |
| Tool | `scripts/workable-items/id_allocator.py` (revision 6) |
| Review budget | review round 5 returned NO-GO at R_max 5; this is the structural replacement of §11.4.276(E)(3) with a fresh budget of 5 rounds, round 1 not yet run |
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
| N4 | conservative default, operator confirmation owed | operator-confirmed (relayed by the dispatching agent): link the CON-681/CON-652 collisions, never renumber, next free id CON-2021; behaviour unchanged | existing N4 tests |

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

GREEN: the whole suite (132 tests) at commit f64a7f13, from a `git archive` copy, under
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

PENDING: not yet run or not yet recorded for this commit (UNCONFIRMED).

## Owed and UNCONFIRMED

PENDING: not yet run or not yet recorded for this commit (UNCONFIRMED).
