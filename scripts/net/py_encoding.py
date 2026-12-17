"""py_encoding.py -- content-coding negotiation for the Python HTTP clients.

Purpose
-------
CON-646. The git-provider adapters (scripts/issue_sync/adapters/*.py) share ONE
transport, `base.py:HttpTransport.__call__`, built on urllib. urllib sends NO
`Accept-Encoding` header and performs NO decompression, so every issue list is
currently downloaded as raw identity bytes. Measured on this fleet
(docs/qa/http3_brotli_2026-12-04/, 2026-12-04):

    gitlab  /api/v4/projects?per_page=100   123,932 B identity -> 14,432 B br
    github  /events?per_page=100            137,420 B identity ->  30,089 B gzip

That is an 8.6x reduction on the largest response class the release engine
pulls. This module makes advertising a coding SAFE, which is the whole reason it
exists as a separate, tested unit rather than an inline header string:

  * A coding is advertised ONLY when its decoder is importable. Advertising `br`
    with no brotli module installed turns every 200 into an exception or, worse,
    into a JSON parse error on compressed bytes -- a self-inflicted outage
    caused by an optimisation (§11.4.291: degrade, never break).
  * Decoding FAILS LOUDLY with a named error. A truncated or unparseable
    compressed body must never be mistaken for a malformed JSON response,
    because those two are retried differently (§11.4.253 idempotency: a POST
    whose body could not be read is ambiguous, not a success).
  * `identity` is always acceptable, so a server that honours nothing still
    works -- which is the measured state of every endpoint except gitlab.

Usage
-----
    from scripts.net.py_encoding import accept_encoding, decode_body

    headers["Accept-Encoding"] = accept_encoding()          # "gzip, br" or ""
    body = decode_body(raw, headers.get("Content-Encoding"))

Inputs
------
    Environment: HELIX_ENC_DISABLE (space-separated codings to suppress), read
    at call time so a caller can force identity without a code change.

Outputs
-------
    accept_encoding() -> str  ("" means send no header at all: identity)
    decode_body(bytes, str|None) -> bytes ; raises CodingError on any failure

Cross-references
----------------
    scripts/net/lib_encoding.sh          (the shell twin of this module)
    scripts/issue_sync/adapters/base.py  (the one transport that calls this)
    tests/net/test_py_encoding.py        (unit tests, N=3 determinism)
    docs/scripts/py_encoding.md          (user guide)
    docs/qa/http3_brotli_2026-12-04/     (the measurements behind the order)
    §11.4.6 / §11.4.289 / §11.4.291 / §11.4.253

Last verified: 2026-12-04
"""

from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import gzip
import os
import zlib

try:  # brotli is optional: brotlicffi and brotli share the same API shape
    import brotli as _brotli
except ModuleNotFoundError:  # pragma: no cover - environment dependent
    try:
        import brotlicffi as _brotli  # type: ignore[no-redef,import-not-found]
    except ModuleNotFoundError:
        _brotli = None

try:
    import zstandard as _zstd  # type: ignore[import-not-found]
except ModuleNotFoundError:  # pragma: no cover - environment dependent
    _zstd = None


class CodingError(Exception):
    """A response body could not be decoded.

    Deliberately NOT a ValueError subclass: callers that distinguish "the body
    was not JSON" from "we could not read the body" must be able to tell these
    apart, because the first may be a completed write and the second proves
    nothing about whether the request was processed (§11.4.253).
    """


# Order is preference, and it is decided by measurement, not fashion:
# on the one endpoint that honours br (gitlab), br and gzip are within 1% of
# each other (14,432 vs 14,360 B), so br is preferred only where it is free.
_PREFERENCE = ("br", "zstd", "gzip")


def _suppressed() -> set:
    raw = os.environ.get("HELIX_ENC_DISABLE", "")
    return {token.strip().lower() for token in raw.split() if token.strip()}


def decoder_available(coding: str) -> bool:
    """True when this interpreter can decode `coding`."""
    coding = (coding or "").strip().lower()
    if coding in ("", "identity"):
        return True
    if coding == "br":
        return _brotli is not None
    if coding == "zstd":
        return _zstd is not None
    # gzip and deflate are stdlib, so they are always available.
    return coding in ("gzip", "x-gzip", "deflate")


def accept_encoding() -> str:
    """The Accept-Encoding value to send, or "" to send no header.

    An empty string means identity: the caller must omit the header entirely
    rather than send the empty value, because an empty Accept-Encoding header is
    invalid and some servers reject the request outright.
    """
    suppressed = _suppressed()
    chosen = [
        coding
        for coding in _PREFERENCE
        if decoder_available(coding) and coding not in suppressed
    ]
    return ", ".join(chosen)


def decode_body(raw: bytes, content_encoding: str | None) -> bytes:
    """Decompress `raw` according to `content_encoding`.

    Raises CodingError naming the coding and the reason. Never returns a body it
    could not fully decode, and never guesses: an unknown coding is an error,
    not a pass-through, because passing compressed bytes to a JSON parser
    produces a "malformed body" that hides the real cause.
    """
    coding = (content_encoding or "").strip().lower()
    if coding in ("", "identity"):
        return raw
    # A server may chain codings ("gzip, br"); they apply left to right.
    for part in [p.strip() for p in coding.split(",") if p.strip()]:
        if part in ("identity",):
            continue
        if part == "br":
            if _brotli is None:
                raise CodingError("br: decoder not installed (pip install brotli)")
            try:
                raw = _brotli.decompress(raw)
            except Exception as exc:  # noqa: BLE001 - any decode failure is the finding
                raise CodingError(f"br: decompress failed: {exc}") from exc
        elif part == "zstd":
            if _zstd is None:
                raise CodingError("zstd: decoder not installed (pip install zstandard)")
            try:
                raw = _zstd.ZstdDecompressor().decompress(raw)
            except Exception as exc:  # noqa: BLE001
                raise CodingError(f"zstd: decompress failed: {exc}") from exc
        elif part in ("gzip", "x-gzip"):
            try:
                raw = gzip.decompress(raw)
            except Exception as exc:  # noqa: BLE001
                raise CodingError(f"gzip: decompress failed: {exc}") from exc
        elif part == "deflate":
            try:
                raw = zlib.decompress(raw)
            except zlib.error:
                try:
                    raw = zlib.decompress(raw, -zlib.MAX_WBITS)
                except Exception as exc:  # noqa: BLE001
                    raise CodingError(f"deflate: decompress failed: {exc}") from exc
        else:
            raise CodingError(f"unsupported content-encoding: {part}")
    return raw
