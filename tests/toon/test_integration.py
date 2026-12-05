#!/usr/bin/env python3
"""test_integration.py -- integration class: a REAL caller builds a REAL prompt payload, and the CLI works.

Integration class (§11.4.27(A)/§11.4.289): no doubles are used for the system under test. The "system"
here is the module plus the official encoder plus the shell entry point, driven end to end over THIS
repository's own artefacts -- the §11.4.261 findings ledger and the §11.4.93 tracker rows -- because
that is what a caller would actually embed in a prompt.

What is asserted
    1. A caller takes the repository's real findings-ledger rows, encodes them for a prompt, and gets
       text that (a) decodes back to the identical rows, (b) is smaller than compact JSON under a real
       tokenizer (skipped with a reason if tiktoken is absent -- never a fake PASS), and (c) is a
       genuine TOON table, not a relabelled JSON blob.
    2. The tracker rows take the same path, including a keyed-uniform aggregate.
    3. The CLI is a working entry point: `encode` then `decode` round-trips through files, `check`
       reports PASS, and a payload that cannot be represented exits 2 with a REFUSED verdict.
    4. The fallback path produces a working request body when TOON refuses: valid JSON that still
       carries the caller's data.

Run: python3 -B tests/toon/test_integration.py
"""

from __future__ import annotations

import json
import os
import re
import sqlite3
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # python3 -I drops the script's dir
from toon_testlib import Harness, load_module, module_dir, require_encoder  # noqa: E402 - path fix above must run first

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
T = load_module()
require_encoder("integration")  # absent toon_format => SKIP reason=artifact_not_yet_built (D15)
h = Harness("integration", T.ToonUnsupportedError)

LEDGER = REPO / "docs" / "findings" / "zero_findings_ledger.jsonl"
TRACKER = REPO / "docs" / "workable_items.db"
CLI = module_dir() / "toon_payload.py"


def ledger_rows(limit: int = 100) -> list[dict]:
    rows = [
        json.loads(line) for line in LEDGER.read_text(encoding="utf-8").splitlines() if line.strip()
    ]
    return rows[:limit]


# --------------------------------------------------------------------------------------------------
# 1. The caller path: real ledger rows -> prompt payload
# --------------------------------------------------------------------------------------------------

rows = ledger_rows(100)
h.eq("caller:ledger-rows-available", len(rows), 100)

rec = T.encode_for_prompt(rows)
h.eq("caller:ledger-chooses-toon", rec.fmt, "toon")
h.eq("caller:ledger-lossless", T.from_toon(rec.text), rows)
# A real TOON root table opens with a bracketed declared length and a field list (`[100]{...}:`).
# A JSON blob relabelled as TOON can satisfy neither.
h.check(
    "caller:ledger-is-a-toon-table",
    re.match(r"^\[\d+\]\{", rec.text) is not None,
    f"first line: {rec.text.splitlines()[0][:120]!r}",
)

try:
    import tiktoken  # noqa: PLC0415 - optional: the token-level assertion needs a real tokenizer

    enc = tiktoken.get_encoding("cl100k_base")
    count = lambda s: len(enc.encode(s))  # noqa: E731 - one-line counter for the assertion
    measured = T.encode_for_prompt(rows, token_counter=count)
    h.eq("caller:ledger-measured-chooses-toon", measured.fmt, "toon")
    json_tokens = count(T.to_json_compact(rows))
    h.check(
        "caller:ledger-measured-is-smaller",
        (measured.tokens or 0) < json_tokens,
        f"toon={measured.tokens} json={json_tokens}",
    )
except ImportError as exc:
    # Honest, machine-readable skip: the assertion above cannot run without a real tokenizer.
    print(f"SKIP integration: token-level assertion (tiktoken unavailable: {exc})")

# --------------------------------------------------------------------------------------------------
# 2. The tracker path, including the keyed-uniform aggregate shape
# --------------------------------------------------------------------------------------------------

if TRACKER.exists():
    con = sqlite3.connect(TRACKER)
    con.row_factory = sqlite3.Row
    items = [
        dict(r)
        for r in con.execute(
            "select atm_id, type, status, severity, title, logic_group from items "
            "order by atm_id limit 40"
        )
    ]
    agg_rows = [
        dict(r)
        for r in con.execute(
            "select type, status, count(*) as n from items group by type, status order by type, status"
        )
    ]
    con.close()

    h.check("caller:tracker-rows-available", len(items) > 0, str(len(items)))
    rec = T.encode_for_prompt(items)
    h.eq("caller:tracker-chooses-toon", rec.fmt, "toon")
    h.eq("caller:tracker-lossless", T.from_toon(rec.text), items)

    grouped: dict[str, list[dict]] = {}
    for row in agg_rows:
        grouped.setdefault(row["type"], []).append({"status": row["status"], "n": row["n"]})
    rec = T.encode_for_prompt(grouped)
    h.eq("caller:keyed-uniform-chooses-toon", rec.fmt, "toon")
    h.eq("caller:keyed-uniform-lossless", T.from_toon(rec.text), grouped)
else:  # pragma: no cover - the tracker is part of this repository
    h.check("caller:tracker-rows-available", False, f"missing {TRACKER}")

# --------------------------------------------------------------------------------------------------
# 3. The CLI as an entry point
# --------------------------------------------------------------------------------------------------

with tempfile.TemporaryDirectory() as tmp:
    tmpdir = Path(tmp)
    src = tmpdir / "payload.json"
    toon = tmpdir / "payload.toon"
    back = tmpdir / "back.json"
    src.write_text(json.dumps(rows), encoding="utf-8")

    enc_run = subprocess.run(
        [sys.executable, "-B", str(CLI), "encode", "--in", str(src), "--out", str(toon)],
        capture_output=True,
        text=True,
        timeout=120,
    check=False, )
    h.eq("cli:encode-exit", enc_run.returncode, 0)
    h.check("cli:encode-report", "FORMAT: toon" in enc_run.stderr, enc_run.stderr[:200])
    h.check("cli:encode-wrote-file", toon.exists() and toon.stat().st_size > 0)

    dec_run = subprocess.run(
        [sys.executable, "-B", str(CLI), "decode", "--in", str(toon), "--out", str(back)],
        capture_output=True,
        text=True,
        timeout=120,
    check=False, )
    h.eq("cli:decode-exit", dec_run.returncode, 0)
    h.check("cli:decode-verdict", "VERDICT: PASS" in dec_run.stderr, dec_run.stderr[:200])
    h.eq("cli:roundtrip-through-files", json.loads(back.read_text(encoding="utf-8")), rows)

    chk_run = subprocess.run(
        [sys.executable, "-B", str(CLI), "check", "--in", str(src)],
        capture_output=True,
        text=True,
        timeout=120,
    check=False, )
    h.eq("cli:check-exit", chk_run.returncode, 0)
    h.check("cli:check-verdict", "VERDICT: PASS round-trip" in chk_run.stderr, chk_run.stderr[:200])

    bad = tmpdir / "bad.json"
    bad.write_text('{"v": "\\ud800"}', encoding="utf-8")  # a lone surrogate: unrepresentable
    ref_run = subprocess.run(
        [sys.executable, "-B", str(CLI), "check", "--in", str(bad)],
        capture_output=True,
        text=True,
        timeout=120,
    check=False, )
    h.eq("cli:refusal-exit", ref_run.returncode, 2)
    h.check("cli:refusal-verdict", "VERDICT: REFUSED unpaired_surrogate" in ref_run.stderr,
            ref_run.stderr[:200])

    self_run = subprocess.run(
        [sys.executable, "-B", str(CLI), "selftest"], capture_output=True, text=True, timeout=120
    , check=False)
    h.eq("cli:selftest-exit", self_run.returncode, 0)
    h.check("cli:selftest-verdict", "VERDICT: PASS selftest" in self_run.stderr, self_run.stderr[:300])

# --------------------------------------------------------------------------------------------------
# 4. The fallback still produces a working request body
# --------------------------------------------------------------------------------------------------

refused_payload = {"rows": rows[:3], "cursor": (1, 2)}  # tuple: refused by the gate, JSON can carry it
rec = T.encode_for_prompt(refused_payload)
h.eq("fallback:fmt", rec.fmt, "json")
h.eq("fallback:reason", rec.reason, "unsupported_shape")
h.eq("fallback:refusal", rec.refusal, "unsupported_type")
decoded = json.loads(rec.text)
h.eq("fallback:carries-rows", decoded["rows"], rows[:3])
h.eq("fallback:carries-cursor-as-array", decoded["cursor"], [1, 2])

sys.exit(h.finish())
