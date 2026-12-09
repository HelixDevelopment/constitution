# Provenance correction for the round-2 RED and GREEN files

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T18:00:00Z |
| Status | active |

The independent review of the no-Codeberg follow-ups (round 1, finding R1-6)
found two claims in the round-2 evidence that do not hold. They are corrected
here; the two files are left as they were written, apart from a pointer to this
note at the end of `green_r2_followups.txt`.

1. `red_r2_followups.txt` (33 pass / 19 fail) shows the cases GM1, GM2 and OM1
   as `ok`. The test as committed in `94afc6d4` cannot give that result on the
   old gate: those three mutants use anchors that exist only in the new gate.
   The file was produced by an earlier draft of the test, not by the committed
   one. The reviewer re-ran the committed test on the old gate and got 32 pass
   / 19 fail, and on the base tree 29 pass / 22 fail (review evidence
   `rv/paired_red_oldgate.txt` and `rv/paired_red_base_newtest.txt`). The
   behavioural RED stands; the exact counts in the file do not.
2. `green_r2_followups.txt` says its paired-test section is the "same file as
   red_r2_followups.txt". It is not; it is the committed test.
3. The workable-items database was backed up before CON-322 was closed. The
   backup is outside the repository and not committed:
   `workable_items.db.pre-con322`, 3051520 bytes, sha256
   `1886109c799d081460bd6d6a086dd47f905133935e030041808d168a44519504`.

For this round the RED and GREEN files were produced by the committed test
files, and each says which tree it ran on: `red_r3_followups.txt` (the new test
on the gate and docs of `94afc6d4`), `green_r3_followups.txt` (the new test on
the working tree of this round), and the census pair
`census_red_oldgate.txt` / `census_green_newgate.txt`.
