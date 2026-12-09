#!/usr/bin/env python3
"""Kimi Code live matrix entry point (structural re-scope, wt-kimi-matrix2).

The implementation lives in kimi_matrix/ (oracles.py: pure verdict functions; collect.py: the bubblewrap
sandbox every kimi invocation runs in; cli.py: refusal rules, iterations, evidence). There is no live mode
(round 2): every run makes ZERO model calls (no network, no credential in the sandbox, the binary passed as a
sealed copy). Live turns wait for an operator decision. See kimi_matrix/cli.py for usage.
The old monolith (live by default, env denylist, oracles from binary strings) was replaced, not layered.
"""
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from kimi_matrix import cli  # noqa: E402

if __name__ == "__main__":
    sys.exit(cli.main())
