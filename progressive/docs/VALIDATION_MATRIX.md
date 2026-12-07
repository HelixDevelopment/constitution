# Validation matrix

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-10-18 |
| Last modified | 2026-12-05T12:45:05Z |
| Status | active |
Every gate, its mutation, the command that proves the mutation fails, and the
evidence path. Executed by `progressive/mutation_matrix.py` (20/20 PASS).

| ID | Gate | Injected defect | Observed |
| --- | --- | --- | --- |
| M-01 | `test_core_budget` | append ~5k tokens to `core.md` | mutated FAIL → restored PASS |
| M-02 | `test_anchor_integrity` | delete §11.4.141 from `catalog.json` | mutated FAIL → restored PASS |
| M-03 | `test_twin_consistency` | remove §11.4.141 from every twin | mutated FAIL → restored PASS |
| M-04 | `test_split_reproducible` | hand-edit one byte of a rule file | mutated FAIL → restored PASS |
| M-05 | `test_core_budget` | replace `core.md` with the monolith | mutated FAIL → restored PASS |
| M-06 | `test_cache_warm` | inject a volatile marker into the prefix | mutated FAIL → restored PASS |
| M-07 | `test_catalog_description` | empty the §11.4.141 description | mutated FAIL → restored PASS |
| M-08 | `test_load_rule_body` | point the catalog at another rule | mutated FAIL → restored PASS |
| M-09 | `test_pinned_revision` | advance the consumer pin without HEAD | mutated FAIL → restored PASS |
| M-10 | `test_recursive_fetch` | uninitialised nested submodule in the status | mutated FAIL → restored PASS |
| M-11 | `test_evidence_presence` | PASS without writing evidence | mutated FAIL → restored PASS |
| M-12 | `test_no_placeholders` | plant a placeholder marker | mutated FAIL → restored PASS |
| M-13 | `test_required_artifacts` | delete `EVIDENCE/CONSUMERS.json` | mutated FAIL → restored PASS |
| M-14 | `test_index_integrity` | tamper one sha256 in `INDEX.json` | mutated FAIL → restored PASS |
| M-15 | `test_anchors_fresh` | drop §11.4.141 from `ANCHORS.json` (index re-synced) | mutated FAIL → restored PASS |
| M-16 | `test_manifest_fresh` | tamper a hash in `PREFLIGHT_MANIFEST.json` (index re-synced) | mutated FAIL → restored PASS |
| M-17 | `test_manifest_fresh` | edit `core.md` without regenerating the manifest | mutated FAIL → restored PASS |
| M-18 | `test_required_artifacts` | delete `EVIDENCE/RISK_REGISTER.md` | mutated FAIL → restored PASS |
| M-19 | `test_anchors_discrepancies` | remove §11.4.10.A from `DISCREPANCIES.md` (index re-synced) | mutated FAIL → restored PASS |
| M-20 | `test_catalog_complete` | drop §11.4.141 from `rules_manifest.json` | mutated FAIL → restored PASS |

Mutations run against a hardlink sandbox of the real tree; the live repository is
never modified (`progressive/evidence/MUTATIONS.json`).

```bash
python3 progressive/validate_structure.py
python3 progressive/validate_behavior.py
python3 progressive/validate_tokens.py          # exit 3 = live measurement absent
python3 progressive/validate_submodule.py
python3 progressive/validate_evidence.py        # evidence artifacts present, indexed, fresh
python3 progressive/gen_evidence.py --check     # evidence artifacts regenerate byte-identically
python3 progressive/mutation_matrix.py
```
