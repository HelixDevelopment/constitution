# `anchor_lib.py` — the single anchor parser and group classifier

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Exported functions (this is a library, not a CLI)](#exported-functions-this-is-a-library-not-a-cli)
- [The forms it must recognise, and why each is there](#the-forms-it-must-recognise-and-why-each-is-there)
- [Errors](#errors)
- [Inputs and outputs](#inputs-and-outputs)
- [Side-effects](#side-effects)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

`scripts/anchors/anchor_lib.py` is the **one** parser for the constitution corpus. The generator, the link
checker and the wiring audit all import it; none of them re-implements an opener form, so a form recognised
here is recognised everywhere and a form missed here is missed consistently rather than in one tool.

It extends — never duplicates — the opener forms already counted by
`scripts/mechanical/anchor_census.sh`.

## Exported functions (this is a library, not a CLI)

```python
from anchor_lib import (extract_anchors, assign_group, derive_metadata,
                        MalformedHeadingError, UnclassifiedAnchorError)

anchors = extract_anchors(source_text, known_ids=None)   # -> list[dict]
group   = assign_group("11.4.230")                       # -> group name, or raises
meta    = derive_metadata(body_text)                     # -> {classification, propagation_gate, cross_refs}
```

`extract_anchors` returns one record per anchor with its `id`, its heading form, its body and its line span.
`assign_group` maps an id to a group through `EXPLICIT_ID_GROUPS` first and then `ID_RANGE_GROUPS`.
`derive_metadata` reads the anchor body for its `Classification:` line (plain or bold-markdown, with the enum
value allowed to appear anywhere on that line), its `propagation gate \`CM-...\`` token and its `§` cross
references.

## The forms it must recognise, and why each is there

Every opener form in this module was added because the parser previously MISSED a real anchor in the real
corpus: the canonical `### §N.M...` heading; the `- §` and `**§` forms, which are citations of an anchor
defined elsewhere and must not be counted as redefinitions (the whole-document pre-scan is what makes a
citation that appears BEFORE its definition resolve correctly); and the bare numbered `### N.M Title`
heading with no `§` sign at all, which the corpus genuinely uses for §1.1 and §2.1.

A citation to a **sub-anchor** (`§11.4.10.A`) and to a **parenthesised** sub-anchor (`§11.4.184(I)`) is
captured whole, because both are real, separately-headed anchors in this corpus and truncating them to the
parent silently resolves the wrong anchor.

## Errors

- `MalformedHeadingError` — an opener that looks like an anchor but does not conform. The generator turns
  this into exit 2 and writes no output.
- `UnclassifiedAnchorError` — an id no group claims. The generator turns this into exit 3, so a new anchor
  cannot silently land in a default group.

## Inputs and outputs

In: the source text (a string) and, optionally, the known id set. Out: plain Python data. Nothing is read
from disk here and nothing is written.

## Side-effects

None. Pure string processing. Note the module's first two lines clear the caller's repository-locating git
environment variables — that is a hermeticity guard (so a caller's `GIT_DIR` cannot change what the tools
see), and it happens at import time by design.

## BLIND vs PASS

An unrecognised opener raises rather than being skipped, and an unclassifiable id raises rather than being
defaulted. Both are the difference between "nothing found" and "nothing looked for".

## Related documents

`docs/scripts/constitution_generate.md`, `docs/scripts/constitution_link_check.md`,
`docs/scripts/test_anchor_lib.md`, `docs/scripts/test_bare_numbered_heading_form.md`,
`Constitution.md` §11.4.6.
