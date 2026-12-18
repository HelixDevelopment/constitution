#!/usr/bin/env python3
"""toon_payload.py -- TOON prompt-payload encoder with a lossless guarantee and a JSON fallback.

Purpose
    Serialise an in-process value as TOON (Token-Oriented Object Notation, spec 4.4) for use INSIDE a
    prompt, where fewer input tokens mean a cheaper request. TOON is a PROMPT-SIDE data representation,
    never a transport encoding: every provider API we call still receives JSON on the wire. This module
    therefore replaces nothing in any request body -- it is an opt-in helper for the text operators embed
    in prompts.

    The guarantee it sells is narrow and testable, and the module refuses rather than guesses:
      * `to_toon(obj)` returns TOON whose decode is EXACTLY `obj` (verified before returning), or raises
        `ToonUnsupportedError` with a machine-readable reason code.
      * `encode_for_prompt(obj)` never raises for a shape problem: it falls back to compact JSON, keeps the
        work moving (§11.4.291 graceful degradation), and records WHY in the returned record.

Usage
    Library:
        from toon_payload import encode_for_prompt, to_toon, from_toon
        rec = encode_for_prompt({"rows": [{"id": 1}, {"id": 2}]})
        rec.text, rec.fmt, rec.reason     # TOON text, "toon", ""  (or JSON text, "json", "unsupported_shape")
        rec = encode_for_prompt(payload, token_counter=len_tokens)   # measured choice: smaller wins

    CLI (exit 0 PASS / 1 FAIL / 2 usage-or-unsupported):
        toon_payload.py encode --in payload.json [--delimiter comma|tab|pipe] [--format auto|toon|json]
        toon_payload.py decode --in payload.toon [--out out.json]
        toon_payload.py check  --in payload.json     # round-trip self-check of one payload
        toon_payload.py selftest                     # built-in conformance + refusal + fallback probes

Inputs
    Any value already in the JSON data model: None, bool, int, float (finite), str (no unpaired
    surrogates), list/tuple-free sequences of those, and dict with str keys. Anything else is REFUSED --
    see `_guard`.

Outputs
    `to_toon` -> str (TOON document, LF endings, no trailing newline). `from_toon` -> the decoded value.
    `encode_for_prompt` -> `Encoded(text, fmt, reason, tokens)`; `fmt` is "toon" or "json", `reason` is ""
    for TOON and a code from `REASONS` for a fallback.

Side-effects
    None beyond process memory: no files, no network, no environment reads, no clock, no randomness.
    Deterministic -- the same input yields byte-identical output for the same delimiter (§11.4.50).

Dependencies
    Python 3.10+ standard library, plus the OFFICIAL TOON implementation `toon-format` (MIT, PyPI,
    https://github.com/toon-format/toon-python) imported as `toon_format`. We consume it BY REFERENCE and
    never re-implement the format (§11.4.74 extend-don't-reimplement); when it is absent the module
    degrades to JSON and says so (`reason = "toon_unavailable"`) instead of failing the caller.

Cross-references
    §11.4.74 (extend-don't-reimplement), §11.4.177 (decoupled engine, consumer-owned data),
    §11.4.291 (graceful degradation), §11.4.201 (a refusal must report its resolved evidence),
    §11.4.6 (measured, never asserted), §11.4.50 (determinism), §11.4.289 (live evidence class).
    Measurement harness: `scripts/toon/measure_toon_savings.py`.
    Evaluation record: `docs/qa/toon_evaluation_2026-12-04/README.md`.
"""

from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import argparse
import json
import math
import sys
from collections.abc import Callable, Iterable
from dataclasses import dataclass
from typing import Any

# --------------------------------------------------------------------------------------------------
# Closed vocabularies. Every code here is asserted by tests/toon/test_unit.py, so a code that stops
# being produced (or a fallback that stops naming its cause) is caught, never silently accepted.
# --------------------------------------------------------------------------------------------------

#: Why `encode_for_prompt` returned JSON instead of TOON.
REASONS = {
    "toon_unavailable": "the official `toon_format` module is not importable",
    "unsupported_shape": "the value is outside the JSON data model or is not losslessly representable",
    "roundtrip_mismatch": "TOON encoded but did not decode back to the identical value",
    "toon_not_smaller": "a token counter was supplied and TOON measured no smaller than compact JSON",
    "disabled_by_config": "the caller asked for JSON explicitly",
}

#: Delimiter modes accepted on the CLI and in `to_toon`. The delimiter is a header declaration in TOON
#: (§11.1 of the spec); it does not change the data model, only the separator and the quoting pressure.
DELIMITERS = {"comma": ",", "tab": "\t", "pipe": "|"}

DEFAULT_DELIMITER = "comma"

#: Sibling keys of the encoding library we wrap by reference, re-exported for callers.
_TOON_IMPORT_ERROR: str = ""


def _load_toon():
    """Import the official implementation lazily so an absent package degrades instead of crashing."""
    global _TOON_IMPORT_ERROR
    try:
        import toon_format  # noqa: PLC0415 - deliberate lazy import (see docstring)

        return toon_format
    except Exception as exc:  # ImportError, but a broken install must degrade too, never kill a prompt
        _TOON_IMPORT_ERROR = f"{type(exc).__name__}: {exc}"
        return None


class ToonUnsupportedError(ValueError):
    """The value cannot be encoded as TOON without loss. `code` is machine-readable; `path` locates it."""

    def __init__(self, code: str, path: str = "$", detail: str = "") -> None:
        self.code = code
        self.path = path
        self.detail = detail
        msg = f"TOON cannot represent this value losslessly: {code} at {path}"
        if detail:
            msg = f"{msg} ({detail})"
        super().__init__(msg)


#: Maps a precise guard code onto the fallback class it belongs to. A guard code that is not listed
#: here still lands on `unsupported_shape`, so a new refusal can never escape the closed class set.
_GUARD_TO_REASON = {
    "toon_unavailable": "toon_unavailable",
    "roundtrip_mismatch": "roundtrip_mismatch",
}


def _reason_for(code: str) -> str:
    return _GUARD_TO_REASON.get(code, "unsupported_shape")


@dataclass(frozen=True)
class Encoded:
    """Result of `encode_for_prompt`. `fmt` is always usable: the text decodes back to the input.

    `reason` is the fallback class from `REASONS` (empty for TOON). `refusal` carries the PRECISE guard
    code (`non_finite_number`, `non_string_key`, `unsupported_type`, `unpaired_surrogate`, ...) so a
    caller can log or branch on the exact cause instead of the class. Both are empty for TOON.
    """

    text: str
    fmt: str
    reason: str = ""
    tokens: int | None = None
    refusal: str = ""

    def __post_init__(self) -> None:
        if self.fmt not in ("toon", "json"):
            raise ValueError(f"fmt must be 'toon' or 'json', not {self.fmt!r}")
        if self.fmt == "json" and self.reason not in REASONS:
            raise ValueError(f"a JSON fallback must name a reason from REASONS, not {self.reason!r}")
        if self.fmt == "toon" and (self.reason or self.refusal):
            raise ValueError("a TOON encoding carries no fallback reason or refusal code")


# --------------------------------------------------------------------------------------------------
# The refusal gate -- the reason "lossless or refuse" is true rather than asserted.
# TOON's data model IS the JSON data model (spec §2), and its host-type normalisation (§3) maps NaN and
# +/-Infinity to `null` and rejects unpaired surrogates. Coercion is therefore LOSSY for us: a NaN that
# silently becomes null is a corrupted payload. So we validate the value ourselves FIRST and refuse,
# rather than emitting something that only looks the same.
# --------------------------------------------------------------------------------------------------


def _check_str(value: str, path: str) -> None:
    try:
        value.encode("utf-8", "strict")
    except UnicodeEncodeError as exc:
        raise ToonUnsupportedError(
            "unpaired_surrogate", path, f"{exc.reason} at string offset {exc.start}"
        ) from None


def _guard(value: Any, path: str = "$") -> None:
    """Raise `ToonUnsupportedError` unless `value` is exactly the JSON data model.

    Deliberately strict: a tuple is refused rather than coerced to a list, a Decimal is refused rather
    than rounded, a datetime is refused rather than stringified by an implicit default. A caller that
    wants those shapes converts them itself, where the coercion is visible and reviewable.
    """
    if value is None or isinstance(value, bool):
        return
    if isinstance(value, str):
        _check_str(value, path)
        return
    if isinstance(value, int):
        return
    if isinstance(value, float):
        if not math.isfinite(value):
            # spec §3: NaN/+-Infinity normalise to null -- a silent value change, so refuse instead.
            raise ToonUnsupportedError("non_finite_number", path, repr(value))
        return
    if isinstance(value, list):
        for i, item in enumerate(value):
            _guard(item, f"{path}[{i}]")
        return
    if isinstance(value, dict):
        for k, item in value.items():
            if not isinstance(k, str):
                raise ToonUnsupportedError("non_string_key", path, f"{type(k).__name__} key {k!r}")
            _check_str(k, f"{path}{{key}}")
            _guard(item, f"{path}.{k}")
        return
    raise ToonUnsupportedError("unsupported_type", path, type(value).__name__)


# --------------------------------------------------------------------------------------------------
# Public API
# --------------------------------------------------------------------------------------------------


def _resolve_delimiter(delimiter: str) -> str:
    """Accept the mode name or the literal character; refuse anything else (no silent default)."""
    if delimiter in DELIMITERS:
        return DELIMITERS[delimiter]
    if delimiter in DELIMITERS.values():
        return delimiter
    raise ValueError(f"unknown delimiter {delimiter!r}; use one of {sorted(DELIMITERS)} or its character")


def to_toon(value: Any, *, delimiter: str = DEFAULT_DELIMITER, verify: bool = True) -> str:
    """Encode `value` as TOON, or raise. With `verify` (default) the text is decoded back and compared."""
    _guard(value)
    toon = _load_toon()
    if toon is None:
        raise ToonUnsupportedError("toon_unavailable", "$", _TOON_IMPORT_ERROR)
    text = toon.dumps(value, delimiter=_resolve_delimiter(delimiter))
    if verify:
        decoded = toon.loads(text)
        if decoded != value:
            raise ToonUnsupportedError(
                "roundtrip_mismatch", "$", "decode(encode(x)) != x, refusing to hand out a lossy payload"
            )
    return text


def from_toon(text: str) -> Any:
    """Decode a TOON document. Raises the library's `ToonDecodeError` (a ValueError) on bad input."""
    toon = _load_toon()
    if toon is None:
        raise ToonUnsupportedError("toon_unavailable", "$", _TOON_IMPORT_ERROR)
    return toon.loads(text)


def to_json_compact(value: Any) -> str:
    """Compact JSON: the fallback encoding, and the honest comparison baseline for measurements."""
    return json.dumps(value, separators=(",", ":"), ensure_ascii=False, allow_nan=False)


def encode_for_prompt(
    value: Any,
    *,
    delimiter: str = DEFAULT_DELIMITER,
    token_counter: Callable[[str], int] | None = None,
    allow_fallback: bool = True,
    verify: bool = True,
) -> Encoded:
    """Encode `value` for a prompt: TOON when it is lossless (and smaller, if measurable), else JSON.

    `token_counter` (optional) is the caller's real tokenizer, e.g. `len(tiktoken_encoding.encode)`.
    When supplied, TOON is used only if it measures no larger than compact JSON -- the choice is then
    MEASURED on the actual payload rather than assumed from its shape (§11.4.6). When omitted, TOON is
    used for anything the gate accepts; the caller has declared that it wants the compact form.

    `allow_fallback=False` re-raises `ToonUnsupportedError` instead of degrading -- use it where a
    silent JSON fallback would hide a shape the caller must fix.
    """
    try:
        text = to_toon(value, delimiter=delimiter, verify=verify)
    except ToonUnsupportedError as exc:
        if not allow_fallback:
            raise
        return _degrade(value, _reason_for(exc.code), exc)

    if token_counter is not None:
        try:
            toon_tokens = token_counter(text)
            json_text = to_json_compact(value)
            json_tokens = token_counter(json_text)
        except Exception as exc:  # a broken counter must not break the caller's prompt
            # The counter is evidence, not a gate: an unmeasurable payload keeps the TOON form and
            # reports no token count, rather than silently reporting "not smaller" it never measured.
            sys.stderr.write(f"toon_payload: token counter failed ({type(exc).__name__}: {exc}); "
                             "keeping TOON, tokens unknown\n")
            return Encoded(text, "toon", "", None)
        if toon_tokens > json_tokens:
            return Encoded(json_text, "json", "toon_not_smaller", json_tokens)
        return Encoded(text, "toon", "", toon_tokens)

    return Encoded(text, "toon", "", None)


def _degrade(value: Any, reason: str, cause: ToonUnsupportedError | None = None) -> Encoded:
    """Return the ordinary compact-JSON encoding of `value`, or re-raise when there is none.

    Degradation is offered ONLY when the identical `json.dumps` call the caller would have made
    succeeds and its text is valid UTF-8. Otherwise there is no honest payload to hand back -- a NaN
    serialised as invalid JSON, or a lone surrogate that cannot be written as UTF-8, would push the
    corruption downstream -- so the refusal is re-raised with the fallback failure named.
    """
    try:
        text = to_json_compact(value)
        text.encode("utf-8", "strict")
    except (TypeError, ValueError, UnicodeEncodeError) as json_exc:
        code = cause.code if cause is not None else "unsupported_shape"
        path = cause.path if cause is not None else "$"
        raise ToonUnsupportedError(
            code, path, f"no lossless JSON fallback either: {type(json_exc).__name__}: {json_exc}"
        ) from None
    return Encoded(text, "json", reason, None, cause.code if cause is not None else "unsupported_shape")


# --------------------------------------------------------------------------------------------------
# CLI
# --------------------------------------------------------------------------------------------------


def _read_json(path: str) -> Any:
    if path == "-":
        return json.load(sys.stdin)
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def _write(path: str, text: str) -> None:
    if path == "-":
        sys.stdout.write(text if text.endswith("\n") else text + "\n")
        return
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)


def _cmd_encode(args: argparse.Namespace) -> int:
    value = _read_json(args.infile)
    if args.format == "json":
        rec = Encoded(to_json_compact(value), "json", "disabled_by_config")
    else:
        rec = encode_for_prompt(
            value, delimiter=args.delimiter, allow_fallback=args.format == "auto"
        )
    _write(args.out, rec.text)
    if rec.reason:
        suffix = f" {rec.reason}" + (f" ({rec.refusal})" if rec.refusal else "")
    else:
        suffix = ""
    sys.stderr.write(f"FORMAT: {rec.fmt}{suffix}\n")
    return 0


def _cmd_decode(args: argparse.Namespace) -> int:
    with open(args.infile, encoding="utf-8") as fh:
        text = fh.read()
    try:
        value = from_toon(text)
    except ValueError as exc:  # ToonDecodeError and ToonUnsupportedError are both ValueErrors
        sys.stderr.write(f"VERDICT: FAIL decode {type(exc).__name__}: {exc}\n")
        return 1
    _write(args.out, json.dumps(value, indent=2, ensure_ascii=False))
    sys.stderr.write("VERDICT: PASS\n")
    return 0


def _cmd_check(args: argparse.Namespace) -> int:
    value = _read_json(args.infile)
    try:
        text = to_toon(value, delimiter=args.delimiter)
    except ToonUnsupportedError as exc:
        sys.stderr.write(f"VERDICT: REFUSED {exc.code} at {exc.path}\n")
        return 2
    ok = from_toon(text) == value
    sys.stderr.write(f"VERDICT: {'PASS' if ok else 'FAIL'} round-trip\n")
    return 0 if ok else 1


SELFTEST_CASES: tuple[tuple[str, Any], ...] = (
    ("scalar", 7),
    ("string", "plain"),
    ("empty-object", {}),
    ("empty-array", []),
    ("nested", {"a": {"b": [1, 2, {"c": None}]}}),
    ("uniform-rows", [{"id": 1, "name": "a b"}, {"id": 2, "name": "c,d"}]),
    ("keyed-uniform", {"env": {"a": {"r": "x", "n": 1}, "b": {"r": "y", "n": 2}}}),
    ("delimiter-chars", {"v": "a,b\tc|d"}),
    ("structural-chars", {"v": "a: {b} [1] # c - d"}),
    ("numbers", [0, -0.0, 1.5, 1e21, -3, 2**63]),
    ("unicode", {"v": "héllo \U0001f680 \u00e9"}),
    ("controls", {"v": "a\nb\tc\x00d"}),
    ("numeric-like-strings", ["42", "05", "1e-6", "-3.14", "true", "null"]),
)

#: Shapes the gate refuses but JSON still encodes (the fallback is what the caller would have sent).
SELFTEST_DEGRADES: tuple[tuple[str, Any], ...] = (
    ("tuple", {"v": (1, 2)}),
    ("non-string-key", {"1x": 0, 1: "x"}),
)

#: Shapes with NO lossless encoding at all: the refusal must escape, never a corrupt fallback.
SELFTEST_RAISES: tuple[tuple[str, Any, str], ...] = (
    ("nan", {"v": float("nan")}, "non_finite_number"),
    ("inf", {"v": float("inf")}, "non_finite_number"),
    ("set", {"v": {1}}, "unsupported_type"),
    ("bytes", {"v": b"x"}, "unsupported_type"),
    ("lone-surrogate", {"v": "\ud800"}, "unpaired_surrogate"),
)


def _cmd_selftest(_args: argparse.Namespace) -> int:
    """A closed, fast probe of the three promises. Exit 0 only when all of them hold."""
    failures: list[str] = []
    for name, value in SELFTEST_CASES:
        try:
            if from_toon(to_toon(value)) != value:
                failures.append(f"roundtrip:{name}")
        except Exception as exc:
            failures.append(f"roundtrip:{name}:{type(exc).__name__}")
    for name, value in SELFTEST_DEGRADES:
        rec = encode_for_prompt(value)
        if rec.fmt != "json" or rec.reason != "unsupported_shape" or not rec.refusal:
            failures.append(f"degrade:{name}:{rec.fmt}/{rec.reason}/{rec.refusal}")
            continue
        if json.loads(rec.text) != json.loads(json.dumps(value)):
            failures.append(f"fallback-mismatch:{name}")
    for name, value, code in SELFTEST_RAISES:
        try:
            encode_for_prompt(value)
        except ToonUnsupportedError as exc:
            if exc.code != code:
                failures.append(f"refusal-code:{name}:{exc.code}")
            continue
        failures.append(f"refusal-not-raised:{name}")
    try:
        to_toon({"v": [1, 2]}, verify=False)
    except ToonUnsupportedError as exc:  # pragma: no cover - only when the library is missing
        if exc.code != "toon_unavailable":
            failures.append(f"encode:{exc.code}")
    for f in failures:
        sys.stderr.write(f"FAIL {f}\n")
    sys.stderr.write(f"VERDICT: {'PASS' if not failures else 'FAIL'} selftest ({len(failures)} failures)\n")
    return 0 if not failures else 1


def main(argv: Iterable[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="toon_payload.py",
        description="Encode a JSON-model value as TOON for a prompt, with a lossless guarantee and a JSON fallback.",
    )
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_enc = sub.add_parser("encode", help="encode JSON as TOON (or fall back to JSON)")
    p_enc.add_argument("--in", dest="infile", required=True, help="input JSON path, or - for stdin")
    p_enc.add_argument("--out", default="-", help="output path, or - for stdout (default)")
    p_enc.add_argument("--delimiter", default=DEFAULT_DELIMITER, choices=sorted(DELIMITERS))
    p_enc.add_argument("--format", default="auto", choices=("auto", "toon", "json"))
    p_enc.set_defaults(func=_cmd_encode)

    p_dec = sub.add_parser("decode", help="decode TOON back to JSON")
    p_dec.add_argument("--in", dest="infile", required=True)
    p_dec.add_argument("--out", default="-")
    p_dec.set_defaults(func=_cmd_decode)

    p_chk = sub.add_parser("check", help="round-trip self-check of one JSON payload")
    p_chk.add_argument("--in", dest="infile", required=True)
    p_chk.add_argument("--delimiter", default=DEFAULT_DELIMITER, choices=sorted(DELIMITERS))
    p_chk.set_defaults(func=_cmd_check)

    p_self = sub.add_parser("selftest", help="built-in probes of the round-trip and refusal promises")
    p_self.set_defaults(func=_cmd_selftest)

    args = parser.parse_args(list(argv) if argv is not None else None)
    try:
        return int(args.func(args))
    except ToonUnsupportedError as exc:
        sys.stderr.write(f"VERDICT: FAIL {exc}\n")
        return 2
    except FileNotFoundError as exc:
        sys.stderr.write(f"VERDICT: FAIL {exc}\n")
        return 2


if __name__ == "__main__":
    sys.exit(main())
