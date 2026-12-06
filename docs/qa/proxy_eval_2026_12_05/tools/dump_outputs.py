#!/usr/bin/env python3
"""CON-650 evidence dumper: write the exact bytes each proxy would forward.

Purpose   : materialise, per input payload, the exact text each proxy forwards
            (so the lossless claims are reviewable byte for byte) and record an
            N=3 determinism check (identical output bytes + token counts).
Usage     : PYTHONPATH=<dir with tokan+llmslim> python3 dump_outputs.py
Inputs    : inputs/P1..P6
Outputs   : outputs/{tokan,llmslim_default,llmslim_mcp_optin}/<payload> ,
            evidence/determinism.json
Side-eff  : writes only inside this evaluation directory; no network
Deps      : tiktoken; tokan==0.3.1; llmslim==0.12.0 (optional, loaded dynamically)
Cross-ref : README.md, tools/measure.py, MANIFEST.md
"""
from __future__ import annotations

import importlib
import json
import sys
from pathlib import Path
from types import ModuleType

import tiktoken

HERE = Path(__file__).resolve().parent.parent
INPUTS = HERE / "inputs"
ENC = tiktoken.get_encoding("cl100k_base")

EVAL_INSTALL_HINT = (
    "the proxy packages are an OPTIONAL evaluation dependency and are not installed\n"
    "  python3 -m pip install --target /tmp/pxeval tiktoken 'llmslim[proxy]' tokan\n"
    "  PYTHONPATH=/tmp/pxeval python3 dump_outputs.py\n"
)

#: (input file, the real tool that produces it in a session)
MAP = [
    ("P1_gate_run.log", "Bash"),
    ("P2_red_test_log.txt", "Bash"),
    ("P3_gotest_verdicts.txt", "Bash"),
    ("P4_findings_ledger.jsonl", "Read"),
    ("P5_codegraph_explore.txt", "mcp__codegraph__codegraph_explore"),
    ("P6_source_read_db.go.txt", "Read"),
]


def load_optional(module_name: str) -> ModuleType:
    """Import an optional evaluation dependency, or exit with actionable text."""
    try:
        return importlib.import_module(module_name)
    except ImportError:
        sys.exit(f"cannot import {module_name}: {EVAL_INSTALL_HINT}")


def count_tokens(text: str) -> int:
    """Token count with the cl100k_base BPE."""
    return len(ENC.encode(text, disallowed_special=()))


def tokan_forward(text: str) -> str:
    """The bytes Tokan forwards for a role=='tool' message."""
    return load_optional("tokan.cdm").CDMNormalizer()._compact_tool_output(text)


def llmslim_forward(text: str, tool: str, policy) -> str:
    """The bytes llmslim forwards for `tool` under `policy`."""
    if not policy.eligible(tool):
        return text
    result = load_optional("llmslim._tool_output").shorten_tool_output(
        text, keep_ratio=policy.keep_ratio, min_tokens=policy.min_tokens,
        min_keep=policy.min_keep, compress_json=policy.compress_json)
    return text if result is None else result[0]


def build_variants(tool: str) -> dict:
    """The three configurations being compared, as callables."""
    rewrite = load_optional("llmslim.proxy.rewrite")

    def default(text: str) -> str:
        return llmslim_forward(text, tool, rewrite.Policy())

    def mcp_optin(text: str) -> str:
        return llmslim_forward(text, tool, rewrite.Policy(mcp=True))

    return {"tokan": tokan_forward, "llmslim_default": default, "llmslim_mcp_optin": mcp_optin}


def main() -> int:
    determinism = {}
    for name, tool in MAP:
        source = (INPUTS / name).read_text(errors="replace")
        for variant, forward in build_variants(tool).items():
            outputs = [forward(source) for _ in range(3)]
            identical = len(set(outputs)) == 1
            target = HERE / "outputs" / variant
            target.mkdir(parents=True, exist_ok=True)
            (target / name).write_text(outputs[0])
            determinism[f"{variant}|{name}"] = {
                "identical": identical,
                "orig_tokens": count_tokens(source),
                "tokens": [count_tokens(out) for out in outputs],
            }
            print(f"{variant:20} {name:28} identical={identical} "
                  f"{count_tokens(source)}->{count_tokens(outputs[0])}t")

    (HERE / "evidence" / "determinism.json").write_text(json.dumps(determinism, indent=2) + "\n")
    unstable = [key for key, value in determinism.items() if not value["identical"]]
    print(f"\nN=3 determinism: {len(determinism) - len(unstable)}/{len(determinism)} identical")
    return 1 if unstable else 0


if __name__ == "__main__":
    sys.exit(main())
