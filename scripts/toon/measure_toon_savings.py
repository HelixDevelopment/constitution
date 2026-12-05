#!/usr/bin/env python3
"""measure_toon_savings.py -- JSON vs TOON token counts measured on THIS repository's own payloads.

Purpose
    Answer the only question that decides whether TOON is worth a dependency: does it spend fewer
    tokens than compact JSON on the payloads WE actually build, measured with a REAL tokenizer rather
    than quoted from a vendor benchmark (§11.4.6 measured-not-asserted, §11.4.289 live evidence).

    For every payload in the corpus it reports four encodings of the SAME data -- compact JSON, indented
    JSON, and TOON with each of the three delimiters the spec defines -- and verifies that each TOON
    encoding decodes back to the identical value before its count is allowed into the table. An
    encoding that fails the round-trip is reported as INVALID rather than measured, because a token
    count of a lossy encoding is not a saving (§11.4.201).

Usage
    scripts/toon/measure_toon_savings.py [--corpus FILE] [--repo ROOT]
                                         [--tokenizer cl100k_base|o200k_base]
                                         [--json-out FILE] [--iterations N] [--quiet]

    The corpus is consumer-owned DATA (§11.4.35): `scripts/toon/toon_measure_corpus.json` by default,
    editable by any consuming project without touching this code.

Inputs
    The corpus file (payload specs: jsonl / json / sqlite, with optional `limit`, `query`, `group_by`)
    and the files it names, resolved against `--repo` (default: the repository this script lives in).

Outputs
    stdout: a Markdown table (per payload, then a weighted total) plus a verdict line.
    `--json-out`: the same numbers as machine-readable captured evidence (§11.4.69).
    Exit 0 all payloads measured and round-tripped | 1 a payload failed to load or failed its
    round-trip | 2 environment error (missing corpus, missing tokenizer, missing payload file).

Side-effects
    Read-only on the repository. Writes nothing except the optional `--json-out` file. No network.

Dependencies
    Python 3.10+, `tiktoken` (a real BPE tokenizer: the counts must come from a tokenizer, never from a
    byte/4 heuristic), and `toon-format` via `scripts/toon/toon_payload.py`.

    Honest tokenizer note (§11.4.6): the models we prompt are served by several vendors and no single
    public BPE reproduces every vendor's counts exactly. cl100k_base/o200k_base are OpenAI BPEs; they
    are used here as a STABLE COMMON YARDSTICK applied identically to both encodings, so the RELATIVE
    saving is meaningful even where an absolute count for a non-OpenAI model would differ. Absolute
    numbers are never claimed as a vendor's billing figure.

Cross-references
    §11.4.141 (token efficiency), §11.4.6, §11.4.50 (determinism: every count is taken `--iterations`
    times and must be byte-identical), §11.4.69 (captured evidence), §11.4.35 (consumer data).
    Module under measurement: `scripts/toon/toon_payload.py`.
    Evaluation record: `docs/qa/toon_evaluation_2026-12-04/README.md`.
"""

from __future__ import annotations

import argparse
import json
import os
import sqlite3
import statistics
import sys
import time
from collections.abc import Callable
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent
DEFAULT_CORPUS = HERE / "toon_measure_corpus.json"

#: Delimiters the spec defines (§11.1). All three are measured because the best one is tokenizer- and
#: payload-dependent, and the official README's "tabs often tokenize better" claim is not universal.
DELIMS = ("comma", "tab", "pipe")


def _fail(msg: str, code: int = 2) -> int:
    sys.stderr.write(f"MEASURE: {msg}\n")
    return code


def load_corpus(path: Path, repo: Path) -> list[dict[str, Any]]:
    """Load the corpus, resolve every named file, and return ready-to-measure payloads."""
    doc = json.loads(path.read_text(encoding="utf-8"))
    payloads: list[dict[str, Any]] = []
    for spec in doc["payloads"]:
        target = (repo / spec["path"]).resolve()
        if not target.exists():
            raise FileNotFoundError(f"payload {spec['name']}: {spec['path']} does not exist under {repo}")
        kind = spec["kind"]
        if kind == "jsonl":
            rows = [
                json.loads(line)
                for line in target.read_text(encoding="utf-8").splitlines()
                if line.strip()
            ]
            if spec.get("limit"):
                rows = rows[: int(spec["limit"])]
            data: Any = rows
            shape = f"array of {len(rows)} objects"
        elif kind == "json":
            data = json.loads(target.read_text(encoding="utf-8"))
            shape = "object" if isinstance(data, dict) else type(data).__name__
        elif kind == "sqlite":
            con = sqlite3.connect(target)
            con.row_factory = sqlite3.Row
            rows = [dict(r) for r in con.execute(spec["query"])]
            con.close()
            if spec.get("group_by"):
                key = spec["group_by"]
                grouped: dict[str, list[dict[str, Any]]] = {}
                for row in rows:
                    grouped.setdefault(str(row.pop(key)), []).append(row)
                data = grouped
                shape = f"object of {len(grouped)} uniform tables"
            else:
                data = rows
                shape = f"array of {len(rows)} objects"
        else:
            raise ValueError(f"payload {spec['name']}: unknown kind {kind!r}")
        rows_n = len(data) if isinstance(data, (list, dict)) else 1
        payloads.append(
            {
                "name": spec["name"],
                "why": spec.get("why", ""),
                "kind": kind,
                "shape": shape,
                "rows": rows_n,
                "data": data,
            }
        )
    return payloads


def make_counter(name: str) -> Callable[[str], int]:
    """Return a real BPE token counter. A missing tokenizer is an environment error, never a guess."""
    try:
        import tiktoken  # noqa: PLC0415 - optional heavy dependency, resolved on demand
    except Exception as exc:  # noqa: BLE001 - any import failure is the reason this counter is unavailable, and it is named
        raise RuntimeError(
            f"tiktoken is required (pip install tiktoken): {type(exc).__name__}: {exc}"
        ) from None
    try:
        enc = tiktoken.get_encoding(name)
    except Exception as exc:  # noqa: BLE001 - any loader failure becomes a named refusal, never a traceback
        raise RuntimeError(f"unknown tiktoken encoding {name!r}: {exc}") from None
    return lambda text: len(enc.encode(text))


def deterministic(fn: Callable[[], str], iterations: int) -> tuple[str, list[int]]:
    """Run `fn` `iterations` times; every byte must match (§11.4.50). Returns the text and each length."""
    outs = [fn() for _ in range(iterations)]
    if len({len(o) for o in outs}) != 1 or len(set(outs)) != 1:
        raise ValueError(f"non-deterministic encoding across {iterations} iterations")
    return outs[0], [len(o) for o in outs]


def measure_payload(payload: dict[str, Any], count: Callable[[str], int], iterations: int) -> dict[str, Any]:
    """Measure one payload. Raises on any round-trip failure: a lossy encoding is never scored."""
    sys.path.insert(0, str(HERE))
    import toon_payload  # noqa: PLC0415 - sibling module, resolved after sys.path fix

    data = payload["data"]
    json_compact = toon_payload.to_json_compact(data)
    json_pretty = json.dumps(data, indent=2, ensure_ascii=False)

    row: dict[str, Any] = {
        "name": payload["name"],
        "why": payload["why"],
        "kind": payload["kind"],
        "shape": payload["shape"],
        "rows": payload["rows"],
        "tokens": {},
        "bytes": {},
        "roundtrip": {},
    }
    for fmt, text in (("json_compact", json_compact), ("json_pretty", json_pretty)):
        # Determinism of the BASELINE too: json.dumps is called twice here and must agree byte for byte.
        again = toon_payload.to_json_compact(data) if fmt == "json_compact" else json.dumps(
            data, indent=2, ensure_ascii=False
        )
        if again != text:
            raise ValueError(f"{payload['name']}: {fmt} is not deterministic")
        row["tokens"][fmt] = count(text)
        row["bytes"][fmt] = len(text.encode("utf-8"))
        row["roundtrip"][fmt] = json.loads(text) == json.loads(json_compact)

    t0 = time.perf_counter()
    for delim in DELIMS:
        key = f"toon_{delim}"
        text, _lengths = deterministic(
            lambda d=delim: toon_payload.to_toon(data, delimiter=d), iterations
        )
        decoded = toon_payload.from_toon(text)
        if decoded != data:
            raise ValueError(f"{payload['name']}: {key} does not round-trip; refusing to score it")
        row["tokens"][key] = count(text)
        row["bytes"][key] = len(text.encode("utf-8"))
        row["roundtrip"][key] = True
    row["encode_ms"] = round((time.perf_counter() - t0) * 1000 / len(DELIMS), 3)

    best = min(DELIMS, key=lambda d: row["tokens"][f"toon_{d}"])
    row["best_delimiter"] = best
    row["best_toon_tokens"] = row["tokens"][f"toon_{best}"]
    base = row["tokens"]["json_compact"]
    row["saving_vs_json_compact_pct"] = round(100.0 * (1 - row["best_toon_tokens"] / base), 1)
    row["saving_vs_json_pretty_pct"] = round(
        100.0 * (1 - row["best_toon_tokens"] / row["tokens"]["json_pretty"]), 1
    )
    return row


def render_table(rows: list[dict[str, Any]], tokenizer: str) -> str:
    head = (
        f"# TOON vs JSON token measurement ({tokenizer})\n\n"
        "Captured by `scripts/toon/measure_toon_savings.py`; one row per payload, best-of-three TOON "
        "delimiter, every encoding round-trip-verified before it is scored.\n\n"
        "| payload | shape | rows | JSON compact | JSON pretty | TOON (best) | best delim "
        "| vs JSON compact | vs JSON pretty |\n"
        "| --- | --- | ---: | ---: | ---: | ---: | --- | ---: | ---: |"
    )
    lines = [head]
    for r in rows:
        lines.append(
            f"| `{r['name']}` | {r['shape']} | {r['rows']} | {r['tokens']['json_compact']:,} "
            f"| {r['tokens']['json_pretty']:,} | {r['best_toon_tokens']:,} | {r['best_delimiter']} "
            f"| {r['saving_vs_json_compact_pct']:+.1f}% | {r['saving_vs_json_pretty_pct']:+.1f}% |"
        )
    tot_j = sum(r["tokens"]["json_compact"] for r in rows)
    tot_p = sum(r["tokens"]["json_pretty"] for r in rows)
    tot_t = sum(r["best_toon_tokens"] for r in rows)
    lines.append(
        f"| **TOTAL** | weighted | {sum(r['rows'] for r in rows):,} | {tot_j:,} | {tot_p:,} | {tot_t:,} "
        f"| — | {100.0 * (1 - tot_t / tot_j):+.1f}% | {100.0 * (1 - tot_t / tot_p):+.1f}% |"
    )
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(
        prog="measure_toon_savings.py",
        description="Measure JSON vs TOON token counts on this repository's own payloads.",
    )
    ap.add_argument("--corpus", default=str(DEFAULT_CORPUS))
    ap.add_argument("--repo", default=str(HERE.parent.parent))
    ap.add_argument("--tokenizer", default="cl100k_base", help="tiktoken encoding name")
    ap.add_argument("--iterations", type=int, default=3, help="determinism repeats per encoding (§11.4.50)")
    ap.add_argument("--json-out", default="")
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args(argv)

    corpus_path = Path(args.corpus)
    repo = Path(args.repo)
    if not corpus_path.exists():
        return _fail(f"corpus not found: {corpus_path}")
    if args.iterations < 1:
        return _fail("--iterations must be >= 1")
    try:
        count = make_counter(args.tokenizer)
    except RuntimeError as exc:
        return _fail(str(exc))

    try:
        payloads = load_corpus(corpus_path, repo)
    except (FileNotFoundError, ValueError, json.JSONDecodeError, sqlite3.Error) as exc:
        return _fail(f"corpus error: {exc}")

    rows: list[dict[str, Any]] = []
    for payload in payloads:
        try:
            row = measure_payload(payload, count, args.iterations)
        except Exception as exc:  # noqa: BLE001 - a failed payload must name itself, not abort the whole table silently
            return _fail(f"{payload['name']}: {type(exc).__name__}: {exc}", 1)
        rows.append(row)
        if not args.quiet:
            sys.stderr.write(
                f"measured {row['name']}: {row['tokens']['json_compact']:,} -> "
                f"{row['best_toon_tokens']:,} tokens ({row['saving_vs_json_compact_pct']:+.1f}%)\n"
            )

    print(render_table(rows, args.tokenizer))
    wins = [r for r in rows if r["best_toon_tokens"] < r["tokens"]["json_compact"]]
    losses = [r for r in rows if r["best_toon_tokens"] >= r["tokens"]["json_compact"]]
    print()
    print(
        f"VERDICT: {'PASS' if wins else 'FAIL'} — TOON is smaller on {len(wins)}/{len(rows)} payloads "
        f"and not smaller on {len(losses)}/{len(rows)} "
        f"({', '.join(r['name'] for r in losses) or 'none'})."
    )
    print(f"TOKENIZER: {args.tokenizer} (tiktoken); iterations={args.iterations}; determinism enforced")
    spread = statistics.mean([r["encode_ms"] for r in rows])
    print(f"ENCODE: mean {spread:.3f} ms per TOON encoding (encode + verify decode)")

    if args.json_out:
        out = Path(args.json_out)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(
            json.dumps(
                {
                    "schema": 1,
                    "tool": "measure_toon_savings.py",
                    "tokenizer": args.tokenizer,
                    "iterations": args.iterations,
                    "corpus": str(corpus_path),
                    "rows": rows,
                    "totals": {
                        "json_compact": sum(r["tokens"]["json_compact"] for r in rows),
                        "json_pretty": sum(r["tokens"]["json_pretty"] for r in rows),
                        "toon_best": sum(r["best_toon_tokens"] for r in rows),
                    },
                    "wins": [r["name"] for r in wins],
                    "losses": [r["name"] for r in losses],
                },
                indent=2,
            )
            + "\n",
            encoding="utf-8",
        )
        sys.stderr.write(f"evidence: {out}\n")
    return 0


if __name__ == "__main__":
    os.environ.setdefault("PYTHONHASHSEED", "0")
    sys.exit(main())
