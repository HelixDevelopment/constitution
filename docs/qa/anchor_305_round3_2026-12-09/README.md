# §11.4.305 third structural round — round-2 findings R2-1 to R2-9 fixed: an unconditional release digest seam, consequence-bound transition rules, and text fixes

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T02:30:00Z |
| Status | active — producer evidence, not an independent review |

## Table of contents

- [Context](#context)
- [Findings and how each was closed](#findings-and-how-each-was-closed)
- [RED evidence](#red-evidence)
- [GREEN runs, three times](#green-runs-three-times)
- [Pre-existing gate failures against bdc162a4](#pre-existing-gate-failures-against-bdc162a4)
- [Honest boundary](#honest-boundary)

## Context

The independent review of round 2 on the vehicle `vehicle/anchor-upstream-fork-structural` (`wt-anchor2`, tip
`48a65047`) returned NO-GO with two important findings (R2-1, R2-2) and seven minor ones (R2-3 to R2-9). This
folder is the fixer's evidence for round 3, a structural round (§11.4.276(E)). It does not claim a GO (§11.4.240):
the digests in `scripts/gates/covenant_reviewed_digests.tsv` are recorded `producer:` only, and an independent
review must bind them. All runs had `TMPDIR` in the fixer's scratch area and no network access. Paths in the saved
outputs are normalised (`<ROOT>`, `<TMP>`).

## Findings and how each was closed

| Finding | Change | Proof |
| --- | --- | --- |
| R2-1 | `release_all.sh` step 4/8 VALIDATE runs `require_independent_digests.sh` unconditionally in the canonical repository; a missing pack or seam fails the step; only a consumer root with neither pack nor propagation engine is "not applicable" | V1-V7 run the extracted step; VM1 (MR2-6 verbatim), VM2 (round-2 guard), VM3, VM4 killed |
| R2-2 | the checker gained BOUND (a quotation runs to its clause terminator) and CONSEQUENCE (a non-state `to` must quote its consequence words from a fixed vocabulary); quotations extended; T15, T16 added (61 rows); table header, docstring and canonical gate paragraph no longer overclaim | MR2-1, MR2-2, MR2-5 adopted verbatim, killed (TEXT, TEXT, BOUND); O23-O26 added |
| R2-3 | decision (3) closes every open or `operator-retained-fork` row of the dependency, carried or not | matches OWED-GATE-211 |
| R2-4 | clause (F) lists `upstream-pr-prepared` / `upstream-pr-open` to `blocked-cla` | rows T15, T16 |
| R2-5 | compact excerpts start at the clause headers; "as above" removed | compact test 32/0 |
| R2-6 | size budget tracked as CON-682 (compact block 23,201 bytes per carrier) | tracker |
| R2-7 | commit trailer `Roadmap-Item: CON-681` | commit |
| R2-8 | CHANGELOG lists all pre-existing failures; the round-2 entry is marked incomplete | CHANGELOG |
| R2-9 | the stale round-5 note row of the digest pack corrected | digest pack |

## RED evidence

| File | What | sha256 |
| --- | --- | --- |
| `red_digest_test_round2_release_all.txt` | the round-3 digest test against the round-2 `release_all.sh`: V1 and V4 fail | `c69b3a3afaf86c5302d371587e5c1f5cf9691411d172a3b3539d9fa169341ea3` |
| `red_transitions_round2_checker.txt` | the round-3 transitions test against the round-2 checker | `9f87b672db3c8ee33350fff9fc44e0725785bb41580ae9c46b09ddcf1ff130d3` |
| `red_transitions_45550003.txt` | the checker on the text of `45550003`: exit 1, 67 failures, 31 of 61 rows in force | `307143552f0f3144511e6ebe01a3e68a022c36d79de9f9143f073e3b6c73d368` |
| `transitions_on_48a65047_text.txt` | the checker on the round-2 text: exit 1, 3 TEXT failures (the rows of the round-3 text changes) | `36097780642047043de0cdf84ddedfecb248336cb9f4de8bc63895421a3803d2` |

## GREEN runs, three times

`runs/summary.txt` (sha256 `1ef7f9969ef5e2d24776f835b71dd288f784293d23bb1846b69d34c05b50f341`) lists each run with
its exit code and the sha256 of its normalised output; `runs/<test>.run<N>.txt` hold the outputs. Each test gave the
same normalised output in all three runs:

| Test | Result | Normalised output sha256 |
| --- | --- | --- |
| `covenant_clause_assertions_mutation_test.sh` | rc 0, PASS | `d227f1dacd9676d42372c646a06ce5962e7d61c4a12aec29cd9ec261da572fbb` |
| `covenant_compact_excerpts_mutation_test.sh` | rc 0, 32 pass, 0 fail | `6db0405580f0cf68d069575e0baa80a0beb7577ed2f0f49a4897fa3ef32dc4a2` |
| `covenant_reviewed_digests_mutation_test.sh` | rc 0, 67 pass, 0 fail | `817ceae4d0eb7bb05f403246b5a13d974a4dd4ab2b5887631a257d4056ca9db8` |
| `upstream_fork_transitions_mutation_test.sh` | rc 0, 36 passed, 0 failed | `d96506e2fe5901965d3fd36e957373bd498118cb05d2e1c86ef7b4912407fea9` |
| `upstream_fork_transitions_check.py` | rc 0, 61 rows, every invariant holds | `91cb1d7c57edc68a62fe775442e2b6dbaac241bb9b76e3d5755d4502a1bc50f7` |

## Pre-existing gate failures against bdc162a4

`six_gates/base.*.txt` (a `git archive` of `bdc162a4` with a local index, no commit) and `six_gates/tip.*.txt` (the
worktree with the round-3 changes, before this README and the index entry were written). After path normalisation
the failure lines are identical:

| Gate | bdc162a4 | round 3 |
| --- | --- | --- |
| `cm_canonical_mirror_body_lockstep.sh` | rc 1; `11.4.230/CLAUDE.md` diverges | same |
| `cm_readme_doc_entrypoint_complete.sh` | rc 1; 59 orphans | same list |
| `cm_script_docs_ratchet.sh` | rc 1; 158 > 19 | same |
| `gen_scripts_docs_index.py --check` | rc 1; 212 of 1569 unlinked | 212 of 1579 (the round-2 guides are linked) |
| `run_full_suite.sh --verify-manifest` | rc 3; 5 problems | same 5; census `sh/entry` 663 to 668 |
| `cm_gate_ledger_ratchet.sh` | rc 1; 2 unimplemented, 11 vanished names + the ratchet line | same |

## Honest boundary

Producer evidence only. The checker still does not prove that a row reads its quotation correctly, and does not see a
canonical change that no row quotes. The V cases run step 4 with stubbed helpers, not a full release. The tracker ids
CON-681 and CON-682 were minted in this vehicle and may collide with ids minted elsewhere (DS-6).
