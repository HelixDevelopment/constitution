# Verification evidence — CON-631 (env-read census) and CON-630 (discovery-channel ledger row)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-03 |
| Last modified | 2026-12-04T00:50:00Z |
| Status | active |
| Items | CON-631, CON-630 |
| Tree | `main` after merge `3aa72e7f` |
| Method | reproduction-first; two DIFFERENT dispositions decided from measured behaviour |

## Table of contents

- [CON-631 — the two remaining uncovered environment reads](#con-631-the-two-remaining-uncovered-environment-reads)
- [CON-630 — the ledger row for the conductor's duplicate-badge-tool escape](#con-630-the-ledger-row-for-the-conductors-duplicate-badge-tool-escape)
- [Honest limits](#honest-limits)


## CON-631 — the two remaining uncovered environment reads

Reproduced before any change:

```
UNCOVERED scripts/gates/cm_issues_sync_pipeline_proof.sh:17 DOCS_CHAIN_BIN (ambient)
UNCOVERED scripts/gates/cm_release_tag_carry.sh:57 HELIX_RELEASE_PREFIX (ambient)
VERDICT: FAIL … reads=177 guarded=55 allowlisted=120 uncovered=2 stale=0 needle=ok
```

Two dispositions, deliberately different, chosen from what each read actually does rather than from the
desire to reach zero (blanket-allowlisting would be the vocabulary-narrowing bluff §11.4.6 forbids):

1. `DOCS_CHAIN_BIN` → **code fix**. The read is the gate's own dependency lookup and belongs on the sanctioned
   `cm_gate_env_set` path, so the census sees a guarded set rather than a raw ambient read. Changed in
   `scripts/gates/cm_issues_sync_pipeline_proof.sh` with its paired mutation test updated.
2. `HELIX_RELEASE_PREFIX` → **allowlist row with a written reason** in `config/gate_env_allowlist.tsv`: the
   release-tag gate genuinely reads the caller's prefix and there is no set to route it through.

After:

```
VERDICT: PASS CM-GATE-ENV-READS-ALLOWLISTED: gates=203 reads=177 guarded=56 allowlisted=121
        uncovered=0 stale=0 needle=ok
```

A newly introduced raw read still FAILs (the agent introduced one in a fixture copy and observed the FAIL before
removing it), so `uncovered=0` is a measurement rather than a silenced check.

## CON-630 — the ledger row for the conductor's duplicate-badge-tool escape

`CM-ESCAPE-RATCHET` refuses a row whose `authored_by` equals its `produced_by`, because a producer grading its
own escape is self-attestation. The conductor therefore could not record its own mistake; an independent
verifier seam (an agent that did not produce it) authored the row instead, which is the mechanism the anchor
intends. The row is the last line of `docs/requests/discovery_channel.jsonl`.

Gate verdict after the row: `ESC-VERDICT BASELINE SKIP operator_decision_pending` — unchanged and CORRECT. The
ratchet's initial ceiling is the operator's decision (CON-629); the gate refusing to invent one is the
§11.4.201(8) discipline working, not a failure.

## Honest limits

- The census gate measures what is READ, not whether each read is the right design; the allowlist row for
  `HELIX_RELEASE_PREFIX` is a judgement with a written reason, reviewed by whoever reviews the next change to it.
- The escape ratchet remains baseline-less until the operator names a ceiling, so no escape TREND is proven yet —
  only that the ledger's rows are well-formed and non-self-attested.
