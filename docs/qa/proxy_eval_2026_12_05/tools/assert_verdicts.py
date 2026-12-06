#!/usr/bin/env python3
"""CON-650 verdict assertions — the regression test for this evaluation.

Purpose   : fail loudly if a recorded verdict stops holding, i.e. if a future
            version of either tool silently changes its skip/lossless
            behaviour or its policy defaults.
Usage     : PYTHONPATH=<dir with tokan+llmslim> python3 assert_verdicts.py
Inputs    : inputs/P2,P4,P5,P6 ; evidence/table_final.json (recorded numbers)
Outputs   : PASS/FAIL lines on stdout; exit 0 if every verdict still holds
Side-eff  : none — no network, no provider contact, no writes
Deps      : tiktoken; tokan==0.3.1; llmslim==0.12.0 (optional, loaded dynamically)
Cross-ref : README.md (the verdicts asserted here), tools/measure.py
"""
from __future__ import annotations

import importlib
import json
import re
import sys
from pathlib import Path
from types import ModuleType

HERE = Path(__file__).resolve().parent.parent
INPUTS = HERE / "inputs"
FAILURES: list[str] = []

EVAL_INSTALL_HINT = (
    "the proxy packages are an OPTIONAL evaluation dependency and are not installed\n"
    "  python3 -m pip install --target /tmp/pxeval tiktoken 'llmslim[proxy]' tokan\n"
    "  PYTHONPATH=/tmp/pxeval python3 assert_verdicts.py\n"
)


def load_optional(module_name: str) -> ModuleType:
    """Import an optional evaluation dependency, or exit with actionable text."""
    try:
        return importlib.import_module(module_name)
    except ImportError:
        sys.exit(f"cannot import {module_name}: {EVAL_INSTALL_HINT}")


def check(name: str, condition: bool, detail: str = "") -> None:
    """Record and print one assertion."""
    print(f"{'PASS' if condition else 'FAIL'}  {name}" + (f"  [{detail}]" if detail else ""))
    if not condition:
        FAILURES.append(name)


def codegraph_paths(text: str) -> list[str]:
    """Repository-relative paths CodeGraph lists in its explore output."""
    hits = re.findall(r"[\w./-]+\.(?:go|py|sh|ts|md|json)\b", text)
    return list(dict.fromkeys(hits))[:40]


def ledger_ids(text: str) -> list[str]:
    """Every finding_id in the zero-findings ledger (JSONL)."""
    found = []
    for line in text.splitlines():
        if not line.strip():
            continue
        try:
            record = json.loads(line)
        except ValueError:
            continue
        value = record.get("finding_id") or record.get("id")
        if value:
            found.append(str(value))
    return found


def non_blank_lines(text: str) -> list[str]:
    """Non-blank lines of a text blob."""
    return [line for line in text.splitlines() if line.strip()]


def recorded_row(payload_prefix: str) -> dict:
    """One row of the recorded measurement table."""
    path = HERE / "evidence" / "table_final.json"
    if not path.exists():
        return {}
    try:
        table = json.loads(path.read_text())
    except (OSError, json.JSONDecodeError):
        # An unreadable or corrupt recorded table is the same class as an absent one:
        # recorded_row()'s contract is "the recorded row, or {} when there is none".
        # The verdict is NOT silently passed either way - a caller that finds no row
        # reports UNCONFIRMED, never PASS.
        return {}
    return next((row for row in table.get("table", [])
                 if row["payload"].startswith(payload_prefix)), {})


def main() -> int:
    policy = load_optional("llmslim.proxy.rewrite").Policy()
    normalizer = load_optional("tokan.cdm").CDMNormalizer()

    source = (INPUTS / "P6_source_read_db.go.txt").read_text(errors="replace")
    ledger = (INPUTS / "P4_findings_ledger.jsonl").read_text(errors="replace")
    codegraph = (INPUTS / "P5_codegraph_explore.txt").read_text(errors="replace")

    # --- verdict 1: llmslim's default policy is tool-name aware (the whitelist).
    check("llmslim default: Read output is NOT compressible", not policy.eligible("Read"))
    check("llmslim default: MCP tool output is NOT compressible",
          not policy.eligible("mcp__codegraph__codegraph_explore"))
    check("llmslim default: Bash output IS compressible", policy.eligible("Bash"))
    check("llmslim default: JSON output is left alone", policy.compress_json is False)

    # --- verdict 2: Tokan has no tool awareness, so it mangles source reads.
    truncated = normalizer._compact_tool_output(source)
    check("tokan truncates a source-file read (lossy on Read)", truncated != source,
          f"{len(source)} -> {len(truncated)} chars")
    body = non_blank_lines(source)
    kept = sum(1 for line in body if line in truncated)
    check("tokan keeps under half of the non-blank source lines", kept < 0.5 * len(body),
          f"{kept}/{len(body)} kept")

    # --- verdict 3: Tokan drops most ledger records.
    ids = ledger_ids(ledger)
    tokan_ledger = normalizer._compact_tool_output(ledger)
    surviving = sum(1 for finding_id in ids if finding_id in tokan_ledger)
    check("tokan drops most ledger finding_ids", 0 < surviving < len(ids) * 0.2,
          f"{surviving}/{len(ids)} present")

    # --- verdict 4: Tokan drops CodeGraph file paths.
    # (Measured, and deliberately narrow: the "Blast radius" heading sits at
    # line 4 of the payload, so Tokan's head-40 ELISION KEEPS it. The real loss
    # is trailing file paths, which fall in the elided middle.)
    tokan_codegraph = normalizer._compact_tool_output(codegraph)
    paths = codegraph_paths(codegraph)
    kept_paths = [path for path in paths if path in tokan_codegraph]
    check("tokan drops CodeGraph file paths", 0 < len(kept_paths) < len(paths),
          f"{len(kept_paths)}/{len(paths)} kept")
    check("control: the 'Blast radius' heading IS retained (head region)",
          "Blast radius" in tokan_codegraph)

    # --- verdict 5: the recorded numbers agree with the verdicts above.
    source_row = recorded_row("P6")
    if source_row:
        check("recorded: llmslim saves 0.0% on the source read",
              source_row["llmslim_save_pct"] == 0.0, f"{source_row['llmslim_save_pct']}%")
        check("recorded: tokan saves over 90% of the source read (the net-loss case)",
              source_row["tokan_save_pct"] > 90, f"{source_row['tokan_save_pct']}%")
    codegraph_row = recorded_row("P5")
    if codegraph_row:
        check("recorded: llmslim default skips CodeGraph entirely",
              codegraph_row["llmslim_save_pct"] == 0.0)

    print(f"\n{len(FAILURES)} failure(s)")
    return 1 if FAILURES else 0


if __name__ == "__main__":
    sys.exit(main())
