#!/usr/bin/env python3
"""test_security.py -- security class: an encoding that loses or reinterprets data is a corruption bug.

Security class (§11.4.27(A)): no doubles; the assertions are about DATA INTEGRITY at the format
boundary. A serializer that lets a value escape its cell, or a key impersonate a field, is a
data-integrity defect that can silently corrupt an audit record -- exactly the class of bug the
§11.4.261/§11.4.294 evidence chains cannot afford.

What is asserted
    1. DELIMITER ESCAPING: a value containing the active delimiter (comma / tab / pipe), a brace, a
       bracket, a quote, a colon, a newline, a NUL, or a leading "-"/"#" round-trips to the identical
       string under EVERY delimiter. No value may split into extra cells or open a nested scope.
    2. STRUCTURAL IMPERSONATION: strings crafted to look like TOON structure ("a: 1", "- x", "# c",
       "k[2]:", "{a,b}", "[3:]") stay strings, in value position and in KEY position. A key that looks
       like a header must not become one.
    3. COUNT INTEGRITY: a row table whose declared length would be wrong is refused or corrected by the
       encoder -- the decoded row count always equals the input row count, so a truncated payload is
       visible at decode time rather than silently short.
    4. NO SILENT SUBSTITUTION: a refused value never comes back subtly changed. When the gate degrades
       to JSON, the JSON text still carries every byte of the original value; when it refuses, the
       exception names WHERE (the path), so a caller can fix the shape instead of shipping corruption.
    5. TRAILING/LEADING WHITESPACE SURVIVES: TOON trims "surrounding spaces" of tokens on decode, so a
       string that relies on leading/trailing whitespace MUST be quoted by the encoder. Losing it would
       silently alter a log line.

Run: python3 -B tests/toon/test_security.py
"""

from __future__ import annotations

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # python3 -I drops the script's dir
from toon_testlib import Harness, load_module, require_encoder  # noqa: E402 - path fix above must run first

T = load_module()
require_encoder("security")  # absent toon_format => SKIP reason=artifact_not_yet_built (D15)
h = Harness("security", T.ToonUnsupportedError)

DELIMITERS = (("comma", ","), ("tab", "\t"), ("pipe", "|"))

# --------------------------------------------------------------------------------------------------
# 1. Delimiter escaping, in value position and in every cell of a row table
# --------------------------------------------------------------------------------------------------

NASTY_VALUES = [
    "",
    " ",
    "  leading and trailing  ",
    "\ttab-led",
    "a,b",
    "a\tb",
    "a|b",
    "a,b\tc|d",
    "a: b",
    "a:b",
    "k[2]: 1,2",
    "{a,b}",
    "[3:]",
    "'quoted'",
    '"double"',
    "back\\slash",
    "line1\nline2",
    "line1\r\nline2",
    "nul\x00byte",
    "ctrl\x1fchar",
    "# comment-like",
    "- list-like",
    "-",
    "true",
    "false",
    "null",
    "42",
    "-3.14",
    "05",
    "1e-6",
    " 42 ",
    "a: 1\n- b: 2",
    "__proto__",
    "constructor",
]

for mode, _char in DELIMITERS:
    for value in NASTY_VALUES:
        # value position
        try:
            text = T.to_toon({"v": value}, delimiter=mode)
            h.check(
                f"escape:value:{mode}:{value[:18]!r}",
                T.from_toon(text) == {"v": value},
                f"got {T.from_toon(text)!r}",
            )
        except Exception as exc:  # noqa: BLE001 -- any exception is an honest FAIL via h.crash(), never swallowed
            h.crash(f"escape:value:{mode}:{value[:18]!r}", exc)
        # key position
        try:
            text = T.to_toon({value: 1}, delimiter=mode)
            h.check(
                f"escape:key:{mode}:{value[:18]!r}",
                T.from_toon(text) == {value: 1},
                f"got {T.from_toon(text)!r}",
            )
        except Exception as exc:  # noqa: BLE001 -- any exception is an honest FAIL via h.crash(), never swallowed
            h.crash(f"escape:key:{mode}:{value[:18]!r}", exc)
        # row cell position (the widest surface: an unescaped delimiter adds a column)
        try:
            rows = [{"a": value, "b": value}, {"a": value, "b": value}]
            text = T.to_toon(rows, delimiter=mode)
            h.check(
                f"escape:cell:{mode}:{value[:18]!r}",
                T.from_toon(text) == rows,
                f"got {T.from_toon(text)!r}",
            )
        except Exception as exc:  # noqa: BLE001 -- any exception is an honest FAIL via h.crash(), never swallowed
            h.crash(f"escape:cell:{mode}:{value[:18]!r}", exc)

# --------------------------------------------------------------------------------------------------
# 2. Structural impersonation never becomes structure
# --------------------------------------------------------------------------------------------------

IMPERSONATORS = ["a: 1", "- b: 2", "k[2]:", "{a,b}", "[3:]", "# c", "  indented: x"]

for value in IMPERSONATORS:
    text = T.to_toon({"v": value})
    decoded = T.from_toon(text)
    h.eq(f"impersonate:value:{value!r}", decoded, {"v": value})
    h.check(
        f"impersonate:value-stays-string:{value!r}",
        isinstance(decoded["v"], str),
        f"decoded as {type(decoded['v']).__name__}",
    )

# A key that looks like a header must not open one.
for key in IMPERSONATORS:
    text = T.to_toon({key: 1})
    h.eq(f"impersonate:key:{key!r}", T.from_toon(text), {key: 1})

# A quoted-token boundary: a value that starts with a quote and continues must not be read as a quoted
# token followed by trailing content (spec §7.4 makes that a decode error, so the encoder must escape).
for value in ['"a" extra', '"a"', '""', '"a""b"']:
    text = T.to_toon({"v": value})
    h.eq(f"quote-boundary:{value!r}", T.from_toon(text), {"v": value})

# --------------------------------------------------------------------------------------------------
# 3. Count integrity: the decoded row count equals the input row count
# --------------------------------------------------------------------------------------------------

for n in (0, 1, 2, 3, 17, 100):
    rows = [{"i": i, "s": f"s{i}"} for i in range(n)]
    text = T.to_toon(rows)
    decoded = T.from_toon(text)
    h.eq(f"count:{n}:rows", len(decoded), n)
    h.eq(f"count:{n}:data", decoded, rows)
    if n > 1:
        h.check(f"count:{n}:declared", f"[{n}]" in text, text.splitlines()[0][:80])

# A payload whose rows are NOT uniform must still keep every row (list form, no silent collapse).
ragged = [{"a": 1}, {"b": 2}, {"a": 3, "b": 4}, {"c": [1, 2]}]
text = T.to_toon(ragged)
h.eq("count:ragged:rows", T.from_toon(text), ragged)

# --------------------------------------------------------------------------------------------------
# 4. No silent substitution on the refusal path
# --------------------------------------------------------------------------------------------------

payload = {"rows": [{"v": "keep me exactly"}], "cursor": (7, 8)}
rec = T.encode_for_prompt(payload)
h.eq("no-substitution:fmt", rec.fmt, "json")
decoded = json.loads(rec.text)
h.eq("no-substitution:value-intact", decoded["rows"][0]["v"], "keep me exactly")

for value, code in (
    ({"deep": [{"v": float("nan")}]}, "non_finite_number"),
    ({"deep": [{"v": "\ud800"}]}, "unpaired_surrogate"),
):
    try:
        T.to_toon(value)
        h.check(f"no-substitution:raises:{code}", False, "no exception raised")
    except T.ToonUnsupportedError as exc:
        h.eq(f"no-substitution:code:{code}", exc.code, code)
        # The path names the offending location, so a caller can repair it rather than guess.
        h.check(
            f"no-substitution:path-names-location:{code}",
            exc.path.startswith("$.deep[0]"),
            f"path={exc.path!r}",
        )

# A non-string key is refused by the gate BEFORE TOON's own coercion could rename it.
h.raises("no-substitution:non-string-key", "non_string_key", T.to_toon, {1: "x"})

# --------------------------------------------------------------------------------------------------
# 5. Leading/trailing whitespace survives (the decoder trims tokens)
# --------------------------------------------------------------------------------------------------

for value in (" leading", "trailing ", " both ", "  ", "\t", "x "):
    text = T.to_toon({"v": value})
    got = T.from_toon(text)
    h.eq(f"whitespace:{value!r}", got, {"v": value})

# --------------------------------------------------------------------------------------------------
# 6. The encoded text is valid UTF-8 with LF endings and no trailing newline (spec §12, §13.1)
# --------------------------------------------------------------------------------------------------

text = T.to_toon({"rows": [{"v": "héllo \U0001f680"}, {"v": "line\nbreak"}]})
h.check("text:utf8", isinstance(text.encode("utf-8", "strict"), bytes))
h.check("text:no-trailing-newline", not text.endswith("\n"), repr(text[-8:]))
h.check("text:no-trailing-spaces", all(line == line.rstrip() for line in text.splitlines()))
h.check("text:no-crlf", "\r" not in text)
h.check("text:no-comment-lines", not any(line.lstrip(" ").startswith("#") for line in text.splitlines()))

sys.exit(h.finish())
