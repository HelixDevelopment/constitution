#!/usr/bin/env python3
# ============================================================================
# p4_bench_harness.py — deterministic TIER-1/TIER-2 vs grep+read efficiency benchmark
# ============================================================================
# Purpose      Measure, for ONE fixed query set over THIS repository, the answer-artifact bytes an
#              agent consumes when it answers through CodeGraph (structural) or grep+read, and score
#              BOTH routes for correctness against mechanically derived ground truth.
#              Exists because a reduction figure reported without the wrong-answer list is the exact
#              bluff the prior benchmark (docs/research/lumen_benchmark_20260925/RESULTS_v2.md) warned
#              about: reduction is computed ONLY over queries both routes answered correctly.
# Usage        python3 docs/mission/v74/p4_bench_harness.py [--json OUT]
# Inputs       the repo at the script's own git toplevel; .codegraph/codegraph.db (read-only).
# Outputs      a compact table on stdout + a summary block; --json writes the full record.
# Side effects none. CodeGraph is opened READ-ONLY; grep/sed only read.
# Dependencies python3 stdlib, the `codegraph` CLI, git, grep, sed.
# Cross-refs   Constitution §11.4.275(D) (deterministic benchmark, reduction over both-correct only,
#              wrong answers listed by ID), §11.4.273 (control needles), §11.4.78 (CodeGraph).
#
# Classification: universal (§11.4.17). Evidence: docs/mission/v74/P4_codegraph_lumen_efficiency.md.
"""Ground truth is derived MECHANICALLY (grep for the definition pattern), never typed by hand.

A route is credited only when its answer reproduces the ground-truth file. Reduction is computed
over BOTH-CORRECT queries only; wrong answers are listed by ID.
"""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import json
import os
import re
import subprocess
import sys

ROOT = subprocess.run(
    ["git", "rev-parse", "--show-toplevel"],
    capture_output=True,
    text=True,
    check=False,
    cwd=os.path.dirname(os.path.abspath(__file__)),
).stdout.strip()

READ_CAP = 40  # lines an agent must open to confirm a grep hit
TIMEOUT = 120
IDX_PATTERN = r"(\S+\.(?:py|go|sh|yaml)):(\d+)"
INCLUDES = ["--include=*.py", "--include=*.sh", "--include=*.go", "--include=*.yaml"]

# Four classes, chosen to expose the SHELL BLIND SPOT (CodeGraph ships no bash grammar) as well as
# the classes it is strong on. EVERY symbol below was verified to have a real definition by grep
# before being added (a symbol that does not exist would make the benchmark vacuous, §11.4.6).
QUERIES = [
    # id, class, symbol, definition-pattern (None = not scored against a pattern)
    ("Q01", "python-define", "_strip_jsonc", r"^\s*def _strip_jsonc\b"),
    ("Q02", "python-define", "desired_json", r"^\s*def desired_json\b"),
    ("Q03", "python-define", "merge_json", r"^\s*def merge_json\b"),
    ("Q04", "shell-define", "safe_rm_rf", r"^safe_rm_rf\s*\(\)"),
    ("Q05", "shell-define", "ui_step", r"^ui_step\s*\(\)"),
    ("Q06", "shell-define", "ui_summary", r"^ui_summary\s*\(\)"),
    ("Q07", "go-define", "cmdVerify", r"^func cmdVerify\b"),
    ("Q08", "go-define", "splitPositional", r"^func splitPositional\b"),
    ("Q09", "go-define", "buildRecord", r"^func buildRecord\b"),
]


def run(cmd, timeout=TIMEOUT):
    """Run a read-only command; return (rc, stdout). Never raises on failure, timeout or non-zero."""
    try:
        proc = subprocess.run(
            cmd,
            cwd=ROOT,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        return proc.returncode, proc.stdout
    except subprocess.TimeoutExpired:
        return 124, ""


def grep_ground_truth(pattern):
    """Definition file set from grep - the independent oracle for `define` questions."""
    _rc, out = run(["grep", "-rnE", pattern, *INCLUDES, "."])
    files = set()
    for line in out.splitlines():
        match = re.match(r"^\./([^:]+):(\d+):", line)
        if match:
            files.add(match.group(1))
    return files


def codegraph_answer(symbol):
    """TIER-1 attempt: ask CodeGraph where the symbol is defined; return raw text + file refs."""
    _rc, out = run(["codegraph", "query", symbol])
    refs = [match.group(0) for match in re.finditer(r"\S+\.(?:py|go|sh|yaml):\d+", out)]
    return out, refs


def grep_read_answer(pattern):
    """grep+read route: locate with grep, then open the region to confirm."""
    _rc, out = run(["grep", "-rnE", pattern, *INCLUDES, "."])
    used = len(out.encode())
    first_file = None
    for line in out.splitlines():
        match = re.match(r"^\./([^:]+):(\d+):", line)
        if match:
            first_file = match.group(1)
            line_no = int(match.group(2))
            _rc2, segment = run(
                [
                    "sed",
                    "-n",
                    f"{max(1, line_no - 3)},{line_no + READ_CAP}p",
                    first_file,
                ],
            )
            used += len(segment.encode())
            break
    return first_file, used


def main():
    rows = []
    ok_codegraph = ok_grep = 0
    both_correct = []
    detail = []

    for qid, klass, symbol, pattern in QUERIES:
        truth = grep_ground_truth(pattern)
        raw, refs = codegraph_answer(symbol)
        cg_bytes = len(raw.encode())
        cg_correct = (
            any(ref.split(":")[0].lstrip("./") in truth for ref in refs)
            if truth
            else None
        )

        grep_file, gr_bytes = grep_read_answer(pattern)
        gr_correct = (grep_file in truth) if truth else None

        ok_codegraph += 1 if cg_correct else 0
        ok_grep += 1 if gr_correct else 0
        if cg_correct and gr_correct:
            both_correct.append((qid, cg_bytes, gr_bytes))

        rows.append((qid, klass, symbol, cg_bytes, gr_bytes, cg_correct, gr_correct))
        detail.append(
            {
                "id": qid,
                "class": klass,
                "symbol": symbol,
                "ground_truth_files": sorted(truth),
                "codegraph_refs": refs[:3],
                "codegraph_bytes": cg_bytes,
                "codegraph_correct": cg_correct,
                "grep_first_file": grep_file,
                "grep_bytes": gr_bytes,
                "grep_correct": gr_correct,
            }
        )

    total = len(rows)
    cg_wrong = [row[0] for row in rows if row[5] is False]
    gr_wrong = [row[0] for row in rows if row[6] is False]
    all_cg = sum(row[3] for row in rows)
    all_gr = sum(row[4] for row in rows)
    both_cg = sum(item[1] for item in both_correct)
    both_gr = sum(item[2] for item in both_correct)
    red_both = (1 - both_cg / both_gr) * 100 if both_gr else 0.0
    red_all = (1 - all_cg / all_gr) * 100 if all_gr else 0.0

    print("id   class            symbol                 cg_bytes  gr_bytes  cg      gr")
    for row in rows:
        print(
            f"{row[0]:<4} {row[1]:<16} {row[2][:22]:<22} {row[3]:>8} {row[4]:>9}  {row[5]!s:<7} {row[6]!s}"
        )
    print()
    print("SUMMARY")
    print(f"  queries                : {total}")
    print(f"  codegraph correct      : {ok_codegraph}/{total}")
    print(f"  grep+read correct      : {ok_grep}/{total}")
    print(
        f"  BOTH-correct ids       : {len(both_correct)} -> {[item[0] for item in both_correct]}"
    )
    print(
        f"  bytes both-correct     : cg={both_cg} gr={both_gr} -> reduction {red_both:.1f}%"
    )
    print(
        f"  bytes all queries      : cg={all_cg} gr={all_gr} -> reduction {red_all:.1f}% (NOT evidence)"
    )
    print("  codegraph WRONG ids    : {}".format(cg_wrong or "none"))
    print("  grep+read WRONG ids    : {}".format(gr_wrong or "none"))

    if "--json" in sys.argv:
        out_path = sys.argv[sys.argv.index("--json") + 1]
        with open(out_path, "w", encoding="utf-8") as handle:
            json.dump(
                {
                    "queries": detail,
                    "n": total,
                    "codegraph_correct": ok_codegraph,
                    "grep_correct": ok_grep,
                    "both_correct_ids": [item[0] for item in both_correct],
                    "bytes_both_codegraph": both_cg,
                    "bytes_both_grep": both_gr,
                    "reduction_both_correct_pct": round(red_both, 1),
                    "reduction_all_queries_pct": round(red_all, 1),
                    "codegraph_wrong_ids": cg_wrong,
                    "grep_wrong_ids": gr_wrong,
                },
                handle,
                indent=2,
            )
        print(f"wrote {out_path}")


if __name__ == "__main__":
    main()
