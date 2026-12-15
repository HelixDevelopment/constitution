#!/usr/bin/env python3
"""checker_test_entry.py -- test-only entry point for check_upstream_fork_register.py (design decision D6).

Purpose
  Runs the checker's cli() unchanged, after at most one test switch, so the hermetic suite can prove
  the output sink with positive controls and the exception route without editing the checker:
    TP_TEST_NO_REDACT=1  replace render_register.redact by the identity (positive control: a needle
                         that the sink hides must appear when the sink is bypassed);
    TP_TEST_FORCE_EXC=1  make render_register.collect raise RuntimeError carrying an absolute path
                         (proves the excepthook route: traceback through the sink, exit 2, BLIND).
  The checker path is CHECKER_UNDER_TEST, else ../../check_upstream_fork_register.py. It lives under
  tests/fixtures/ because it is not a test entry point (config/full_suite_manifest.tsv class fixture).

Usage
  CHECKER_UNDER_TEST=... python3 -I checker_test_entry.py <checker arguments>

Exit
  whatever the checker exits.

Side-effects
  none beyond the checker's own.

Dependencies
  python3 (standard library)
"""
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
path = os.environ.get("CHECKER_UNDER_TEST") or os.path.join(HERE, "..", "..", "check_upstream_fork_register.py")
spec = importlib.util.spec_from_file_location("checker_under_test", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
if os.environ.get("TP_TEST_NO_REDACT") == "1":
    mod.rr.redact = lambda text, repo: str(text)
if os.environ.get("TP_TEST_FORCE_EXC") == "1":
    needle = os.environ.get("TP_TEST_NEEDLE_PATH", "/nonexistent")

    def boom(*_a, **_k):
        raise RuntimeError("forced test exception at %s" % needle)

    mod.rr.collect = boom
sys.argv = [path] + sys.argv[1:]
mod.cli()
