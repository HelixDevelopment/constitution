# secret_canon.py — the one shared credential rule set behind the intake lint and the leak scan

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:22:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The single credential-detection primitive that both `intake_lint.py` and the evidence-pack leak scan
call. It exists because rounds 7–10 of the tracker-intake reviews closed the secret class **one
spelling, one encoding and one layout at a time**, and every review found the next member. This
module replaces that whack-a-mole with a primitive that is class-wide by construction.

Four stages, in this order: **decode** every text in up to `SECRET_LAYERS` layers (escape syntaxes,
percent and `%u`, HTML entities, CSS escapes, Unicode names, NUL bytes, quoted-printable soft breaks,
joined string literals, and whole hex/base32/base64 runs substituted in place); **fold** each view to
one canonical form (NFKC, format characters and combining marks removed, lookalikes from other
scripts mapped to Latin); **words** — split on letters and digits of any script, split camelCase, and
squash a run of single letters separated by at most one separator (`p a s s`, `p_a_s_s`, `p.a.s.s`)
into one word; **key/value** — one vocabulary decides whether the word sequence is a credential key,
and one value classifier decides the value.

## Prerequisites

Python 3 standard library only (`base64`, `binascii`, `html`, `re`, `unicodedata`). It is a module,
not a CLI: `hits()`, `canonical_views()`, `key_tier()` and `credential_value()` are the API.

## Usage examples

```python
import secret_canon
for rule, value in secret_canon.hits(text):
    ...  # rule is "canonical-key" or "canonical-record"
```

```python
# see what the folder produced for a suspicious string
for view in secret_canon.canonical_views(text):
    print(secret_canon.words(view))
```

## Edge cases

**No value is ever printed by this module.** `hits()` returns `(rule, value)` so the *caller* owns the
reporting decision — and both callers redact. Anything else would turn a detector into a leak.

**An attached following word cancels the key unless it is allow-listed.** `TAIL_OK` (value or
environment suffixes), a number, or a version keeps the key live; any other attached word cancels it.
This is an allow-list on purpose: `password_fingerprint` and `token_foo` are property words nobody
listed, so they cancel, and a property word invented later cancels too instead of becoming a false
positive by default.

**A value with no key is still found, by a second reader.** The lint keeps its own token-shape
detectors and the scan keeps its own value-shape detectors (vendor prefixes, URL user-info, tool
flags, pgpass lines). This module is one of two independent readers, never the only one.

**Two lists that look similar are not the same list.** `STRONG` / `SHORT` / `QUALIFIED` decide key
tiers; `TAIL_OK` decides cancellation. A word added to the wrong one changes behaviour in a way the
other does not, which is why the tiers are separate vocabulary rather than one set.

## Internal behaviour

`canonical_views()` is the only place that decodes, and every detector walks its output — so a new
encoding is added once, not once per rule. `fold()` is per-character and caches nothing. `hits()`
runs the key/value reader and the record reader over every view and returns deduplicated
`(rule, value)` pairs. Evidence class: **gate-logic only** — as the module's own docstring states,
it proves the detectors decide correctly on given text, never that a real credential was found in a
real system.

## Related scripts

`intake_lint.py` (the content lint) · the evidence-pack leak scan · the canonical-form section of
`docs/guides/intake_lint_guide.md` · the class inventory under
`docs/qa/tracker_intake_2026_11_16_v11/`.

## Last verified

2026-11-16 (round 11, review r10 finding 1).
