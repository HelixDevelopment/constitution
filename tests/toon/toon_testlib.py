#!/usr/bin/env python3
"""toon_testlib.py -- the tiny assertion harness shared by every tests/toon/test_*.py file.

Purpose
    Keep the six TOON test classes free of duplicated plumbing and, more importantly, give the paired
    mutation driver (`test_mutation.py`) ONE contract to rely on: every test file prints
    `<name>: PASS n FAIL m` and exits 0 only when m == 0. No pytest, no third-party runner -- the
    repository's other suites are plain `python3 -I` scripts for the same reason (§11.4.27(A): unit
    sources need no doubles, and a runner dependency is a bootstrap cost every consumer would pay).

Usage
    from toon_testlib import Harness, load_module
    T = load_module()                       # honours TOON_MODULE_DIR for the mutation driver
    h = Harness("unit")
    h.check("label", cond, "detail")
    h.eq("label", got, want)
    h.raises("label", "code", fn, *args)
    sys.exit(h.finish())

Inputs
    The environment variable TOON_MODULE_DIR overrides the directory `toon_payload.py` is imported
    from; the mutation driver points it at a scratch copy of a mutated module. Unset, the module is
    taken from `scripts/toon/` in this repository.

Outputs
    stdout: one line per failure plus the `PASS/FAIL` summary line. Exit 0 on a clean run, 1 otherwise.

Side-effects
    None: no files, no network, no subprocess unless a test explicitly spawns one.

Dependencies
    Python 3.10+ standard library only.

Cross-references
    §11.4.1 (a test that cannot fail is not a test), §11.4.27(A), §1.1 (paired mutation).
"""

from __future__ import annotations

import importlib
import os
import sys
import traceback
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent
DEFAULT_MODULE_DIR = HERE.parent.parent / "scripts" / "toon"


def module_dir() -> Path:
    """The directory `toon_payload` is imported from (TOON_MODULE_DIR wins, for mutation runs)."""
    override = os.environ.get("TOON_MODULE_DIR")
    return Path(override).resolve() if override else DEFAULT_MODULE_DIR


def load_module():
    """Import (or re-import) `toon_payload` from `module_dir()`."""
    d = str(module_dir())
    if d not in sys.path:
        sys.path.insert(0, d)
    for name in ("toon_payload",):
        if name in sys.modules:
            del sys.modules[name]
    importlib.invalidate_caches()
    return importlib.import_module("toon_payload")


class Harness:
    """Counts passing checks, prints each failure with its detail, and prints the summary contract.

    `unsupported_error` is the module's refusal class, captured ONCE at construction: re-importing the
    module (which the mutation driver does via TOON_MODULE_DIR) creates a fresh class object, so
    catching a stale reference would silently miss every refusal.
    """

    def __init__(self, name: str, unsupported_error: type[BaseException] | None = None) -> None:
        self.name = name
        self.passed = 0
        self.failed = 0
        self.unsupported_error = unsupported_error

    # -- assertions -------------------------------------------------------------------------------
    def check(self, label: str, cond: Any, detail: str = "") -> bool:
        if cond:
            self.passed += 1
            return True
        self.failed += 1
        msg = f"FAIL {self.name}: {label}"
        if detail:
            msg = f"{msg} -- {detail}"
        print(msg)
        return False

    def eq(self, label: str, got: Any, want: Any) -> bool:
        return self.check(label, got == want, f"got {got!r}, want {want!r}")

    def raises(self, label: str, code: str, fn, *args, **kwargs) -> bool:
        """Assert `fn` raises ToonUnsupportedError carrying `code`."""
        caught: type[BaseException] | None = self.unsupported_error
        if caught is None:  # a harness without the refusal class cannot judge a refusal; say so
            return self.check(label, False, "harness.unsupported_error was not supplied")
        try:
            fn(*args, **kwargs)
        except caught as exc:  # type: ignore[misc]
            return self.check(label, getattr(exc, "code", None) == code,
                              f"raised code {getattr(exc, 'code', None)!r}, want {code!r}")
        except Exception as exc:  # wrong exception type is a failure, not a pass
            return self.check(label, False, f"raised {type(exc).__name__}: {exc}")
        return self.check(label, False, "no exception raised")

    def crash(self, label: str, exc: BaseException) -> None:
        """Record an unexpected exception (a harness crash is a failure, never a silent skip)."""
        self.failed += 1
        print(f"FAIL {self.name}: {label} -- unexpected {type(exc).__name__}: {exc}")
        traceback.print_exc()

    # -- reporting --------------------------------------------------------------------------------
    def finish(self) -> int:
        if self.failed == 0 and self.passed == 0:
            # A suite that asserted nothing must never report PASS (§11.4.1).
            print(f"{self.name}: PASS 0 FAIL 1")
            print(f"FAIL {self.name}: zero assertions executed")
            return 1
        print(f"{self.name}: PASS {self.passed} FAIL {self.failed}")
        return 0 if self.failed == 0 else 1
