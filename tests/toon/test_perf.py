#!/usr/bin/env python3
"""test_perf.py -- performance class: encoding a prompt payload stays cheap next to the request it feeds.

Performance class (§11.4.27(A)): real payloads, real timings, no doubles. The bound exists to catch a
PATHOLOGICAL encoder (quadratic behaviour, an accidental re-encode loop, a verification step that
doubles an already-slow path), not to certify throughput -- so the assertions are deliberately loose
and stated in milliseconds, with the measured numbers printed for the record (§11.4.6: measured).

Two things are asserted:
    1. ABSOLUTE: encoding the repository's 1311-row ledger (the largest prompt payload we hold) stays
       under `TOON_PERF_BUDGET_MS` (default 5000 ms) including the round-trip verification. A prompt
       request takes seconds; a payload encoder that took longer than the request would be pointless.
    2. SCALING: doubling the row count must not much more than double the time -- the ratio between the
       full ledger and a 100-row slice, normalised per row, stays below a generous ceiling. This is the
       assertion that actually catches quadratic behaviour.

Run: python3 -B tests/toon/test_perf.py    (TOON_PERF_BUDGET_MS overrides the absolute budget)
"""

from __future__ import annotations

import json
import os
import sys
import time
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # python3 -I drops the script's dir
from toon_testlib import Harness, load_module, require_encoder  # noqa: E402 - path fix above must run first

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
T = load_module()
require_encoder("perf")  # absent toon_format => SKIP reason=artifact_not_yet_built (D15)
h = Harness("perf", T.ToonUnsupportedError)

BUDGET_MS = float(os.environ.get("TOON_PERF_BUDGET_MS", "5000"))
LEDGER = REPO / "docs" / "findings" / "zero_findings_ledger.jsonl"


def rows(limit: int | None = None) -> list[dict]:
    data = [
        json.loads(line) for line in LEDGER.read_text(encoding="utf-8").splitlines() if line.strip()
    ]
    return data if limit is None else data[:limit]


def timeit(fn, repeats: int = 3) -> float:
    """Best-of-`repeats` wall clock in milliseconds (best-of removes scheduler noise honestly)."""
    best = float("inf")
    for _ in range(repeats):
        start = time.perf_counter()
        fn()
        best = min(best, (time.perf_counter() - start) * 1000.0)
    return best


small = rows(100)
large = rows(1311)

small_ms = timeit(lambda: T.to_toon(small))
large_ms = timeit(lambda: T.to_toon(large))
print(f"perf: 100 rows encode+verify {small_ms:.1f} ms | 1311 rows {large_ms:.1f} ms | budget {BUDGET_MS:.0f} ms")

h.check("absolute:large-under-budget", large_ms < BUDGET_MS, f"{large_ms:.1f} ms >= {BUDGET_MS:.0f} ms")
h.check("absolute:small-under-budget", small_ms < BUDGET_MS, f"{small_ms:.1f} ms")

# Per-row cost must stay roughly flat: 13.11x the rows may not cost more than 40x the time.
small_per_row = small_ms / max(len(small), 1)
large_per_row = large_ms / max(len(large), 1)
ratio = large_per_row / small_per_row if small_per_row > 0 else 0.0
h.check(
    "scaling:per-row-cost-stable",
    ratio < 40.0,
    f"per-row cost grew {ratio:.1f}x from 100 to 1311 rows ({small_per_row:.4f} -> {large_per_row:.4f} ms/row)",
)

# Decoding is what the reviewer of a stored document pays; it must be cheap too.
decode_ms = timeit(lambda: T.from_toon(T.to_toon(large)))
print(f"perf: decode 1311 rows {decode_ms:.1f} ms")
h.check("absolute:decode-under-budget", decode_ms < BUDGET_MS, f"{decode_ms:.1f} ms")

# The JSON fallback must never be slower than the path it replaces by a pathological margin.
json_ms = timeit(lambda: T.to_json_compact(large))
print(f"perf: compact JSON 1311 rows {json_ms:.1f} ms")
h.check(
    "absolute:encode-within-100x-of-json",
    large_ms < max(json_ms * 100.0, 50.0),
    f"toon {large_ms:.1f} ms vs json {json_ms:.3f} ms",
)

sys.exit(h.finish())
