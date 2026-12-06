# TOON vs JSON token measurement (o200k_base)

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:14:24Z |
| Status | active |
Captured by `scripts/toon/measure_toon_savings.py`; one row per payload, best-of-three TOON delimiter, every encoding round-trip-verified before it is scored.

| payload | shape | rows | JSON compact | JSON pretty | TOON (best) | best delim | vs JSON compact | vs JSON pretty |
| --- | --- | ---: | ---: | ---: | ---: | --- | ---: | ---: |
| `findings_ledger_full` | array of 1311 objects | 1311 | 101,505 | 141,194 | 71,558 | comma | +29.5% | +49.3% |
| `findings_ledger_100` | array of 100 objects | 100 | 9,813 | 12,817 | 7,448 | comma | +24.1% | +41.9% |
| `findings_ledger_10` | array of 10 objects | 10 | 852 | 1,156 | 647 | comma | +24.1% | +44.0% |
| `discovery_channel` | array of 8 objects | 8 | 924 | 1,156 | 963 | tab | -4.2% | +16.7% |
| `netgate_controls` | array of 274 objects | 274 | 20,559 | 25,725 | 18,343 | comma | +10.8% | +28.7% |
| `workable_items_60` | array of 60 objects | 60 | 6,019 | 8,159 | 4,222 | comma | +29.9% | +48.3% |
| `workable_items_by_type` | object of 3 uniform tables | 3 | 230 | 430 | 170 | comma | +26.1% | +60.5% |
| `jev_mcp_template` | object | 2 | 335 | 380 | 345 | comma | -3.0% | +9.2% |
| **TOTAL** | weighted | 1,768 | 140,237 | 191,017 | 103,696 | — | +26.1% | +45.7% |

VERDICT: PASS — TOON is smaller on 6/8 payloads and not smaller on 2/8 (discovery_channel, jev_mcp_template).
TOKENIZER: o200k_base (tiktoken); iterations=3; determinism enforced
ENCODE: mean 74.130 ms per TOON encoding (encode + verify decode)
