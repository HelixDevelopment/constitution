# TOON vs JSON token measurement (cl100k_base)

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:14:24Z |
| Status | active |
Captured by `scripts/toon/measure_toon_savings.py`; one row per payload, best-of-three TOON delimiter, every encoding round-trip-verified before it is scored.

| payload | shape | rows | JSON compact | JSON pretty | TOON (best) | best delim | vs JSON compact | vs JSON pretty |
| --- | --- | ---: | ---: | ---: | ---: | --- | ---: | ---: |
| `findings_ledger_full` | array of 1311 objects | 1311 | 100,575 | 141,215 | 71,011 | comma | +29.4% | +49.7% |
| `findings_ledger_100` | array of 100 objects | 100 | 9,734 | 12,833 | 7,459 | comma | +23.4% | +41.9% |
| `findings_ledger_10` | array of 10 objects | 10 | 854 | 1,163 | 649 | comma | +24.0% | +44.2% |
| `discovery_channel` | array of 8 objects | 8 | 915 | 1,155 | 962 | tab | -5.1% | +16.7% |
| `netgate_controls` | array of 274 objects | 274 | 20,406 | 25,608 | 18,226 | comma | +10.7% | +28.8% |
| `workable_items_60` | array of 60 objects | 60 | 6,120 | 8,279 | 4,283 | comma | +30.0% | +48.3% |
| `workable_items_by_type` | object of 3 uniform tables | 3 | 223 | 431 | 169 | comma | +24.2% | +60.8% |
| `jev_mcp_template` | object | 2 | 341 | 389 | 352 | comma | -3.2% | +9.5% |
| **TOTAL** | weighted | 1,768 | 139,168 | 191,073 | 103,111 | — | +25.9% | +46.0% |

VERDICT: PASS — TOON is smaller on 6/8 payloads and not smaller on 2/8 (discovery_channel, jev_mcp_template).
TOKENIZER: cl100k_base (tiktoken); iterations=3; determinism enforced
ENCODE: mean 70.765 ms per TOON encoding (encode + verify decode)
