#!/usr/bin/env python3
"""test_property.py -- property/fuzz class: generated structures must round-trip identically.

Property class (§11.4.27(A) -- real system, no doubles): a seeded generator builds random values from
the JSON data model and asserts, for every one of them, that `from_toon(to_toon(x)) == x` and that the
encoding is a fixpoint. Deterministic by construction (fixed seed list, no clock, no `random()` without
a seed), so a failure is reproducible from the printed seed (§11.4.50).

The generator deliberately over-samples the shapes that break naive encoders: strings made of the
characters TOON assigns structural meaning to (delimiters, brackets, braces, quotes, colons, leading
"-"/"#", newlines, numeric-looking text), keys that must be quoted, empty containers, and arrays that
are semi-uniform (the shape the spec says can lose the tabular forms).

Run: python3 -B tests/toon/test_property.py [--cases N]
"""

from __future__ import annotations

import json
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # python3 -I drops the script's dir
from toon_testlib import Harness, load_module, require_encoder  # noqa: E402 - path fix above must run first

T = load_module()
require_encoder("property")  # absent toon_format => SKIP reason=artifact_not_yet_built (D15)
h = Harness("property", T.ToonUnsupportedError)

ALPHABET = list("abz09 _-:#[]{}\"'\\,|\t\n\r.") + ["\u00e9", "\u4e2d", "\U0001f680", "\x00", "\x1f"]


def rand_string(rng: random.Random) -> str:
    n = rng.choice([0, 1, 2, 3, 5, 8, 13])
    return "".join(rng.choice(ALPHABET) for _ in range(n))


def rand_scalar(rng: random.Random):
    return rng.choice(
        [
            lambda: None,
            lambda: rng.choice([True, False]),
            lambda: rng.randint(-(2**70), 2**70),
            lambda: rng.choice([0.0, -0.0, 1.5, -3.25, 1e21, 1e-7, rng.uniform(-1e6, 1e6)]),
            lambda: rand_string(rng),
        ]
    )()


def rand_value(rng: random.Random, depth: int = 0):
    """A random JSON-model value, biased toward uniform/semi-uniform row tables."""
    if depth >= 4 or rng.random() < 0.45:
        return rand_scalar(rng)
    kind = rng.random()
    if kind < 0.35:  # list of scalars
        return [rand_scalar(rng) for _ in range(rng.choice([0, 1, 2, 3, 6]))]
    if kind < 0.75:  # uniform or semi-uniform table of objects
        n = rng.choice([0, 1, 2, 3, 5])
        keys = [rand_string(rng) for _ in range(rng.choice([1, 2, 3]))]
        rows = []
        for _ in range(n):
            row = {}
            for k in keys:
                if rng.random() < 0.85:
                    row[k] = rand_value(rng, depth + 1) if rng.random() < 0.25 else rand_scalar(rng)
            rows.append(row)
        return rows
    # object (possibly keyed-uniform, possibly ragged)
    n = rng.choice([0, 1, 2, 3, 4])
    return {rand_string(rng) or f"k{i}": rand_value(rng, depth + 1) for i in range(n)}


def main(argv: list[str]) -> int:
    cases = 400
    if "--cases" in argv:
        cases = int(argv[argv.index("--cases") + 1])
    seeds = [1000 + i for i in range(cases)]

    for seed in seeds:
        rng = random.Random(seed)
        value = rand_value(rng)
        try:
            text = T.to_toon(value)
        except T.ToonUnsupportedError as exc:
            # The generator only emits JSON-model values, so a refusal is a defect in the gate.
            h.check(f"seed={seed}:encodable", False, f"{exc.code} at {exc.path}")
            continue
        except Exception as exc:  # noqa: BLE001 -- any exception is an honest FAIL via h.crash(), never swallowed
            h.crash(f"seed={seed}:encode", exc)
            continue
        try:
            back = T.from_toon(text)
        except Exception as exc:  # noqa: BLE001 -- any exception is an honest FAIL via h.crash(), never swallowed
            h.crash(f"seed={seed}:decode", exc)
            continue
        h.check(
            f"seed={seed}:roundtrip",
            back == value,
            f"input {json.dumps(value, default=str)[:200]!r} -> {json.dumps(back, default=str)[:200]!r}",
        )
        try:
            again = T.to_toon(back)
        except Exception as exc:  # noqa: BLE001 -- any exception is an honest FAIL via h.crash(), never swallowed
            h.crash(f"seed={seed}:reencode", exc)
            continue
        h.check(f"seed={seed}:fixpoint", again == text, "re-encoding the decoded value changed the bytes")

        for delim in ("tab", "pipe"):
            try:
                dtext = T.to_toon(value, delimiter=delim)
                h.check(f"seed={seed}:roundtrip-{delim}", T.from_toon(dtext) == value)
            except Exception as exc:  # noqa: BLE001 -- any exception is an honest FAIL via h.crash(), never swallowed
                h.crash(f"seed={seed}:roundtrip-{delim}", exc)

    # The generator itself must be deterministic: the same seed yields the same value, so a failure
    # above is always reproducible from its printed seed.
    h.check("generator:deterministic", rand_value(random.Random(1234)) == rand_value(random.Random(1234)))
    sys.exit(h.finish())


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
