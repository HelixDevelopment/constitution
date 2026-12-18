#!/usr/bin/env python3
"""test_unit.py -- unit class: the round-trip and refusal promises of scripts/toon/toon_payload.py.

Unit class (§11.4.27(A)): imports the module directly, uses no doubles and no network. Every check is
paired with a mutant in `test_mutation.py`; a check that no mutant can kill is not listed here.

What is asserted
    1. LOSSLESS: `from_toon(to_toon(x)) == x` for representative shapes of the JSON data model,
       including the characters TOON must quote (delimiters, braces, quotes, newlines, leading "-"/"#",
       numeric-looking strings) -- the shapes where a sloppy encoder silently changes a value.
    2. CONFORMANCE: `to_toon` output equals the official `toon_format.dumps` output, so we wrap the
       spec encoder instead of approximating it (§11.4.74).
    3. REFUSAL: NaN/Infinity, tuples, sets, bytes, non-string keys and unpaired surrogates are refused
       with their exact code, OR degraded to JSON when JSON can represent them -- never silently
       coerced by TOON's host-type normalisation (spec §3 maps NaN to null).
    4. FALLBACK: a refused shape still yields a usable record whose `reason` is in the closed set and
       whose `refusal` names the precise cause.
    5. SELECTION: with a token counter, TOON is chosen only when it measures no larger.

Run: python3 -B tests/toon/test_unit.py    (TOON_MODULE_DIR overrides the module under test)

Why not `-I`: the official encoder lives in the user site-packages on a host where it was installed
without root, and `-I` implies `-s`, which would hide it and leave the suite testing only the
`toon_unavailable` degradation path. Isolation that matters here (git env, PYTHONPATH) is cleared by
`run_all.sh` and by `toon_testlib`, which is where it belongs.
"""

from __future__ import annotations
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # python3 -I drops the script's dir
from toon_testlib import Harness, load_module, require_encoder  # noqa: E402 - path fix above must run first

T = load_module()
require_encoder("unit")  # absent toon_format => SKIP reason=artifact_not_yet_built (D15)
h = Harness("unit", T.ToonUnsupportedError)


# --------------------------------------------------------------------------------------------------
# 1. Lossless round-trip across representative shapes
# --------------------------------------------------------------------------------------------------

ROUNDTRIP_CASES: list[tuple[str, object]] = [
    ("null", None),
    ("true", True),
    ("false", False),
    ("int", 0),
    ("negative-int", -42),
    ("big-int", 2**70),
    ("float", 1.5),
    ("float-neg-zero", -0.0),
    ("float-exponent-edge", 1e21),
    ("float-tiny", 1e-7),
    ("string-empty", ""),
    ("string-plain", "plain value"),
    ("string-internal-spaces", "two  spaces inside"),
    ("string-leading-space", " leading"),
    ("string-trailing-space", "trailing "),
    ("string-colon", "a: b"),
    ("string-comma", "a,b"),
    ("string-tab", "a\tb"),
    ("string-pipe", "a|b"),
    ("string-braces", "{a} [1]"),
    ("string-quote-backslash", 'a "b" c \\ d'),
    ("string-newline", "line1\nline2"),
    ("string-crlf", "line1\r\nline2"),
    ("string-nul", "a\x00b"),
    ("string-leading-dash", "- looks like a list item"),
    ("string-leading-hash", "# looks like a comment"),
    ("string-numeric-like", "42"),
    ("string-bool-like", "true"),
    ("string-null-like", "null"),
    ("string-unicode", "héllo \U0001f680"),
    ("string-decomposed", "e\u0301"),
    ("list-empty", []),
    ("list-primitives", [1, "two", None, False]),
    ("list-of-lists", [[1, 2], [], ["a"]]),
    ("list-mixed", [1, {"a": 1}, [1], None]),
    ("object-empty", {}),
    ("object-nested", {"a": {"b": {"c": [1, {"d": None}]}}}),
    ("object-empty-key", {"": 1}),
    ("object-dotted-key", {"a.b.c": 1}),
    ("object-numeric-key", {"1": "one"}),
    ("uniform-rows", [{"id": i, "name": f"row {i}", "ok": i % 2 == 0} for i in range(5)]),
    ("uniform-rows-uneven-order", [{"a": 1, "b": 2}, {"b": 3, "a": 4}]),
    ("uniform-rows-nested", [{"id": 1, "t": {"min": 1, "max": 2}}, {"id": 2, "t": {"min": 3, "max": 4}}]),
    ("keyed-uniform", {"prod": {"r": "eu", "n": 6}, "stg": {"r": "eu", "n": 2}}),
    ("keyed-uniform-keys-needing-quotes", {"a b": {"x": 1}, "c:d": {"x": 2}}),
    ("deep-mixed", {"rows": [{"k": [1, 2], "o": {"p": "q"}}], "meta": {"n": 1}}),
]

for _name, _value in ROUNDTRIP_CASES:
    try:
        _text = T.to_toon(_value)
        h.eq(f"lossless:{_name}", T.from_toon(_text), _value)
        # The encoding must also be a fixpoint: decoding then re-encoding yields the same bytes, so a
        # canonical form exists and nothing about the value is order- or representation-unstable.
        h.check(f"fixpoint:{_name}", T.to_toon(T.from_toon(_text)) == _text)
    except Exception as exc:  # noqa: BLE001 -- any exception is an honest FAIL via h.crash(), never swallowed
        h.crash(f"lossless:{_name}", exc)

# Delimiters change the separator, never the data.
for _mode in ("comma", "tab", "pipe"):
    try:
        _text = T.to_toon({"rows": [{"a": 1, "b": "x,y\tz|w"}]}, delimiter=_mode)
        h.eq(f"lossless:delimiter-{_mode}", T.from_toon(_text), {"rows": [{"a": 1, "b": "x,y\tz|w"}]})
    except Exception as exc:  # noqa: BLE001 -- any exception is an honest FAIL via h.crash(), never swallowed
        h.crash(f"lossless:delimiter-{_mode}", exc)

# --------------------------------------------------------------------------------------------------
# 2. Conformance with the official implementation (we wrap it, we do not approximate it)
# --------------------------------------------------------------------------------------------------

try:
    import toon_format as _official

    for _name, _value in ROUNDTRIP_CASES:
        try:
            h.eq(f"conformance:{_name}", T.to_toon(_value), _official.dumps(_value, delimiter=","))
        except Exception as exc:  # noqa: BLE001 -- any exception is an honest FAIL via h.crash(), never swallowed
            h.crash(f"conformance:{_name}", exc)
    h.eq(
        "conformance:delimiter-tab",
        T.to_toon({"a": [1, 2]}, delimiter="tab"),
        _official.dumps({"a": [1, 2]}, delimiter="\t"),
    )
except ImportError as _exc:  # pragma: no cover - the environment must provide it for the suite
    h.check("conformance:import", False, f"toon_format unavailable: {_exc}")

# --------------------------------------------------------------------------------------------------
# 3. Refusals: shapes TOON would silently coerce, or cannot represent at all
# --------------------------------------------------------------------------------------------------

# JSON can still represent these, so the module degrades and names the precise cause.
for _name, _value in (
    ("tuple", {"v": (1, 2)}),
    ("non-string-key", {"1": "a", 1: "b"}),
):
    try:
        _rec = T.encode_for_prompt(_value)
        h.eq(f"degrade:{_name}:fmt", _rec.fmt, "json")
        h.eq(f"degrade:{_name}:reason", _rec.reason, "unsupported_shape")
        h.check(f"degrade:{_name}:refusal-named", bool(_rec.refusal), f"refusal={_rec.refusal!r}")
        h.eq(f"degrade:{_name}:usable", json.loads(_rec.text), json.loads(json.dumps(_value)))
    except Exception as exc:  # noqa: BLE001 -- any exception is an honest FAIL via h.crash(), never swallowed
        h.crash(f"degrade:{_name}", exc)

# Nothing can represent these losslessly: the refusal must escape (never a corrupt fallback).
for _name, _value, _code in (
    ("nan", {"v": float("nan")}, "non_finite_number"),
    ("inf", {"v": float("inf")}, "non_finite_number"),
    ("-inf", {"v": float("-inf")}, "non_finite_number"),
    ("set", {"v": {1}}, "unsupported_type"),
    ("bytes", {"v": b"x"}, "unsupported_type"),
    ("datetime-like", {"v": object()}, "unsupported_type"),
    ("lone-surrogate", {"v": "\ud800"}, "unpaired_surrogate"),
    ("lone-surrogate-key", {"\udfff": 1}, "unpaired_surrogate"),
):
    h.raises(f"refuse:{_name}:to_toon", _code, T.to_toon, _value)
    h.raises(f"refuse:{_name}:encode_for_prompt", _code, T.encode_for_prompt, _value)
    # Deep inside the value, not only at the top: the gate must recurse.
    h.raises(
        f"refuse:nested-{_name}", _code, T.to_toon, {"a": [{"b": _value}]}
    )

# allow_fallback=False turns a degradable refusal into an exception (the caller's escape hatch).
h.raises(
    "refuse:no-fallback",
    "unsupported_type",
    T.encode_for_prompt,
    {"v": (1, 2)},
    allow_fallback=False,
)

# The closed reason set is enforced by the record itself: a JSON fallback must name its cause.
for _bad in ("unsupported_type", "nope", ""):
    try:
        T.Encoded("{}", "json", _bad)
        h.check(f"record:rejects-reason:{_bad!r}", False, f"accepted invalid reason {_bad!r}")
    except ValueError:
        h.check(f"record:rejects-reason:{_bad!r}", True)

# A TOON record carries no fallback reason and is accepted without one.
try:
    h.eq("record:toon-without-reason", T.Encoded("a: 1", "toon").fmt, "toon")
except Exception as exc:  # noqa: BLE001 -- any exception is an honest FAIL via h.crash(), never swallowed
    h.crash("record:toon-without-reason", exc)

# ... and one that claims a fallback reason is refused, so a TOON payload can never masquerade as JSON.
try:
    T.Encoded("a: 1", "toon", "toon_not_smaller")
    h.check("record:toon-with-reason", False, "accepted a TOON record carrying a fallback reason")
except ValueError:
    h.check("record:toon-with-reason", True)

# --------------------------------------------------------------------------------------------------
# 4. Selection: measured, not assumed
# --------------------------------------------------------------------------------------------------


def _char_counter(text: str) -> int:
    """A stand-in token counter for the SELECTION test only: deterministic and monotone in length.

    Unit class (§11.4.27(A)): the counter is a double for a tokenizer, used to prove that the module
    honours a supplied counter. It never stands in for the real measurement, which happens in
    `measure_toon_savings.py` with tiktoken on real payloads.
    """
    return len(text)


_big_uniform = [{"id": i, "name": f"row {i}", "status": "open"} for i in range(40)]
_rec = T.encode_for_prompt(_big_uniform, token_counter=_char_counter)
h.eq("select:uniform-chooses-toon", _rec.fmt, "toon")
h.check("select:uniform-has-count", isinstance(_rec.tokens, int) and _rec.tokens > 0, str(_rec.tokens))

# A deeply nested two-key object is the documented losing shape: with a real counter it must pick JSON.
_nested = {"a": {"b": {"c": {"d": {"e": [1, 2, 3]}}}}}
_rec = T.encode_for_prompt(_nested, token_counter=_char_counter)
if _rec.fmt == "json":
    h.eq("select:nested-chooses-json", _rec.reason, "toon_not_smaller")
else:  # TOON happened to win on this payload -- then the counter must agree, and that is the assertion
    h.check(
        "select:nested-counter-agrees",
        _char_counter(T.to_toon(_nested)) <= _char_counter(T.to_json_compact(_nested)),
        "module chose TOON although the counter says it is larger",
    )

# A broken counter must not break the caller: TOON is kept and the token count is honestly unknown.
def _broken_counter(_text: str) -> int:
    raise RuntimeError("tokenizer unavailable")


_rec = T.encode_for_prompt(_big_uniform, token_counter=_broken_counter)
h.eq("select:broken-counter-keeps-toon", _rec.fmt, "toon")
h.eq("select:broken-counter-tokens-unknown", _rec.tokens, None)

sys.exit(h.finish())
