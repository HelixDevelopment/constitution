# Scanner structural replacement — owed items not yet filed (UNFILED - owed), 2026-12-21

**Revision:** 1
**Last modified:** 2026-12-24T12:00:00Z
**Status:** UNFILED - owed. Items found or left open by the scanner structural replacement
(branch `task/v74-scanner-cluster`, Roadmap-Item `CON-PENDING-V74-SCANNER-CLUSTER`). None has a tracker row: no
hand-minted ids (§11.4.54, §11.4.214); each row carries a `CON-PENDING-SCANNER-*` placeholder to be replaced when the
id allocator files it, then the row is deleted here in the same change.

## Triage of the acceptance run on this repository (operator decision D7: no bulk allow list)

Measured 2026-12-21 on a throwaway `git clone --no-local` snapshot of this repository at `7676d1d9` (reachable
objects only; a `--no-local` clone carries no unreachable objects, so orphan and wrap findings are not exercised here):
the new engine exits 1, `REASON: findings`, `src=1525 orphan=0 wrap=0 meta=33 alternate=0` (1558 findings in 964
groups), no ERROR, the needles were found, the source `.git` is byte-identical before and after. Both front ends agree
(S 227 s / 3.17 GB peak, H 252 s / 3.32 GB peak). Per rule (groups): generic-api-key 815, curl-auth-user 47,
aws-access-token 31, curl-auth-header 24, github-pat 21, private-key 13, gitlab-pat 6, gcp-api-key 3, stripe-access-token 3,
aws-amazon-bedrock-api-key-short-lived 1. Counts: `docs/qa/scanner_structural_2026_12_21/green/T23/acceptance/S_counts.json`.

| Placeholder | Item |
| --- | --- |
| CON-PENDING-SCANNER-TRIAGE | Triage each of the 964 groups: remove or rewrite the fixture text, or add ONE reviewed entry naming the exact object id. No bulk path or rule allow list. |

## Other owed items

| Placeholder | Item |
| --- | --- |
| CON-PENDING-SCANNER-PREFLIGHT-MANIFEST | `run_full_suite.sh --verify-manifest` and `--sync-guide` were run only in throwaway clones with origin removed (UNCONFIRMED whether they are safe in a working tree); a preflight that does this for a branch is owed. |
| CON-PENDING-SCANNER-NEEDLES | Needle kinds not built: evil-merge, tc-l2f/f2l (covered for a plain case by cli C13), symlink, attr-info/tree, tconv, mergetag, author, tagger, tagchain, refname, note, replace, path-pdf/png/gosum/lock/nodemod/cfg, alt. Mutants SM4, SM13, SM19 (O rows of the engine mutation suite) wait on them. |
| CON-PENDING-SCANNER-REASONS | Reasons never raised by any test: `object-format-mismatch`, `tag-chain-limit` (a 1003-deep tag chain is enumerated and its secret found, rc 1), `budget-run-total`. |
| CON-PENDING-SCANNER-FIXTURES | Source fixture classes not built: forged commit-graph, swapped loose/idx/midx, grafts, promisor / `partial-clone-missing`, concurrent update, SHA-256 repositories. |
| CON-PENDING-SCANNER-INVENTORY | 11 OWED test locations of `docs/design/scanner_test_ids.tsv` (7.2.1-7.2.4, 7.2.6-7.2.9, static:base-env, static:kept-entries, unit:evidence-scan) name test files that do not exist; the census reports them OWED, not covered. |
| CON-PENDING-SCANNER-T22-NOTRUN | Design 7.4 mutant rows not built: SM3, 8, 8b, 9, 10, 14, 21, 22, 25-27, 29, 30, 35-40, 43, 44, 46-48, RV3-7, RV3-8. |
| CON-PENDING-SCANNER-CUSTODY | `record_custody_pairs.sh` was not run (it writes custody state); the guards con425/436/437/438 PASS (`green/T24`). |
| CON-PENDING-SCANNER-PROVENANCE | The scanner binary's provenance is a same-origin checksum only; the H network URL transport is PROVISIONAL (tested with paths and `file://` only); the keys-pass positive control is weak. |
| CON-PENDING-SCANNER-BUDGETS | `mirror_call_s` and `mirror_call_rss_mb` are ceilings kept from the design; only whole-run figures were measured. |
| CON-PENDING-SCANNER-TESTID | `has()` in the realigned old tests proves "a finding exists and the raw value is absent from the evidence", weaker than the old by-value check; per-file checks use `hasfile`. The git-lying shim cases Y1/Y7/Y8 became skips (covered by the engine reader/transfer/wrap matrices). |
| CON-PENDING-SCANNER-UNPINNED | `SCAN_ENGINE_TEST_ALLOW_UNPINNED_SCANNER` is kept as a documented test-only switch, exercised by cli case C8c and by the two history-scan tests (only with the repo fake as scanner). Open: the engine reads it from the ambient environment and any non-empty value (including `0`) waives the pin in production; tracked as CON-PENDING-SCANNER-WAIVER-AMBIENT. |
