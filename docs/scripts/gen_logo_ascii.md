# `scripts/lib/gen_logo_ascii.py` — logo → ASCII art generator

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The transparency problem (why this exists)](#the-transparency-problem-why-this-exists)
- [Tonal spread](#tonal-spread)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs](#outputs)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Build-time generator that turns the project's **transparent** logo
(`assets/helix-seal-512.png`) into the ASCII art the setup/update wizard prints.
The art is derived from the real brand asset, so it cannot drift from it.

## The transparency problem (why this exists)

The seal is **56.8% fully transparent**. The classic one-liner maps a pixel's
luminance to a character, and the RGB under a transparent pixel is usually black —
so that approach paints the whole transparent field as the densest glyph and the
"logo" arrives as a black rectangle. This generator never reads RGB without its
alpha: each cell is a box-filtered `(coverage, luminance)` pair, and a cell whose
coverage is below `--threshold` is a space.

## Tonal spread

94% of the seal's opaque pixels are bright, so a fixed density mapping saturates
every cell. The observed density range is normalised against `--percentile`
(default p99) before indexing the ramp, which exposes the ring and the central stem.

## Prerequisites

`python3` + Pillow — **build time only**. The generated artifacts are committed, so
the wizard needs no image tooling and no python at all.

## Usage examples

```bash
python3 scripts/lib/gen_logo_ascii.py                # regenerate both outputs
python3 scripts/lib/gen_logo_ascii.py --check        # freshness gate (exit 3 = stale)
python3 scripts/lib/gen_logo_ascii.py --stdout       # eyeball the art
python3 scripts/lib/gen_logo_ascii.py --width 38 --ramp ' .:-=+#@'
```

## Outputs

1. `scripts/lib/logo_ascii.txt` — provenance header + art after a `--- art ---` marker.
2. A generated block spliced into `scripts/setup.sh`, because that script is piped
   straight from curl and has no checkout to read the data file from.

## Edge cases

* A logo **without** an alpha channel is refused (exit 1) rather than rendered as a
  solid block.
* A render producing no ink at all is refused (exit 1) rather than written.
* The splice refuses unless each marker occurs exactly once, writes atomically and
  re-checks the result with `bash -n`.

## Internal behaviour

`--check` regenerates in memory and compares against what is on disk; that is what
makes the art reproducible and lets CI detect a logo change that was not regenerated.

## Related scripts

* `scripts/lib/wizard_ui.sh` — prints the art (`ui_banner`).
* `tests/wizard_ui/test_banner.sh` — asserts the art exists, is non-degenerate and
  that `--check` passes.

## Last verified

2026-12-05 — `--check` passes; art is 42×21 from `helix-seal-512.png` (sha256 f8be3c2a…).
