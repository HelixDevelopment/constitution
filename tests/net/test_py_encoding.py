#!/usr/bin/env python3
"""tests/net/test_py_encoding.py -- unit tests for scripts/net/py_encoding.py.

Why each case exists
--------------------
This module is the only thing standing between "we advertise br" and "every git
API call in the release engine now raises". Each case pins one of the two ways
that goes wrong:

  advertising a coding with no decoder  -> every 200 becomes an exception
  passing undecoded bytes to json.loads -> a "malformed_body" that hides the
                                           real cause and may be retried

  E1  accept_encoding only names codings this interpreter can decode
  E2  HELIX_ENC_DISABLE removes a coding without a code change
  E3  HELIX_ENC_DISABLE='br zstd gzip' yields "" (send no header = identity)
  E4  identity / no header round-trips unchanged
  E5  gzip round-trip decodes
  E6  br round-trip decodes (SKIP with reason when brotli is not installed)
  E7  an unknown coding raises CodingError, never a pass-through
  E8  a CORRUPT gzip body raises CodingError, never a JSON-parse error
  E9  CodingError is not a ValueError (callers distinguish the two)
  E10 chained codings ("gzip, br") are applied left to right
  E11 determinism N=3: accept_encoding() is identical across 3 calls
  E12 decoder_available('identity') is True (so "" is never an error path)

Usage: python3 tests/net/test_py_encoding.py
Exit:  0 all passed (SKIP is not a failure); 1 a case failed; 2 setup error.

Cross-references: scripts/net/py_encoding.py, docs/scripts/py_encoding.md,
  scripts/issue_sync/adapters/base.py (the transport that calls it),
  §11.4.50 (determinism), §11.4.291 (degrade), §11.4.253 (write ambiguity).
Last verified: 2026-12-04
"""

from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import gzip
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, ROOT)

from scripts.net.py_encoding import (  # noqa: E402
    CodingError,
    accept_encoding,
    decode_body,
    decoder_available,
)

PASS = 0
FAIL = 0
SKIP = 0


def ok(message: str) -> None:
    global PASS
    PASS += 1
    print(f"ok   {message}")


def bad(message: str) -> None:
    global FAIL
    FAIL += 1
    print(f"NOT  {message}")


def skip(message: str) -> None:
    global SKIP
    SKIP += 1
    print(f"skip {message}")


def check(label: str, condition: bool, detail: str = "") -> None:
    if condition:
        ok(f"{label}{(' -- ' + detail) if detail else ''}")
    else:
        bad(f"{label}{(' -- ' + detail) if detail else ''}")


def main() -> int:
    print("# py_encoding unit tests")
    print(f"# module={os.path.join(ROOT, 'scripts/net/py_encoding.py')}")
    print(f"# brotli={decoder_available('br')} zstd={decoder_available('zstd')}")

    original_disable = os.environ.pop("HELIX_ENC_DISABLE", None)
    try:
        # --- E1 -----------------------------------------------------------
        value = accept_encoding()
        named = [c.strip() for c in value.split(",") if c.strip()]
        check(
            "E1 accept_encoding names only decodable codings",
            all(decoder_available(c) for c in named),
            f"[{value}]",
        )
        check(
            "E1b br advertised exactly when its decoder is present",
            ("br" in named) == decoder_available("br"),
            f"br in [{value}] = {'br' in named}",
        )

        # --- E2 -----------------------------------------------------------
        os.environ["HELIX_ENC_DISABLE"] = "br"
        suppressed = accept_encoding()
        check(
            "E2 HELIX_ENC_DISABLE=br suppresses br",
            "br" not in [c.strip() for c in suppressed.split(",")],
            f"[{suppressed}]",
        )
        os.environ.pop("HELIX_ENC_DISABLE", None)

        # --- E3 -----------------------------------------------------------
        os.environ["HELIX_ENC_DISABLE"] = "br zstd gzip"
        everything = accept_encoding()
        check(
            "E3 suppressing all three yields the empty string (send no header)",
            everything == "",
            f"[{everything}]",
        )
        os.environ.pop("HELIX_ENC_DISABLE", None)

        # --- E4 -----------------------------------------------------------
        payload = b'{"hello":"world"}'
        check("E4 identity body is returned unchanged",
              decode_body(payload, "identity") == payload)
        check("E4b absent content-encoding is returned unchanged",
              decode_body(payload, None) == payload)

        # --- E5 -----------------------------------------------------------
        check("E5 gzip body decodes", decode_body(gzip.compress(payload), "gzip") == payload)

        # --- E6 -----------------------------------------------------------
        if decoder_available("br"):
            import brotli

            check("E6 brotli body decodes",
                  decode_body(brotli.compress(payload), "br") == payload)
        else:
            skip("E6 brotli decoder not installed (pip install brotli)")

        # --- E7 -----------------------------------------------------------
        try:
            decode_body(payload, "snappy")
            bad("E7 unknown coding was passed through instead of raising")
        except CodingError:
            ok("E7 unknown coding raises CodingError")

        # --- E8 -----------------------------------------------------------
        corrupt = b"\x1f\x8b" + b"not really gzip" * 4
        try:
            decode_body(corrupt, "gzip")
            bad("E8 corrupt gzip body was accepted")
        except CodingError:
            ok("E8 corrupt gzip body raises CodingError (not a JSON error)")

        # --- E9 -----------------------------------------------------------
        check("E9 CodingError is not a ValueError",
              not issubclass(CodingError, ValueError))

        # --- E10 ----------------------------------------------------------
        if decoder_available("br"):
            import brotli

            chained = gzip.compress(brotli.compress(payload))
            check("E10 chained 'gzip, br' is applied left to right",
                  decode_body(chained, "gzip, br") == payload)

        # --- E11 ----------------------------------------------------------
        runs = [accept_encoding() for _ in range(3)]
        check("E11 determinism N=3 identical", len(set(runs)) == 1, f"{runs}")

        # --- E12 ----------------------------------------------------------
        check("E12 decoder_available('identity') is True",
              decoder_available("identity") is True)
    finally:
        if original_disable is not None:
            os.environ["HELIX_ENC_DISABLE"] = original_disable

    print("# ----------------------------------------------------------------")
    print(f"# PASS={PASS} FAIL={FAIL} SKIP={SKIP}")
    return 1 if FAIL else 0


if __name__ == "__main__":
    sys.exit(main())
