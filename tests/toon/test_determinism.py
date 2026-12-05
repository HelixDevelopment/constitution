#!/usr/bin/env python3
"""test_determinism.py -- determinism class: N=3 identical bytes for the same input, and a stable fixpoint.

§11.4.50: a PASS must be reproducible. For an encoder this has two forms, and both are asserted here:
    1. WITHIN a run: the same value encoded three times yields byte-identical text (no dict/set ordering
       leak, no hash-seed dependence, no clock or randomness in the output).
    2. ACROSS runs: three SEPARATE Python processes, with different PYTHONHASHSEED values, produce
       byte-identical text. An encoder that leaks hash ordering passes (1) and fails (2), so (1) alone
       would be a weaker guarantee than it looks.
    3. Canonical: decoding then re-encoding converges to the same bytes (idempotent fixpoint), so a
       stored TOON document does not churn between runs.

Run: python3 -B tests/toon/test_determinism.py
"""

from __future__ import annotations

import hashlib
import json
import os
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # python3 -I drops the script's dir
from toon_testlib import Harness, load_module, module_dir, require_encoder  # noqa: E402 - path fix above must run first

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
T = load_module()
require_encoder("determinism")  # absent toon_format => SKIP reason=artifact_not_yet_built (D15)
h = Harness("determinism", T.ToonUnsupportedError)

ITERATIONS = 3

LEDGER = REPO / "docs" / "findings" / "zero_findings_ledger.jsonl"


def ledger_rows(limit: int) -> list[dict]:
    rows = [
        json.loads(line) for line in LEDGER.read_text(encoding="utf-8").splitlines() if line.strip()
    ]
    return rows[:limit]


CASES: list[tuple[str, object]] = [
    ("uniform-100", ledger_rows(100)),
    ("uniform-10", ledger_rows(10)),
    ("keyed-uniform", {f"k{i}": {"a": i, "b": f"v{i}"} for i in range(20)}),
    ("nested", {"a": {"b": [1, 2, {"c": None}]}, "d": "x,y"}),
    ("quoted-heavy", [{"a": 'q"uo\\te,|{}[]', "b": "line\nbreak"} for _ in range(10)]),
]

for name, value in CASES:
    texts = [T.to_toon(value) for _ in range(ITERATIONS)]
    h.eq(f"within-run:{name}:identical", len(set(texts)), 1)
    h.eq(
        f"within-run:{name}:sha256",
        len({hashlib.sha256(t.encode()).hexdigest() for t in texts}),
        1,
    )
    h.eq(f"fixpoint:{name}", T.to_toon(T.from_toon(texts[0])), texts[0])

# Baseline encodings are deterministic too, so a measured saving is not an artefact of run-to-run noise.
for name, value in CASES:
    h.eq(
        f"baseline:{name}:json-compact-identical",
        len({T.to_json_compact(value) for _ in range(ITERATIONS)}),
        1,
    )
    h.eq(
        f"baseline:{name}:json-pretty-identical",
        len({json.dumps(value, indent=2, ensure_ascii=False) for _ in range(ITERATIONS)}),
        1,
    )

# --------------------------------------------------------------------------------------------------
# Across separate processes with DIFFERENT hash seeds.
# --------------------------------------------------------------------------------------------------

PROBE = """
import hashlib, json, sys
sys.path.insert(0, sys.argv[1])
import toon_payload
rows = [json.loads(l) for l in open(sys.argv[2], encoding='utf-8').read().splitlines() if l.strip()][:100]
keyed = {f"k{i}": {"a": i, "b": f"v{i}"} for i in range(20)}
out = toon_payload.to_toon(rows) + "\\x00" + toon_payload.to_toon(keyed)
sys.stdout.write(hashlib.sha256(out.encode()).hexdigest())
"""

reference = ""
for seed in ("0", "1", "12345"):
    env = dict(os.environ)
    env["PYTHONHASHSEED"] = seed
    run = subprocess.run(
        [sys.executable, "-B", "-c", PROBE, str(module_dir()), str(LEDGER)],
        capture_output=True,
        text=True,
        timeout=180,
        env=env,
    check=False, )
    h.eq(f"across-processes:hashseed-{seed}:exit", run.returncode, 0)
    h.check(
        f"across-processes:hashseed-{seed}:digest",
        len(run.stdout.strip()) == 64,
        f"unexpected probe output: {run.stdout[:120]!r} {run.stderr[:200]!r}",
    )
    if seed == "0":
        reference = run.stdout.strip()
    else:
        h.eq(f"across-processes:hashseed-{seed}:matches-seed-0", run.stdout.strip(), reference)

sys.exit(h.finish())
