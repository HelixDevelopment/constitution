#!/usr/bin/env python3
"""CON-650 measurement harness: what each proxy actually forwards, per payload.

Purpose   : measure, with the tools' OWN code and a real BPE tokenizer, the
            token count each proxy would forward for six REAL payloads taken
            from this repository, and whether the same question can still be
            answered from the forwarded form (lossless vs lossy).
Usage     : PYTHONPATH=<dir where tokan and llmslim are installed> \
              python3 measure.py [--json evidence/table_final.json]
Inputs    : inputs/P1..P6 (see MANIFEST.md for provenance)
Outputs   : a table on stdout; --json writes the machine-readable record
Side-eff  : writes only the --json path; no network, no provider contact
Deps      : tiktoken; tokan==0.3.1; llmslim==0.12.0 — the two proxies are
            OPTIONAL evaluation dependencies loaded dynamically (they are
            deliberately not a project dependency; see INTEGRATION.md)
Cross-ref : README.md (verdicts), tools/dump_outputs.py, tools/assert_verdicts.sh
"""
from __future__ import annotations

import importlib
import json
import re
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
    "  PYTHONPATH=/tmp/pxeval python3 measure.py\n"
)


def load_optional(module_name: str) -> ModuleType:
    """Import an optional evaluation dependency, or exit with actionable text."""
    try:
        return importlib.import_module(module_name)
    except ImportError:
        sys.exit(f"cannot import {module_name}: {EVAL_INSTALL_HINT}")


def count_tokens(text: str) -> int:
    """Token count with the cl100k_base BPE (gpt-4 / gpt-3.5 class)."""
    return len(ENC.encode(text, disallowed_special=()))


# --------------------------------------------------------------- extractors
def ledger_ids(text: str) -> list[str]:
    """Every finding_id in a zero-findings ledger (JSONL)."""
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


def test_names(text: str) -> list[str]:
    """Test names from a go-test verdict log (first whitespace field)."""
    names = []
    for line in text.splitlines():
        fields = line.split()
        if len(fields) >= 2:
            names.append(fields[0])
    return names[:80]


def symbols(text: str) -> list[str]:
    """Symbol names CodeGraph lists in its explore output."""
    hits = re.findall(r"^\s{0,4}[`*]*([A-Za-z_][\w.]{3,})\s*[`*]*\s*(?:—|\()", text, re.M)
    return list(dict.fromkeys(hits))


def code_paths(text: str) -> list[str]:
    """Repository-relative paths CodeGraph lists."""
    hits = re.findall(r"[\w./-]+\.(?:go|py|sh|ts|md|json)\b", text)
    return list(dict.fromkeys(hits))[:40]


def gate_lines(text: str, needle: str, prefix: str = "") -> list[str]:
    """Lines containing `needle` (optionally only those starting with `prefix`)."""
    return [line for line in text.splitlines() if needle in line and line.startswith(prefix)]


def failure_lines(text: str) -> list[str]:
    """Lines that carry a failure/error signal in a captured test log."""
    return [line for line in text.splitlines()
            if re.search(r"FAIL|Error|assert", line, re.I)]


# ------------------------------------------------------------------ probes
def all_present(extractor, what: str):
    """Probe: every extracted needle survives. Empty extraction is INVALID."""
    def probe(orig: str, comp: str):
        needles = extractor(orig)
        if not needles:
            return None, f"INVALID: extractor found 0 {what}"
        missing = [needle for needle in needles if needle not in comp]
        note = f"{len(needles) - len(missing)}/{len(needles)} {what}"
        if missing:
            note += f"; lost e.g. {missing[:3]}"
        return (not missing), note
    return probe


def count_recoverable(orig: str, comp: str):
    """Probe: the original line count is still derivable from the output."""
    total = len(orig.splitlines())
    if comp.count("\n") in (total - 1, total):
        return True, "count recoverable"
    if re.search(r"\b\d[\d,]*\s*(lines?|rows?|items?|records?|tokens?)\b", comp, re.I):
        return True, "count recoverable via an explicit marker"
    return False, "count NOT recoverable"


def byte_identical(orig: str, comp: str):
    """Probe: a source read must be reproduced byte for byte."""
    if orig == comp:
        return True, "byte-identical"
    return False, f"DIFFERS {len(orig)}->{len(comp)} chars"


def line_count_identical(orig: str, comp: str):
    """Probe: a source read must keep its line count."""
    return (len(comp.splitlines()) == len(orig.splitlines()),
            f"{len(comp.splitlines())}/{len(orig.splitlines())} lines")


def blast_radius_kept(orig: str, comp: str):
    """Probe: CodeGraph's dependency section survives."""
    return ("Blast radius" in comp), ("present" if "Blast radius" in comp else "LOST")


SPEC = {
    "P1_gate_run.log": [
        ("all rc markers", all_present(lambda t: gate_lines(t, "rc=", "### rc="), "rc markers")),
        ("all SUMMARY lines", all_present(lambda t: gate_lines(t, "SUMMARY"), "SUMMARY lines")),
        ("all FAIL lines", all_present(lambda t: gate_lines(t, "FAIL"), "FAIL lines")),
        ("line count recoverable", count_recoverable),
    ],
    "P2_red_test_log.txt": [
        ("all failure lines", all_present(failure_lines, "failure lines")),
        ("line count recoverable", count_recoverable),
    ],
    "P3_gotest_verdicts.txt": [
        ("test names (first 80)", all_present(test_names, "test names")),
        ("line count recoverable", count_recoverable),
    ],
    "P4_findings_ledger.jsonl": [
        ("all finding_ids", all_present(ledger_ids, "finding_ids")),
        ("line count recoverable", count_recoverable),
    ],
    "P5_codegraph_explore.txt": [
        ("all symbols", all_present(symbols, "symbols")),
        ("all paths", all_present(code_paths, "paths")),
        ("Blast radius section", blast_radius_kept),
    ],
    "P6_source_read_db.go.txt": [
        ("byte-identical", byte_identical),
        ("line count identical", line_count_identical),
    ],
}

# The REAL tool that produces each payload in an agent session: this is what
# decides whether llmslim's policy touches it at all.
PAYLOADS = [
    ("P1_gate_run.log", "P1 gate run log", "Bash"),
    ("P2_red_test_log.txt", "P2 captured RED test log", "Bash"),
    ("P3_gotest_verdicts.txt", "P3 go-test verdict log", "Bash"),
    ("P4_findings_ledger.jsonl", "P4 findings ledger", "Read"),
    ("P5_codegraph_explore.txt", "P5 CodeGraph explore", "mcp__codegraph__codegraph_explore"),
    ("P6_source_read_db.go.txt", "P6 source file read", "Read"),
]

#: llmslim's documented tool-definition overhead when a custom base URL
#: disables Claude Code's deferred tool search (llmslim/proxy/cli.py:26-28).
TOOL_DEF_OVERHEAD = 7100


def tokan_forward(text: str) -> str:
    """The bytes Tokan forwards for a role=='tool' message (no tool awareness)."""
    normalizer = load_optional("tokan.cdm").CDMNormalizer()
    return normalizer._compact_tool_output(text)


def llmslim_forward(text: str, tool: str, policy) -> tuple[str, str]:
    """The bytes llmslim forwards, honouring its real policy gate."""
    if not policy.eligible(tool):
        return text, "SKIPPED (tool not on the compressible list)"
    shorten = load_optional("llmslim._tool_output").shorten_tool_output
    result = shorten(text, keep_ratio=policy.keep_ratio, min_tokens=policy.min_tokens,
                    min_keep=policy.min_keep, compress_json=policy.compress_json)
    if result is None:
        return text, "no-op (below min_tokens, or JSON left alone)"
    return result[0], f"compressed {result[1]}->{result[2]}t"


def default_policy():
    """llmslim's shipped default policy (mcp off, JSON untouched)."""
    return load_optional("llmslim.proxy.rewrite").Policy()


def score(orig: str, comp: str, name: str):
    """(probe results, passed, total-valid) for one compressed form."""
    results, passed, total = {}, 0, 0
    for label, probe in SPEC[name]:
        ok, note = probe(orig, comp)
        results[label] = {"ok": ok, "note": note}
        if ok is not None:
            total += 1
            passed += 1 if ok else 0
    return results, passed, total


def main(argv: list[str]) -> int:
    rows = []
    print(f"{'payload':26} {'producer tool':36} {'orig':>7} | "
          f"{'tokan':>7} {'save':>6} {'lossless':>8} | {'llmslim':>7} {'save':>6} {'lossless':>8}")
    print("-" * 128)
    for name, label, tool in PAYLOADS:
        orig = (INPUTS / name).read_text(errors="replace")
        orig_tokens = count_tokens(orig)
        tokan_text = tokan_forward(orig)
        llmslim_text, action = llmslim_forward(orig, tool, default_policy())
        t_probes, t_ok, t_tot = score(orig, tokan_text, name)
        l_probes, l_ok, l_tot = score(orig, llmslim_text, name)
        tokan_tokens = count_tokens(tokan_text)
        llmslim_tokens = count_tokens(llmslim_text)
        rows.append({
            "payload": label, "file": name, "producer_tool": tool,
            "orig_tokens": orig_tokens,
            "tokan_tokens": tokan_tokens,
            "tokan_save_pct": round(100 * (orig_tokens - tokan_tokens) / orig_tokens, 1),
            "tokan_lossless": f"{t_ok}/{t_tot}", "tokan_probes": t_probes,
            "llmslim_tokens": llmslim_tokens,
            "llmslim_save_pct": round(100 * (orig_tokens - llmslim_tokens) / orig_tokens, 1),
            "llmslim_lossless": f"{l_ok}/{l_tot}", "llmslim_probes": l_probes,
            "llmslim_action": action,
        })
        print(f"{label:26} {tool[:36]:36} {orig_tokens:>7} | {tokan_tokens:>7} "
              f"{rows[-1]['tokan_save_pct']:>5.1f}% {t_ok}/{t_tot:>6} | {llmslim_tokens:>7} "
              f"{rows[-1]['llmslim_save_pct']:>5.1f}% {l_ok}/{l_tot:>6}")
        for probe_name, value in list(t_probes.items()) + list(l_probes.items()):
            if value["ok"] is False:
                print(f"      LOST: {probe_name} -> {value['note']}")

    saved_llmslim = sum(r["orig_tokens"] - r["llmslim_tokens"] for r in rows)
    saved_tokan = sum(r["orig_tokens"] - r["tokan_tokens"] for r in rows)
    p3 = next(r for r in rows if r["payload"].startswith("P3"))
    per_request = p3["orig_tokens"] - p3["llmslim_tokens"]
    print(f"\nbreak-even vs the ~{TOOL_DEF_OVERHEAD}-token/request tool-definition overhead")
    print(f"  tokens saved once across all 6 payloads: llmslim {saved_llmslim}, tokan {saved_tokan}")
    print(f"  one large build log kept compressed in history: {per_request:+d} saved/request "
          f"=> net {per_request - TOOL_DEF_OVERHEAD:+d}/request")
    print(f"  a session with no Bash log at all:             {-TOOL_DEF_OVERHEAD:+d}/request (LOSS)")

    record = {"table": rows, "tool_def_overhead": TOOL_DEF_OVERHEAD,
              "saved_llmslim": saved_llmslim, "saved_tokan": saved_tokan,
              "p3_net_per_request": per_request - TOOL_DEF_OVERHEAD}
    if "--json" in argv:
        target = Path(argv[argv.index("--json") + 1])
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(json.dumps(record, indent=2) + "\n")
        print(f"\nwrote {target}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
